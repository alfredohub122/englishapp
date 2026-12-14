/*
 * BrowseIt Community Worker extension 0004.
 * Import this module into the deployed community Worker and call
 * handleCommunityExtension(...) near the start of fetch(), inside its try block,
 * before the existing route handlers.
 *
 * Required injected helpers are the same helpers already defined in the live Worker:
 * json, readJson, now, requireEditor, requireAdminPanel, recordDailyActive,
 * mapPost, addPollCounts.
 */
export async function handleCommunityExtension(ctx) {
  const {
    request, env, path, url, json, readJson, now,
    requireEditor, requireAdminPanel, recordDailyActive, mapPost, addPollCounts,
  } = ctx;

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
      const post = await addPollCounts(env, mapPost(row, url.origin), viewer?.id || null);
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
      const post = await addPollCounts(env, mapPost(row, url.origin), editor.id);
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
      const post = await addPollCounts(env, mapPost(row, url.origin), viewer?.id || null);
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


  // Admin-only publishing. The app has no publisher for ordinary accounts.
  if (path === '/api/v1/admin/posts' && request.method === 'POST') {
    const admin = await requireAdminPanel(request, env);
    if (!admin) return json({ error: 'Acesso reservado a administradores.' }, 403);
    const body = await readJson(request);
    const title = String(body.title || '').trim().slice(0, 180);
    const content = String(body.content || '').trim().slice(0, 30000);
    const summary = String(body.summary || '').trim().slice(0, 500);
    if (!title || !content) return json({ error: 'Título e conteúdo são obrigatórios.' }, 400);
    const author = await env.DB.prepare("SELECT id,email,display_name FROM editorial_users WHERE role='owner' AND status='active' LIMIT 1").first();
    if (!author) return json({ error: 'A conta proprietária ainda não está configurada.' }, 409);
    const id = crypto.randomUUID();
    const ts = now();
    const tags = Array.isArray(body.tags) ? body.tags.map(x => String(x).replace(/^#/, '').trim().slice(0, 40)).filter(Boolean).slice(0, 12) : [];
    const category = String(body.category || 'Geral').trim().slice(0, 60) || 'Geral';
    await env.DB.prepare(`
      INSERT INTO posts(id,author_id,author_name,post_type,title,summary,content,content_format,category,tags_json,visibility,status,published_at,created_at,updated_at,author_email)
      VALUES(?,?,?,'article',?,?,?,'markdown',?,?,'public','published',?,?,?,?)
    `).bind(id, author.id, author.display_name, title, summary, content, category, JSON.stringify(tags), ts, ts, ts, author.email).run();
    return json({ ok: true, post: { id, title, summary, content, author_name: author.display_name, category, tags, status: 'published', published_at: ts } }, 201);
  }

  // Real-time web research: Serper sources/images + OpenRouter free model answer.
  if (path === '/api/v1/ai/search' && request.method === 'POST') {
    const editor = await requireEditor(request, env);
    if (!editor) return json({ error: 'Inicia sessão para utilizar a pesquisa com IA.' }, 401);
    if (!env.OPENROUTER_API_KEY) return json({ error: 'O serviço OpenRouter não está configurado.' }, 503);
    const body = await readJson(request);
    const query = String(body.query || '').trim().slice(0, 500);
    if (!query) return json({ error: 'Escreve uma pergunta para pesquisar.' }, 400);

    // Serper é opcional: sem essa chave o chat continua a responder através
    // do OpenRouter, apenas sem resultados web, imagens ou fontes.
    let searchData = {};
    let imageData = {};
    if (env.SERPER_API_KEY) {
      try {
        const serperHeaders = { 'X-API-KEY': env.SERPER_API_KEY, 'Content-Type': 'application/json' };
        const [searchResponse, imageResponse] = await Promise.all([
          fetch('https://google.serper.dev/search', { method: 'POST', headers: serperHeaders, body: JSON.stringify({ q: query, gl: 'ao', hl: 'pt-pt', num: 10 }) }),
          fetch('https://google.serper.dev/images', { method: 'POST', headers: serperHeaders, body: JSON.stringify({ q: query, gl: 'ao', hl: 'pt-pt', num: 12 }) }),
        ]);
        if (searchResponse.ok) searchData = await searchResponse.json().catch(() => ({}));
        if (imageResponse.ok) imageData = await imageResponse.json().catch(() => ({}));
      } catch (_) {
        // A falha de pesquisa web nunca bloqueia a resposta normal do chat.
        searchData = {};
        imageData = {};
      }
    }
    const sources = (Array.isArray(searchData.organic) ? searchData.organic : []).slice(0, 10).map((item, index) => ({
      position: index + 1,
      title: String(item.title || '').slice(0, 300),
      link: String(item.link || ''),
      snippet: String(item.snippet || '').slice(0, 1200),
      date: item.date || null,
    })).filter(item => item.link.startsWith('https://') || item.link.startsWith('http://'));
    const images = (Array.isArray(imageData.images) ? imageData.images : []).slice(0, 12).map(item => ({
      title: String(item.title || '').slice(0, 200),
      imageUrl: String(item.imageUrl || item.image_url || ''),
      link: String(item.link || item.source || ''),
      source: String(item.source || ''),
    })).filter(item => item.imageUrl.startsWith('https://'));

    const requestedId = String(body.conversationId || '').trim();
    let conversation = requestedId
      ? await env.DB.prepare('SELECT id FROM ai_conversations WHERE id=? AND user_id=?').bind(requestedId, editor.id).first()
      : null;
    if (!conversation) {
      const id = crypto.randomUUID();
      await env.DB.prepare('INSERT INTO ai_conversations(id,user_id,title,created_at,updated_at) VALUES(?,?,?,?,?)')
        .bind(id, editor.id, query.slice(0, 120) || 'Pesquisa IA', now(), now()).run();
      conversation = { id };
    }
    const hasWebResearch = sources.length > 0;
    const researchContext = sources.map(item => `${item.position}. ${item.title}\nURL: ${item.link}\nResumo: ${item.snippet}`).join('\n\n');
    const prompt = [
      'Responde em português claro e direto. Não afirmes que pesquisaste na internet se não recebeste resultados web.',
      hasWebResearch
        ? 'Usa as fontes abaixo para factos atuais. Se forem insuficientes ou divergentes, declara a incerteza. Não inventes números, datas ou citações. Inclui referências numeradas [1], [2] quando usares uma fonte e distingue a data de publicação da data do acontecimento quando ambas estiverem disponíveis.'
        : 'Não há resultados de pesquisa web disponíveis nesta configuração. Responde com conhecimento geral, indica quando uma informação pode estar desatualizada e não inventes citações ou fontes.',
      `Pergunta: ${query}`,
      `Resultados web:\n${researchContext || 'A pesquisa web não está configurada; responde sem alegar consulta em tempo real.'}`,
    ].join('\n\n');
    const previous = await env.DB.prepare('SELECT role,content FROM ai_messages WHERE conversation_id=? ORDER BY created_at DESC LIMIT 10').bind(conversation.id).all();
    const messages = [
      ...((previous.results || []).reverse().map(item => ({ role: item.role, content: item.content }))),
      { role: 'user', content: prompt },
    ].slice(-12);
    const aiResponse = await fetch('https://openrouter.ai/api/v1/chat/completions', {
      method: 'POST',
      headers: { 'Authorization': `Bearer ${env.OPENROUTER_API_KEY}`, 'Content-Type': 'application/json', 'X-Title': 'BrowseIt IA' },
      body: JSON.stringify({ model: 'openrouter/free', messages, temperature: 0.2 }),
    });
    const aiData = await aiResponse.json().catch(() => ({}));
    if (!aiResponse.ok) return json({ error: aiData.error?.message || `O modelo gratuito não respondeu (${aiResponse.status}).` }, 502);
    const answer = String(aiData.choices?.[0]?.message?.content || '').trim();
    if (!answer) return json({ error: 'O modelo não devolveu uma resposta.' }, 502);
    const ts = now();
    await env.DB.batch([
      env.DB.prepare('INSERT INTO ai_messages(id,conversation_id,role,content,model,created_at) VALUES(?,?,\'user\',?,?,?)')
        .bind(crypto.randomUUID(), conversation.id, query, 'serper/openrouter-free', ts),
      env.DB.prepare('INSERT INTO ai_messages(id,conversation_id,role,content,model,created_at) VALUES(?,?,\'assistant\',?,?,?)')
        .bind(crypto.randomUUID(), conversation.id, answer, 'openrouter/free', ts),
      env.DB.prepare('UPDATE ai_conversations SET updated_at=? WHERE id=?').bind(ts, conversation.id),
    ]);
    await recordDailyActive(env, editor);
    return json({ answer, sources, images, conversationId: conversation.id, model: 'openrouter/free', webResearchAvailable: hasWebResearch, searchedAt: new Date(ts * 1000).toISOString() });
  }

  return null;
}
