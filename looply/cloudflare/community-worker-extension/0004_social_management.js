/*
 * BrowseIt Community Worker extension 0004.
 * Import this module into the deployed community Worker and call
 * handleCommunityExtension(...) near the start of fetch(), inside its try block,
 * before the existing route handlers.
 *
 * Required injected helpers are the same helpers already defined in the live Worker:
 * json, readJson, now, requireEditor, requireUser, requireAdminPanel, recordDailyActive,
 * mapPost, addPollCounts.
 */
export async function handleCommunityExtension(ctx) {
  const {
    request, env, path, url, json, readJson, now,
    requireEditor, requireUser, requireAdminPanel, recordDailyActive, mapPost, addPollCounts,
  } = ctx;

  const decorateCommunityPost = (post, row) => {
    post.image_url = row.image_url || post.image_url || null;
    post.game_url = row.game_url || post.game_url || null;
    post.post_type = row.post_type || post.post_type || 'article';
    return post;
  };

  const ensureAdminPostMediaSchema = async () => {
    const columnsResult = await env.DB.prepare('PRAGMA table_info(posts)').all();
    const columns = new Set((columnsResult.results || []).map(column => column.name));
    if (!columns.has('image_url')) {
      try { await env.DB.prepare('ALTER TABLE posts ADD COLUMN image_url TEXT').run(); }
      catch (error) {
        const refreshed = await env.DB.prepare('PRAGMA table_info(posts)').all();
        if (!(refreshed.results || []).some(column => column.name === 'image_url')) throw error;
      }
    }
    if (!columns.has('game_url')) {
      try { await env.DB.prepare('ALTER TABLE posts ADD COLUMN game_url TEXT').run(); }
      catch (error) {
        const refreshed = await env.DB.prepare('PRAGMA table_info(posts)').all();
        if (!(refreshed.results || []).some(column => column.name === 'game_url')) throw error;
      }
    }
    await env.DB.prepare(`
      CREATE TABLE IF NOT EXISTS media_files (
        id TEXT PRIMARY KEY,
        mime_type TEXT NOT NULL,
        data_base64 TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    `).run();
    await env.DB.prepare('CREATE INDEX IF NOT EXISTS idx_media_files_created_at ON media_files(created_at)').run();
  };

  // Public immutable media URLs are used as article/game cover images.
  const mediaMatch = path.match(/^\/api\/v1\/media\/([0-9a-f-]{36})$/i);
  if (mediaMatch && request.method === 'GET') {
    const row = await env.DB.prepare('SELECT mime_type,data_base64 FROM media_files WHERE id=?').bind(mediaMatch[1]).first();
    if (!row?.data_base64) return json({ error: 'Imagem não encontrada.' }, 404);
    try {
      const binary = atob(row.data_base64);
      const bytes = new Uint8Array(binary.length);
      for (let index = 0; index < binary.length; index++) bytes[index] = binary.charCodeAt(index);
      return new Response(bytes, { status: 200, headers: {
        'Content-Type': row.mime_type,
        'Cache-Control': 'public, max-age=31536000, immutable',
        'X-Content-Type-Options': 'nosniff',
      }});
    } catch (_) {
      return json({ error: 'Ficheiro de imagem inválido.' }, 500);
    }
  }

  // Publishing and content management are reserved for the admin panel.
  // The normal app may only read, like, comment and record article views.
  if (path === '/api/v1/posts' && request.method === 'POST') {
    return json({ error: 'A publicação é exclusiva do painel administrativo.' }, 403);
  }
  const regularPostMutation = path.match(/^\/api\/v1\/posts\/([0-9a-f-]{36})$/i);
  if (regularPostMutation && (request.method === 'PUT' || request.method === 'DELETE')) {
    return json({ error: 'A gestão de publicações é exclusiva do painel administrativo.' }, 403);
  }

  // Regular accounts can only like and comment on published community content.
  const votingRoute = path.match(/^\/api\/v1\/posts\/([0-9a-f-]{36})\/vote$/i);
  if (votingRoute && request.method === 'POST') {
    return json({ error: 'A votação foi desativada. Só são permitidos gostos e comentários.' }, 410);
  }
  const repostRoute = path.match(/^\/api\/v1\/posts\/([0-9a-f-]{36})\/repost$/i);
  if (repostRoute && request.method === 'POST') {
    return json({ error: 'A funcionalidade de republicação foi desativada.' }, 410);
  }
  const subscriptionRoute = path.match(/^\/api\/v1\/authors\/([0-9a-f-]{36})\/subscribe$/i);
  if (subscriptionRoute && request.method === 'POST') {
    return json({ error: 'A funcionalidade de seguir autores foi desativada.' }, 410);
  }

  // Profile editing and private account fields.
  if (path === '/api/v1/me/profile' && request.method === 'PUT') {
    const editor = await requireEditor(request, env);
    if (!editor) return json({ error: 'Sessão inválida.' }, 401);
    const body = await readJson(request);
    const legalName = String(body.legalName || '').trim().slice(0, 120);
    const dateOfBirth = String(body.dateOfBirth || '').trim();
    const bio = String(body.bio || '').trim().slice(0, 300);
    if (dateOfBirth && !/^\d{4}-\d{2}-\d{2}$/.test(dateOfBirth)) {
      return json({ error: 'Data de nascimento inválida.' }, 400);
    }
    if (dateOfBirth) {
      const date = new Date(`${dateOfBirth}T00:00:00Z`);
      if (Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== dateOfBirth || date.getTime() > Date.now()) {
        return json({ error: 'Data de nascimento inválida.' }, 400);
      }
    }
    const complete = legalName.length >= 4 && !!dateOfBirth;
    const current = await env.DB.prepare(
      'SELECT verification_status FROM account_profiles WHERE user_id=?'
    ).bind(editor.id).first();
    const status = complete
      ? (current?.verification_status === 'verified' ? 'verified' : 'submitted')
      : 'incomplete';
    await env.DB.prepare(`
      INSERT INTO account_profiles(user_id,legal_name,date_of_birth,bio,verification_status,updated_at)
      VALUES(?,?,?,?,?,?)
      ON CONFLICT(user_id) DO UPDATE SET
        legal_name=excluded.legal_name,
        date_of_birth=excluded.date_of_birth,
        bio=excluded.bio,
        verification_status=CASE
          WHEN account_profiles.verification_status='verified' AND excluded.verification_status='submitted'
          THEN 'submitted' ELSE excluded.verification_status END,
        updated_at=excluded.updated_at
    `).bind(editor.id, legalName || null, dateOfBirth || null, bio, status, now()).run();
    return json({ ok: true, profile: { legalName, dateOfBirth, bio, verificationStatus: status } });
  }

  if (path === '/api/v1/me/profile' && request.method === 'GET') {
    const editor = await requireEditor(request, env);
    if (!editor) return json({ error: 'Sessão inválida.' }, 401);
    await recordDailyActive(env, editor);
    const [followers, following, posts, account, picture] = await Promise.all([
      env.DB.prepare('SELECT COUNT(*) AS n FROM author_subscriptions WHERE author_id=?').bind(editor.id).first(),
      env.DB.prepare('SELECT COUNT(*) AS n FROM author_subscriptions WHERE subscriber_id=?').bind(editor.id).first(),
      env.DB.prepare("SELECT COUNT(*) AS n FROM posts WHERE author_id=? AND status='published'").bind(editor.id).first(),
      env.DB.prepare('SELECT legal_name,date_of_birth,bio,verification_status,verification_note FROM account_profiles WHERE user_id=?').bind(editor.id).first(),
      editor.google_sub
        ? env.DB.prepare('SELECT picture_url FROM users WHERE google_sub=?').bind(editor.google_sub).first()
        : Promise.resolve(null),
    ]);
    return json({ profile: {
      id: editor.id,
      email: editor.email,
      displayName: editor.display_name,
      photoUrl: picture?.picture_url || null,
      role: editor.role,
      legalName: account?.legal_name || '',
      dateOfBirth: account?.date_of_birth || '',
      bio: account?.bio || '',
      verificationStatus: account?.verification_status || 'incomplete',
      verificationNote: account?.verification_note || null,
      followers: Number(followers?.n) || 0,
      following: Number(following?.n) || 0,
      posts: Number(posts?.n) || 0,
    } });
  }

  // Monetization is opt-in per user. No balance is fabricated; the ledger is authoritative.
  if (path === '/api/v1/me/monetization' && request.method === 'GET') {
    const editor = await requireEditor(request, env);
    if (!editor) return json({ error: 'Sessão inválida.' }, 401);
    const [access, ledger] = await Promise.all([
      env.DB.prepare('SELECT enabled,enabled_at,note FROM monetization_access WHERE user_id=?').bind(editor.id).first(),
      env.DB.prepare('SELECT currency,status,SUM(amount_minor) AS amount_minor,COUNT(*) AS entries FROM reward_ledger WHERE user_id=? GROUP BY currency,status').bind(editor.id).all(),
    ]);
    return json({
      enabled: Number(access?.enabled) === 1,
      enabledAt: access?.enabled_at || null,
      note: access?.note || null,
      ledger: ledger.results || [],
    });
  }

  // Admin-only monetization switch. This endpoint does not change account status.
  const monetizationMatch = path.match(/^\/api\/v1\/admin\/users\/([0-9a-f-]{36})\/monetization$/i);
  if (monetizationMatch && request.method === 'POST') {
    const admin = await requireAdminPanel(request, env);
    if (!admin) return json({ error: 'Acesso reservado a administradores.' }, 403);
    const body = await readJson(request);
    if (typeof body.enabled !== 'boolean') return json({ error: 'Estado de monetização inválido.' }, 400);
    const userId = monetizationMatch[1];
    const user = await env.DB.prepare("SELECT id FROM editorial_users WHERE id=? AND status='active'").bind(userId).first();
    if (!user) return json({ error: 'Utilizador ativo não encontrado.' }, 404);
    const enabledAt = body.enabled ? now() : null;
    await env.DB.prepare(`
      INSERT INTO monetization_access(user_id,enabled,note,enabled_by,enabled_at,updated_at)
      VALUES(?,?,?,?,?,?)
      ON CONFLICT(user_id) DO UPDATE SET
        enabled=excluded.enabled,
        note=excluded.note,
        enabled_by=excluded.enabled_by,
        enabled_at=excluded.enabled_at,
        updated_at=excluded.updated_at
    `).bind(userId, body.enabled ? 1 : 0, String(body.note || '').trim().slice(0, 300) || null,
      'admin-panel', enabledAt, now()).run();
    return json({ ok: true, enabled: body.enabled });
  }

  // Add the monetization flag to the existing user-management table.
  if (path === '/api/v1/admin/users' && request.method === 'GET') {
    const admin = await requireAdminPanel(request, env);
    if (!admin) return json({ error: 'Acesso reservado a administradores.' }, 403);
    const q = String(url.searchParams.get('q') || '').trim().slice(0, 80);
    const like = `%${q.replaceAll('%', '').replaceAll('_', '')}%`;
    const rows = await env.DB.prepare(`
      SELECT u.id,u.email,u.display_name,u.role,u.status,u.created_at,
        COALESCE((SELECT enabled FROM monetization_access ma WHERE ma.user_id=u.id),0) AS monetization_enabled,
        COALESCE((SELECT verification_status FROM account_profiles ap WHERE ap.user_id=u.id),'incomplete') AS verification_status,
        (SELECT legal_name FROM account_profiles ap WHERE ap.user_id=u.id) AS legal_name,
        (SELECT date_of_birth FROM account_profiles ap WHERE ap.user_id=u.id) AS date_of_birth,
        (SELECT COUNT(*) FROM posts p WHERE p.author_id=u.id) AS posts,
        (SELECT COUNT(*) FROM author_subscriptions s WHERE s.author_id=u.id) AS followers
      FROM editorial_users u
      WHERE u.email LIKE ? OR u.display_name LIKE ?
      ORDER BY u.created_at DESC LIMIT 200
    `).bind(like, like).all();
    return json({ users: rows.results || [] });
  }

  const verificationMatch = path.match(/^\/api\/v1\/admin\/users\/([0-9a-f-]{36})\/verification$/i);
  if (verificationMatch && request.method === 'POST') {
    const admin = await requireAdminPanel(request, env);
    if (!admin) return json({ error: 'Acesso reservado a administradores.' }, 403);
    const body = await readJson(request);
    const status = body.status === 'verified' ? 'verified' : body.status === 'rejected' ? 'rejected' : null;
    if (!status) return json({ error: 'Estado de verificação inválido.' }, 400);
    const note = String(body.note || '').trim().slice(0, 300) || null;
    const changed = await env.DB.prepare(`
      UPDATE account_profiles SET verification_status=?,verification_note=?,verified_at=?,updated_at=?
      WHERE user_id=?
    `).bind(status, note, status === 'verified' ? now() : null, now(), verificationMatch[1]).run();
    if ((changed.meta?.changes ?? 0) !== 1) return json({ error: 'Dados de verificação não encontrados.' }, 404);
    return json({ ok: true, status });
  }

  // Admin can search and soft-delete any post without destroying its audit trail.
  if (path === '/api/v1/admin/posts' && request.method === 'GET') {
    const admin = await requireAdminPanel(request, env);
    if (!admin) return json({ error: 'Acesso reservado a administradores.' }, 403);
    const q = String(url.searchParams.get('q') || '').trim().slice(0, 80);
    const like = `%${q.replaceAll('%', '').replaceAll('_', '')}%`;
    const rows = await env.DB.prepare(`
      SELECT p.id,p.title,p.author_id,p.author_name,p.category,p.status,p.visibility,
        p.post_type,p.image_url,p.game_url,
        p.created_at,p.published_at,p.view_count,p.like_count,p.comment_count,
        (SELECT u.picture_url FROM editorial_users eu LEFT JOIN users u ON u.google_sub=eu.google_sub WHERE eu.id=p.author_id) AS author_avatar_url
      FROM posts p
      WHERE (?='' OR p.title LIKE ? OR p.author_name LIKE ? OR p.author_email LIKE ?)
      ORDER BY p.created_at DESC LIMIT 200
    `).bind(q, like, like, like).all();
    return json({ posts: rows.results || [] });
  }

  const adminPostMatch = path.match(/^\/api\/v1\/admin\/posts\/([0-9a-f-]{36})$/i);
  if (adminPostMatch && request.method === 'DELETE') {
    const admin = await requireAdminPanel(request, env);
    if (!admin) return json({ error: 'Acesso reservado a administradores.' }, 403);
    const result = await env.DB.prepare("UPDATE posts SET status='archived',updated_at=? WHERE id=? AND status!='archived'")
      .bind(now(), adminPostMatch[1]).run();
    if ((result.meta?.changes ?? 0) !== 1) return json({ error: 'Publicação não encontrada ou já eliminada.' }, 404);
    return json({ ok: true, deleted: true });
  }

  // Notification delivery is in-app (email-like inbox), not SMTP email delivery.
  if (path === '/api/v1/admin/notifications' && request.method === 'POST') {
    const admin = await requireAdminPanel(request, env);
    if (!admin) return json({ error: 'Acesso reservado a administradores.' }, 403);
    const body = await readJson(request);
    const title = String(body.title || '').trim().slice(0, 100);
    const message = String(body.body || '').trim().slice(0, 2000);
    if (!title || !message) return json({ error: 'Título e mensagem são obrigatórios.' }, 400);
    const targetId = String(body.userId || '');
    const targets = targetId
      ? await env.DB.prepare("SELECT id FROM editorial_users WHERE id=? AND status='active'").bind(targetId).all()
      : await env.DB.prepare("SELECT id FROM editorial_users WHERE status='active'").all();
    const ts = now();
    const category = String(body.category || 'general').slice(0, 40);
    const actionUrl = String(body.actionUrl || '').slice(0, 500) || null;
    const batch = (targets.results || []).map(user => env.DB.prepare(
      'INSERT INTO notifications(id,user_id,title,body,created_at,category,action_url,sender) VALUES(?,?,?,?,?,?,?,?)'
    ).bind(crypto.randomUUID(), user.id, title, message, ts, category, actionUrl, 'BrowseIt Admin'));
    if (batch.length) await env.DB.batch(batch);
    return json({ ok: true, sent: batch.length }, 201);
  }

  const notificationRead = path.match(/^\/api\/v1\/notifications\/([0-9a-f-]{36})\/read$/i);
  if (notificationRead && request.method === 'PATCH') {
    const editor = await requireEditor(request, env);
    if (!editor) return json({ error: 'Sessão inválida.' }, 401);
    const changed = await env.DB.prepare(
      'UPDATE notifications SET read_at=COALESCE(read_at,?) WHERE id=? AND user_id=?'
    ).bind(now(), notificationRead[1], editor.id).run();
    if ((changed.meta?.changes ?? 0) !== 1) return json({ error: 'Notificação não encontrada.' }, 404);
    return json({ ok: true });
  }

  if (path === '/api/v1/notifications/read-all' && request.method === 'POST') {
    const editor = await requireEditor(request, env);
    if (!editor) return json({ error: 'Sessão inválida.' }, 401);
    await env.DB.prepare('UPDATE notifications SET read_at=? WHERE user_id=? AND read_at IS NULL').bind(now(), editor.id).run();
    return json({ ok: true });
  }

  if (path === '/api/v1/notifications' && request.method === 'GET') {
    const editor = await requireEditor(request, env);
    if (!editor) return json({ error: 'Sessão inválida.' }, 401);
    const [rows, unread] = await Promise.all([
      env.DB.prepare('SELECT id,title,body,category,action_url,sender,created_at,read_at FROM notifications WHERE user_id=? ORDER BY created_at DESC LIMIT 100').bind(editor.id).all(),
      env.DB.prepare('SELECT COUNT(*) AS n FROM notifications WHERE user_id=? AND read_at IS NULL').bind(editor.id).first(),
    ]);
    return json({ notifications: rows.results || [], unreadCount: Number(unread?.n) || 0 });
  }

  // Profile pictures for public feed cards and the current account's own posts.
  if (path === '/api/v1/feed' && request.method === 'GET') {
    const limit = Math.min(50, Math.max(1, Number(url.searchParams.get('limit') || 20)));
    const before = Number(url.searchParams.get('before') || 0);
    const viewer = await requireEditor(request, env);
    if (viewer) await recordDailyActive(env, viewer);
    const select = `SELECT p.*,
      (SELECT u.picture_url FROM editorial_users eu LEFT JOIN users u ON u.google_sub=eu.google_sub WHERE eu.id=p.author_id) AS author_avatar_url
      FROM posts p WHERE p.status='published'`;
    const rows = viewer
      ? await env.DB.prepare(`${select} AND (p.visibility='public' OR p.author_id=? OR (p.visibility='private' AND EXISTS(SELECT 1 FROM json_each(p.audience_json) a WHERE a.value=?))) AND (?=0 OR p.published_at<?) ORDER BY p.published_at DESC,p.id DESC LIMIT ?`)
          .bind(viewer.id, viewer.id, before, before, limit).all()
      : await env.DB.prepare(`${select} AND p.visibility='public' AND (?=0 OR p.published_at<?) ORDER BY p.published_at DESC,p.id DESC LIMIT ?`)
          .bind(before, before, limit).all();
    const posts = await Promise.all((rows.results || []).map(async row => {
      const post = await addPollCounts(env, decorateCommunityPost(mapPost(row, url.origin), row), viewer?.id || null);
      post.author_avatar_url = row.author_avatar_url || null;
      post.is_mine = !!viewer && row.author_id === viewer.id;
      return post;
    }));
    return json({ posts, nextCursor: posts.length ? posts[posts.length - 1].published_at : null }, 200,
      { 'Cache-Control': viewer ? 'private,no-store' : 'public,max-age=15,s-maxage=30' });
  }

  if (path === '/api/v1/posts' && request.method === 'GET') {
    const editor = await requireEditor(request, env);
    if (!editor) return json({ error: 'Sessão editorial inválida.' }, 401);
    await recordDailyActive(env, editor);
    const rows = await env.DB.prepare(`
      SELECT p.*,
        (SELECT u.picture_url FROM editorial_users eu LEFT JOIN users u ON u.google_sub=eu.google_sub WHERE eu.id=p.author_id) AS author_avatar_url
      FROM posts p WHERE p.author_id=? ORDER BY p.created_at DESC LIMIT 100
    `).bind(editor.id).all();
    const posts = await Promise.all((rows.results || []).map(async row => {
      const post = await addPollCounts(env, decorateCommunityPost(mapPost(row, url.origin), row), editor.id);
      post.author_avatar_url = row.author_avatar_url || null;
      post.is_mine = true;
      return post;
    }));
    return json({ posts });
  }

  // Public author profile endpoint used when opening an author's account.
  const publicProfile = path.match(/^\/api\/v1\/users\/([0-9a-f-]{36})\/profile$/i);
  if (publicProfile && request.method === 'GET') {
    const targetId = publicProfile[1];
    const viewer = await requireEditor(request, env);
    const user = await env.DB.prepare(`
      SELECT eu.id,eu.email,eu.display_name,eu.role,
        (SELECT u.picture_url FROM users u WHERE u.google_sub=eu.google_sub) AS photo_url
      FROM editorial_users eu WHERE eu.id=? AND eu.status='active'
    `).bind(targetId).first();
    if (!user) return json({ error: 'Autor não encontrado.' }, 404);
    const [followers, following, rows] = await Promise.all([
      env.DB.prepare('SELECT COUNT(*) AS n FROM author_subscriptions WHERE author_id=?').bind(targetId).first(),
      env.DB.prepare('SELECT COUNT(*) AS n FROM author_subscriptions WHERE subscriber_id=?').bind(targetId).first(),
      env.DB.prepare(`
        SELECT p.*,
          (SELECT u.picture_url FROM users u WHERE u.google_sub=(SELECT google_sub FROM editorial_users WHERE id=p.author_id)) AS author_avatar_url
        FROM posts p WHERE p.author_id=? AND p.status='published' AND
        (p.visibility='public' OR ?=p.author_id OR (p.visibility='private' AND EXISTS(SELECT 1 FROM json_each(p.audience_json) a WHERE a.value=?)))
        ORDER BY p.published_at DESC LIMIT 50
      `).bind(targetId, viewer?.id || '', viewer?.id || '').all(),
    ]);
    const posts = await Promise.all((rows.results || []).map(async row => {
      const post = await addPollCounts(env, decorateCommunityPost(mapPost(row, url.origin), row), viewer?.id || null);
      post.author_avatar_url = row.author_avatar_url || user.photo_url || null;
      post.is_mine = !!viewer && row.author_id === viewer.id;
      return post;
    }));
    return json({
      profile: {
        id: user.id, email: user.email, displayName: user.display_name, photoUrl: user.photo_url || null,
        followers: Number(followers?.n) || 0, following: Number(following?.n) || 0, posts: posts.length,
      },
      posts,
    });
  }


  // Admin-only publishing of articles and games, with a remote or uploaded cover.
  if (path === '/api/v1/admin/posts' && request.method === 'POST') {
    const admin = await requireAdminPanel(request, env);
    if (!admin) return json({ error: 'Acesso reservado a administradores.' }, 403);
    const body = await readJson(request);
    const postType = body.postType === 'game' ? 'game' : 'article';
    const title = String(body.title || '').trim().slice(0, 180);
    const content = String(body.content || '').trim().slice(0, 30000);
    const summary = String(body.summary || '').trim().slice(0, 500);
    const gameUrlInput = String(body.gameUrl || '').trim();
    if (!title || !content) return json({ error: 'Título e conteúdo/descrição são obrigatórios.' }, 400);
    const author = await env.DB.prepare("SELECT id,email,display_name FROM editorial_users WHERE role='owner' AND status='active' LIMIT 1").first();
    if (!author) return json({ error: 'A conta proprietária ainda não está configurada.' }, 409);

    let gameUrl = null;
    if (postType === 'game') {
      try {
        const parsedGameUrl = new URL(gameUrlInput);
        if (parsedGameUrl.protocol !== 'https:' || !parsedGameUrl.hostname || parsedGameUrl.username || parsedGameUrl.password) throw new Error('invalid');
        gameUrl = parsedGameUrl.toString();
      } catch (_) {
        return json({ error: 'Indica um link HTTPS válido para o jogo.' }, 400);
      }
    }

    let imageUrl = null;
    const remoteImageInput = String(body.imageUrl || '').trim();
    const uploadedImage = String(body.uploadedImage || '').trim();
    if (uploadedImage) {
      const match = uploadedImage.match(/^data:(image\/(?:jpeg|png|webp));base64,([A-Za-z0-9+/]+={0,2})$/i);
      if (!match) return json({ error: 'A imagem carregada tem de ser JPEG, PNG ou WebP em formato válido.' }, 400);
      const mimeType = match[1].toLowerCase();
      const base64 = match[2];
      let imageBytes;
      try {
        const binary = atob(base64);
        if (binary.length < 16 || binary.length > 1024 * 1024) throw new Error('size');
        imageBytes = new Uint8Array(binary.length);
        for (let index = 0; index < binary.length; index++) imageBytes[index] = binary.charCodeAt(index);
      } catch (_) {
        return json({ error: 'A imagem é inválida ou ultrapassa 1 MB.' }, 400);
      }
      const signature = (mimeType === 'image/png' && imageBytes[0] === 0x89 && imageBytes[1] === 0x50 && imageBytes[2] === 0x4e && imageBytes[3] === 0x47 && imageBytes[4] === 0x0d && imageBytes[5] === 0x0a && imageBytes[6] === 0x1a && imageBytes[7] === 0x0a) ||
        (mimeType === 'image/jpeg' && imageBytes[0] === 0xff && imageBytes[1] === 0xd8 && imageBytes[2] === 0xff) ||
        (mimeType === 'image/webp' && String.fromCharCode(...imageBytes.slice(0, 4)) === 'RIFF' && String.fromCharCode(...imageBytes.slice(8, 12)) === 'WEBP');
      if (!signature) return json({ error: 'O conteúdo do ficheiro não corresponde ao formato da imagem.' }, 400);
      const mediaId = crypto.randomUUID();
      await ensureAdminPostMediaSchema();
      await env.DB.prepare('INSERT INTO media_files(id,mime_type,data_base64,created_at) VALUES(?,?,?,?)')
        .bind(mediaId, mimeType, base64, now()).run();
      imageUrl = `${url.origin}/api/v1/media/${mediaId}`;
    } else if (remoteImageInput) {
      try {
        const parsedImageUrl = new URL(remoteImageInput);
        if (parsedImageUrl.protocol !== 'https:' || !parsedImageUrl.hostname || parsedImageUrl.username || parsedImageUrl.password) throw new Error('invalid');
        imageUrl = parsedImageUrl.toString();
      } catch (_) {
        return json({ error: 'O link da imagem tem de ser um endereço HTTPS válido.' }, 400);
      }
      await ensureAdminPostMediaSchema();
    } else {
      await ensureAdminPostMediaSchema();
    }

    const id = crypto.randomUUID();
    const ts = now();
    const tags = Array.isArray(body.tags) ? body.tags.map(x => String(x).replace(/^#/, '').trim().slice(0, 40)).filter(Boolean).slice(0, 12) : [];
    const category = postType === 'game' ? 'Jogos' : (String(body.category || 'Geral').trim().slice(0, 60) || 'Geral');
    await env.DB.prepare(`
      INSERT INTO posts(id,author_id,author_name,post_type,title,summary,content,content_format,category,tags_json,visibility,status,published_at,created_at,updated_at,author_email,image_url,game_url)
      VALUES(?,?,?,?,?,?,?,'markdown',?,?,'public','published',?,?,?,?,?,?)
    `).bind(id, author.id, author.display_name, postType, title, summary, content, category, JSON.stringify(tags), ts, ts, ts, author.email, imageUrl, gameUrl).run();
    return json({ ok: true, post: {
      id, title, summary, content, post_type: postType, image_url: imageUrl, game_url: gameUrl,
      author_name: author.display_name, category, tags, status: 'published', published_at: ts,
    } }, 201);
  }

  // Serper runs only when the user explicitly activates Internet Search.
  const ensureAiSearchCache = async () => {
    await env.DB.prepare(`
      CREATE TABLE IF NOT EXISTS ai_search_cache (
        query_hash TEXT NOT NULL,
        search_type TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL,
        PRIMARY KEY (query_hash, search_type)
      )
    `).run();
  };
  const aiSearchCacheKey = async (query, searchType) => {
    const normalized = query.toLocaleLowerCase('pt-PT').replace(/\s+/g, ' ').trim();
    const input = new TextEncoder().encode('browseit-serper-v2|' + searchType + '|ao|pt-pt|' + normalized);
    const digest = await crypto.subtle.digest('SHA-256', input);
    return Array.from(new Uint8Array(digest), value => value.toString(16).padStart(2, '0')).join('');
  };
  const readAiSearchCache = async (query, searchType, ts) => {
    const key = await aiSearchCacheKey(query, searchType);
    const row = await env.DB.prepare(
      'SELECT payload_json FROM ai_search_cache WHERE query_hash=? AND search_type=? AND expires_at>?'
    ).bind(key, searchType, ts).first();
    if (!row?.payload_json) return null;
    try { return JSON.parse(row.payload_json); } catch (_) { return null; }
  };
  const writeAiSearchCache = async (query, searchType, payload, ts, ttlSeconds) => {
    const key = await aiSearchCacheKey(query, searchType);
    await env.DB.prepare(`
      INSERT INTO ai_search_cache(query_hash,search_type,payload_json,created_at,expires_at)
      VALUES(?,?,?,?,?)
      ON CONFLICT(query_hash,search_type) DO UPDATE SET
        payload_json=excluded.payload_json,
        created_at=excluded.created_at,
        expires_at=excluded.expires_at
    `).bind(key, searchType, JSON.stringify(payload), ts, ts + ttlSeconds).run();
  };

  if (path === '/api/v1/ai/search' && request.method === 'POST') {
    const editor = await requireEditor(request, env);
    if (!editor) return json({ error: 'Inicia sessão para utilizar a IA.' }, 401);
    if (!env.OPENROUTER_API_KEY) return json({ error: 'O serviço OpenRouter não está configurado.' }, 503);
    const body = await readJson(request);
    const query = String(body.query || '').trim().slice(0, 500);
    const searchWeb = body.searchWeb === true;
    if (!query) return json({ error: 'Escreve uma pergunta.' }, 400);

    let sources = [];
    let images = [];
    let webSearchCached = false;
    let imageSearchCached = false;
    let webSearchError = null;

    if (searchWeb) {
      if (!env.SERPER_API_KEY) {
        webSearchError = 'A pesquisa na internet não está configurada no servidor.';
      } else {
        try {
          const ts = now();
          await ensureAiSearchCache();
          const [cachedWeb, cachedImages] = await Promise.all([
            readAiSearchCache(query, 'web', ts),
            readAiSearchCache(query, 'images', ts),
          ]);
          const needWeb = !Array.isArray(cachedWeb);
          const needImages = !Array.isArray(cachedImages);
          if (!needWeb) { sources = cachedWeb.slice(0, 50); webSearchCached = true; }
          if (!needImages) { images = cachedImages.slice(0, 100); imageSearchCached = true; }

          const [webResponse, imageResponse] = await Promise.all([
            needWeb ? fetch('https://google.serper.dev/search', {
              method: 'POST',
              headers: { 'X-API-KEY': env.SERPER_API_KEY, 'Content-Type': 'application/json' },
              body: JSON.stringify({ q: query, gl: 'ao', hl: 'pt-pt', num: 50 }),
            }) : Promise.resolve(null),
            needImages ? fetch('https://google.serper.dev/images', {
              method: 'POST',
              headers: { 'X-API-KEY': env.SERPER_API_KEY, 'Content-Type': 'application/json' },
              body: JSON.stringify({ q: query, gl: 'ao', hl: 'pt-pt', num: 100 }),
            }) : Promise.resolve(null),
          ]);

          if (needWeb && webResponse) {
            if (!webResponse.ok) {
              webSearchError = 'A pesquisa de fontes falhou (Serper ' + webResponse.status + ').';
            } else {
              const data = await webResponse.json().catch(() => ({}));
              sources = (Array.isArray(data.organic) ? data.organic : []).slice(0, 50).map((item, index) => ({
                position: index + 1,
                title: String(item.title || '').slice(0, 300),
                link: String(item.link || ''),
                snippet: String(item.snippet || '').slice(0, 900),
                date: item.date || null,
              })).filter(item => item.link.startsWith('https://') || item.link.startsWith('http://'));
              const fresh = /\b(hoje|agora|atual|atualmente|últim[oa]s?|recent[ea]s?|notícias|cotação|preço|tempo real|esta semana)\b/i.test(query);
              await writeAiSearchCache(query, 'web', sources, ts, fresh ? 60 * 60 : 12 * 60 * 60);
            }
          }
          if (needImages && imageResponse) {
            if (!imageResponse.ok) {
              webSearchError = webSearchError || 'A pesquisa de imagens falhou (Serper ' + imageResponse.status + ').';
            } else {
              const data = await imageResponse.json().catch(() => ({}));
              images = (Array.isArray(data.images) ? data.images : []).slice(0, 100).map(item => ({
                title: String(item.title || '').slice(0, 200),
                imageUrl: String(item.imageUrl || item.image_url || ''),
                link: String(item.link || item.source || ''),
                source: String(item.source || ''),
                imageWidth: Number(item.imageWidth || item.width || 0) || null,
                imageHeight: Number(item.imageHeight || item.height || 0) || null,
              })).filter(item => item.imageUrl.startsWith('https://'));
              await writeAiSearchCache(query, 'images', images, ts, 24 * 60 * 60);
            }
          }
        } catch (_) {
          webSearchError = 'A pesquisa na internet falhou. A resposta normal da IA continua disponível.';
        }
      }
    }

    const requestedId = String(body.conversationId || '').trim();
    let conversation = requestedId
      ? await env.DB.prepare('SELECT id FROM ai_conversations WHERE id=? AND user_id=?').bind(requestedId, editor.id).first()
      : null;
    if (!conversation) {
      const id = crypto.randomUUID();
      await env.DB.prepare('INSERT INTO ai_conversations(id,user_id,title,created_at,updated_at) VALUES(?,?,?,?,?)')
        .bind(id, editor.id, query.slice(0, 120) || 'Conversa IA', now(), now()).run();
      conversation = { id };
    }

    const modelSources = sources.slice(0, 12);
    const researchContext = modelSources.map(item =>
      String(item.position) + '. ' + item.title + '\nURL: ' + item.link + '\nResumo: ' + item.snippet
    ).join('\n\n');
    const prompt = [
      'És o assistente do BrowseIt. Responde em português claro e direto.',
      searchWeb && modelSources.length
        ? 'O utilizador pediu explicitamente uma pesquisa na internet e recebeste resultados atuais do Serper. Usa essas fontes, compara-as e inclui referências [1], [2] nas afirmações relevantes. Não inventes factos, datas ou citações. Distingue publicação e acontecimento. Se as fontes forem insuficientes, declara a limitação.'
        : searchWeb
          ? 'O utilizador pediu pesquisa na internet, mas o Serper não devolveu fontes. Não inventes fontes; responde com a informação geral disponível e declara a limitação.'
          : 'O utilizador não pediu pesquisa na internet. Não chames nem simules ferramentas web; responde com conhecimento geral e o contexto da conversa. Indica incerteza para dados que possam ter mudado.',
      webSearchError ? 'Aviso: ' + webSearchError : '',
      'Pergunta: ' + query,
      searchWeb ? 'Fontes web (até 12 das 50 fontes para contexto):\n' + (researchContext || 'Sem fontes.') : '',
    ].filter(Boolean).join('\n\n');

    const previous = await env.DB.prepare('SELECT role,content FROM ai_messages WHERE conversation_id=? ORDER BY created_at DESC LIMIT 10').bind(conversation.id).all();
    const messages = [
      ...((previous.results || []).reverse().map(item => ({ role: item.role, content: item.content }))),
      { role: 'user', content: prompt },
    ].slice(-12);
    const aiResponse = await fetch('https://openrouter.ai/api/v1/chat/completions', {
      method: 'POST',
      headers: { 'Authorization': 'Bearer ' + env.OPENROUTER_API_KEY, 'Content-Type': 'application/json', 'X-Title': 'BrowseIt IA' },
      body: JSON.stringify({ model: 'openrouter/free', messages, temperature: 0.2 }),
    });
    const aiData = await aiResponse.json().catch(() => ({}));
    if (!aiResponse.ok) return json({ error: aiData.error?.message || ('O modelo gratuito não respondeu (' + aiResponse.status + ').') }, 502);
    const answer = String(aiData.choices?.[0]?.message?.content || '').trim();
    if (!answer) return json({ error: 'O modelo não devolveu uma resposta.' }, 502);
    const ts = now();
    await env.DB.batch([
      env.DB.prepare("INSERT INTO ai_messages(id,conversation_id,role,content,model,created_at) VALUES(?,?,'user',?,?,?)")
        .bind(crypto.randomUUID(), conversation.id, query, searchWeb ? 'serper/openrouter-free' : 'openrouter/free', ts),
      env.DB.prepare("INSERT INTO ai_messages(id,conversation_id,role,content,model,created_at) VALUES(?,?,'assistant',?,?,?)")
        .bind(crypto.randomUUID(), conversation.id, answer, 'openrouter/free', ts),
      env.DB.prepare('UPDATE ai_conversations SET updated_at=? WHERE id=?').bind(ts, conversation.id),
    ]);
    await recordDailyActive(env, editor);
    return json({
      answer,
      sources: sources.slice(0, 50),
      images: images.slice(0, 100),
      conversationId: conversation.id,
      model: 'openrouter/free',
      webResearchRequested: searchWeb,
      webResearchAvailable: sources.length > 0 || images.length > 0,
      webSearchCached,
      imageSearchCached,
      webSearchError,
      sourceLimit: 50,
      imageLimit: 100,
      searchedAt: searchWeb ? new Date(ts * 1000).toISOString() : null,
    });
  }

  // Kept for compatibility with older clients. The current app fetches both
  // sources and images from /api/v1/ai/search only when Internet is enabled.
  if (path === '/api/v1/ai/images' && request.method === 'POST') {
    const editor = await requireEditor(request, env);
    if (!editor) return json({ error: 'Inicia sessão para utilizar a pesquisa com IA.' }, 401);
    if (!env.SERPER_API_KEY) return json({ error: 'A chave SERPER_API_KEY ainda não está configurada no Worker.' }, 503);
    const body = await readJson(request);
    const query = String(body.query || '').trim().slice(0, 500);
    if (!query) return json({ error: 'Escreve uma pergunta para procurar imagens.' }, 400);
    const requestedId = String(body.conversationId || '').trim();
    if (requestedId) {
      const conversation = await env.DB.prepare('SELECT id FROM ai_conversations WHERE id=? AND user_id=?').bind(requestedId, editor.id).first();
      if (!conversation) return json({ error: 'Esta conversa não pertence à tua conta.' }, 404);
    }
    try {
      const ts = now();
      await ensureAiSearchCache();
      const cached = await readAiSearchCache(query, 'images', ts);
      if (Array.isArray(cached)) return json({ images: cached.slice(0, 100), cached: true, imageLimit: 100 });
      const response = await fetch('https://google.serper.dev/images', {
        method: 'POST',
        headers: { 'X-API-KEY': env.SERPER_API_KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify({ q: query, gl: 'ao', hl: 'pt-pt', num: 100 }),
      });
      if (!response.ok) return json({ error: 'A pesquisa de imagens falhou (Serper ' + response.status + ').' }, 502);
      const data = await response.json().catch(() => ({}));
      const images = (Array.isArray(data.images) ? data.images : []).slice(0, 100).map(item => ({
        title: String(item.title || '').slice(0, 200),
        imageUrl: String(item.imageUrl || item.image_url || ''),
        link: String(item.link || item.source || ''),
        source: String(item.source || ''),
        imageWidth: Number(item.imageWidth || item.width || 0) || null,
        imageHeight: Number(item.imageHeight || item.height || 0) || null,
      })).filter(item => item.imageUrl.startsWith('https://'));
      await writeAiSearchCache(query, 'images', images, ts, 24 * 60 * 60);
      return json({ images, cached: false, imageLimit: 100 });
    } catch (_) {
      return json({ error: 'Não foi possível carregar imagens neste momento.' }, 502);
    }
  }

  // Browser-only cloud backup. App preferences and AI conversations stay local.
  if (path === '/api/v1/me/data/app-backup' && request.method === 'PUT') {
    const auth = await requireUser(request, env);
    if (!auth.ok) return json({ error: auth.error || 'Sessão inválida.' }, 401);
    const body = await readJson(request);
    const data = body && body.data;
    if (!data || typeof data !== 'object' || Array.isArray(data) || data.format !== 'looply-backup') {
      return json({ error: 'Formato de backup inválido.' }, 400);
    }
    if (data.preferences && Object.keys(data.preferences).length > 0) {
      return json({ error: 'As definições da aplicação não são sincronizadas.' }, 400);
    }
    const serialized = JSON.stringify(data);
    const byteLength = new TextEncoder().encode(serialized).length;
    if (byteLength > 1500000) return json({ error: 'O backup excede 1,5 MB. Reduz as miniaturas ou o histórico e tenta novamente.' }, 413);
    const ts = now();
    await env.DB.prepare(
      'INSERT INTO user_data(google_sub,namespace,data_json,updated_at) VALUES(?,?,?,?) ON CONFLICT(google_sub,namespace) DO UPDATE SET data_json=excluded.data_json,updated_at=excluded.updated_at'
    ).bind(auth.user.google_sub, 'app-backup', serialized, ts).run();
    return json({ ok: true, namespace: 'app-backup', updatedAt: ts, bytes: byteLength });
  }

  if (path === '/api/v1/me/data/app-backup' && request.method === 'GET') {
    const auth = await requireUser(request, env);
    if (!auth.ok) return json({ error: auth.error || 'Sessão inválida.' }, 401);
    const row = await env.DB.prepare(
      'SELECT data_json,updated_at FROM user_data WHERE google_sub=? AND namespace=? LIMIT 1'
    ).bind(auth.user.google_sub, 'app-backup').first();
    if (!row) return json({ data: null, updatedAt: null });
    try { return json({ data: JSON.parse(row.data_json), updatedAt: row.updated_at }); }
    catch (_) { return json({ error: 'O backup guardado está danificado.' }, 500); }
  }

  return null;
}
