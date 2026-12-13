const GOOGLE_CERTS_URL = 'https://www.googleapis.com/oauth2/v3/certs';
const SESSION_SECONDS = 60 * 60 * 24 * 30;
const CHALLENGE_SECONDS = 5 * 60;
const MAX_JSON_BYTES = 5 * 1024 * 1024;

let cachedGoogleKeys = null;
let cachedGoogleKeysUntil = 0;

export default {
  async fetch(request, env) {
    const cors = corsHeaders(request, env);
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: cors });
    }

    try {
      const url = new URL(request.url);
      const path = url.pathname.replace(/\/+$/, '') || '/';

      if (request.method === 'GET' && path === '/health') {
        return json({ ok: true, service: 'BrowseIt Auth Worker' }, 200, cors);
      }

      if (request.method === 'GET' && path === '/api/v1/news/feed') {
        return await serveNewsFeed(request, url, env, cors);
      }

      if (request.method === 'GET' && path === '/api/v1/news/status') {
        return await serveNewsStatus(env, cors);
      }

      if (request.method === 'POST' && path === '/api/v1/auth/challenge') {
        const nonce = randomToken(32);
        const now = Math.floor(Date.now() / 1000);
        await env.DB.prepare('DELETE FROM auth_challenges WHERE expires_at <= ?').bind(now).run();
        await env.DB.prepare(
          'INSERT INTO auth_challenges (nonce_hash, expires_at, created_at) VALUES (?, ?, ?)',
        ).bind(await sha256Hex(nonce), now + CHALLENGE_SECONDS, now).run();
        return json({ nonce, expiresIn: CHALLENGE_SECONDS }, 200, cors);
      }

      if (request.method === 'POST' && path === '/api/v1/auth/google') {
        const body = await readJson(request);
        const idToken = stringValue(body.idToken);
        const nonce = stringValue(body.nonce);
        if (!idToken || !nonce) return json({ error: 'idToken e nonce são obrigatórios.' }, 400, cors);

        const claims = await verifyGoogleIdToken(idToken, env.GOOGLE_WEB_CLIENT_ID);
        if (claims.nonce !== nonce) return json({ error: 'O nonce do ID token não corresponde ao pedido.' }, 401, cors);

        const nonceHash = await sha256Hex(nonce);
        const consumedChallenge = await env.DB.prepare(
          'DELETE FROM auth_challenges WHERE nonce_hash = ? AND expires_at > ?',
        ).bind(nonceHash, Math.floor(Date.now() / 1000)).run();
        if ((consumedChallenge.meta?.changes ?? 0) !== 1) {
          return json({ error: 'Desafio de autenticação expirado ou já utilizado. Tenta novamente.' }, 401, cors);
        }

        const subject = stringValue(claims.sub);
        const email = stringValue(claims.email);
        if (!subject || !email || claims.email_verified !== true) {
          return json({ error: 'A conta Google não possui um endereço de email verificado.' }, 403, cors);
        }

        const now = Math.floor(Date.now() / 1000);
        await env.DB.prepare(`
          INSERT INTO users (google_sub, email, display_name, picture_url, locale, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?)
          ON CONFLICT(google_sub) DO UPDATE SET
            email = excluded.email,
            display_name = excluded.display_name,
            picture_url = excluded.picture_url,
            locale = excluded.locale,
            updated_at = excluded.updated_at
        `).bind(
          subject,
          email,
          stringValue(claims.name),
          stringValue(claims.picture),
          stringValue(claims.locale),
          now,
          now,
        ).run();

        const sessionToken = randomToken(48);
        const sessionHash = await sha256Hex(sessionToken);
        await env.DB.prepare(
          'INSERT INTO sessions (token_hash, google_sub, created_at, expires_at) VALUES (?, ?, ?, ?)',
        ).bind(sessionHash, subject, now, now + SESSION_SECONDS).run();

        return json({
          sessionToken,
          expiresIn: SESSION_SECONDS,
          user: {
            id: subject,
            email,
            displayName: stringValue(claims.name),
            photoUrl: stringValue(claims.picture),
            locale: stringValue(claims.locale),
          },
        }, 200, cors);
      }

      if (request.method === 'GET' && path === '/api/v1/me') {
        const auth = await requireUser(request, env);
        if (!auth.ok) return json({ error: auth.error }, 401, cors);
        return json({ user: publicUser(auth.user) }, 200, cors);
      }

      if (request.method === 'POST' && path === '/api/v1/auth/logout') {
        const token = bearerToken(request);
        if (token) await env.DB.prepare('DELETE FROM sessions WHERE token_hash = ?').bind(await sha256Hex(token)).run();
        return json({ ok: true }, 200, cors);
      }

      if (request.method === 'GET' && path === '/api/v1/me/export') {
        const auth = await requireUser(request, env);
        if (!auth.ok) return json({ error: auth.error }, 401, cors);
        const rows = await env.DB.prepare(
          'SELECT namespace, data_json, updated_at FROM user_data WHERE google_sub = ? ORDER BY namespace',
        ).bind(auth.user.google_sub).all();
        const data = {};
        for (const row of rows.results || []) {
          try { data[row.namespace] = JSON.parse(row.data_json); } catch { data[row.namespace] = null; }
        }
        return json({
          exportedAt: new Date().toISOString(),
          user: publicUser(auth.user),
          data,
        }, 200, cors);
      }

      if (request.method === 'POST' && path === '/api/v1/me/import') {
        const auth = await requireUser(request, env);
        if (!auth.ok) return json({ error: auth.error }, 401, cors);
        const body = await readJson(request);
        const data = body.data;
        if (!data || typeof data !== 'object' || Array.isArray(data)) {
          return json({ error: 'O campo data deve ser um objeto JSON.' }, 400, cors);
        }
        const now = Math.floor(Date.now() / 1000);
        const statements = [];
        for (const [namespace, value] of Object.entries(data)) {
          if (!validNamespace(namespace)) continue;
          statements.push(env.DB.prepare(`
            INSERT INTO user_data (google_sub, namespace, data_json, updated_at)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(google_sub, namespace) DO UPDATE SET
              data_json = excluded.data_json,
              updated_at = excluded.updated_at
          `).bind(auth.user.google_sub, namespace, JSON.stringify(value), now));
        }
        if (statements.length) await env.DB.batch(statements);
        return json({ ok: true, namespacesStored: statements.length }, 200, cors);
      }

      const dataMatch = path.match(/^\/api\/v1\/me\/data\/([A-Za-z0-9._-]{1,64})$/);
      if (dataMatch) {
        const auth = await requireUser(request, env);
        if (!auth.ok) return json({ error: auth.error }, 401, cors);
        const namespace = dataMatch[1];

        if (request.method === 'GET') {
          const row = await env.DB.prepare(
            'SELECT data_json, updated_at FROM user_data WHERE google_sub = ? AND namespace = ?',
          ).bind(auth.user.google_sub, namespace).first();
          if (!row) return json({ namespace, data: null, updatedAt: null }, 200, cors);
          let data;
          try { data = JSON.parse(row.data_json); } catch { data = null; }
          return json({ namespace, data, updatedAt: row.updated_at }, 200, cors);
        }

        if (request.method === 'PUT') {
          const body = await readJson(request);
          if (!Object.prototype.hasOwnProperty.call(body, 'data')) {
            return json({ error: 'O campo data é obrigatório.' }, 400, cors);
          }
          const serialized = JSON.stringify(body.data);
          if (serialized.length > MAX_JSON_BYTES) return json({ error: 'O conjunto de dados excede o limite de 5 MB.' }, 413, cors);
          const now = Math.floor(Date.now() / 1000);
          await env.DB.prepare(`
            INSERT INTO user_data (google_sub, namespace, data_json, updated_at)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(google_sub, namespace) DO UPDATE SET
              data_json = excluded.data_json,
              updated_at = excluded.updated_at
          `).bind(auth.user.google_sub, namespace, serialized, now).run();
          return json({ ok: true, namespace, updatedAt: now }, 200, cors);
        }

        if (request.method === 'DELETE') {
          await env.DB.prepare('DELETE FROM user_data WHERE google_sub = ? AND namespace = ?')
            .bind(auth.user.google_sub, namespace).run();
          return json({ ok: true }, 200, cors);
        }
      }

      if (request.method === 'DELETE' && path === '/api/v1/me') {
        const auth = await requireUser(request, env);
        if (!auth.ok) return json({ error: auth.error }, 401, cors);
        await env.DB.prepare('DELETE FROM users WHERE google_sub = ?').bind(auth.user.google_sub).run();
        return json({ ok: true, deleted: true }, 200, cors);
      }

      return json({ error: 'Endpoint não encontrado.' }, 404, cors);
    } catch (error) {
      const message = error instanceof SyntaxError ? 'JSON inválido.' : (error?.message || 'Erro interno.');
      const status = error?.statusCode || 500;
      return json({ error: message }, status, cors);
    }
  },

  async scheduled(controller, env, ctx) {
    const task = runNewsMaintenance(env, controller).catch(error => {
      console.error('BrowseIt news maintenance failed', error);
      throw error;
    });
    ctx.waitUntil(task);
  },
};

async function verifyGoogleIdToken(token, expectedAudience) {
  if (!expectedAudience || expectedAudience.includes('PASTE_WEB_CLIENT_ID_HERE')) {
    throw Object.assign(new Error('Configure GOOGLE_WEB_CLIENT_ID no Worker.'), { statusCode: 503 });
  }
  const parts = token.split('.');
  if (parts.length !== 3) throw Object.assign(new Error('ID token malformado.'), { statusCode: 401 });

  const header = decodeJson(parts[0]);
  const claims = decodeJson(parts[1]);
  if (header.alg !== 'RS256' || !header.kid) {
    throw Object.assign(new Error('Algoritmo ou chave do ID token não aceite.'), { statusCode: 401 });
  }

  let jwk = await getGoogleKey(header.kid);
  if (!jwk) {
    await refreshGoogleKeys();
    jwk = cachedGoogleKeys.find(key => key.kid === header.kid && key.kty === 'RSA' && (!key.use || key.use === 'sig')) || null;
  }
  if (!jwk) throw Object.assign(new Error('A chave pública do Google não foi encontrada.'), { statusCode: 401 });
  const publicKey = await crypto.subtle.importKey(
    'jwk',
    jwk,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['verify'],
  );
  const validSignature = await crypto.subtle.verify(
    'RSASSA-PKCS1-v1_5',
    publicKey,
    base64UrlToBytes(parts[2]),
    new TextEncoder().encode(`${parts[0]}.${parts[1]}`),
  );
  if (!validSignature) throw Object.assign(new Error('Assinatura do ID token inválida.'), { statusCode: 401 });

  const now = Math.floor(Date.now() / 1000);
  const audienceValid = claims.aud === expectedAudience ||
    (Array.isArray(claims.aud) && claims.aud.includes(expectedAudience));
  if (!audienceValid) throw Object.assign(new Error('Audience do ID token inválida.'), { statusCode: 401 });
  if (claims.azp && claims.azp !== expectedAudience) {
    throw Object.assign(new Error('Authorized party do ID token inválida.'), { statusCode: 401 });
  }
  if (claims.iss !== 'https://accounts.google.com' && claims.iss !== 'accounts.google.com') {
    throw Object.assign(new Error('Issuer do ID token inválido.'), { statusCode: 401 });
  }
  if (typeof claims.exp !== 'number' || claims.exp <= now) {
    throw Object.assign(new Error('ID token expirado.'), { statusCode: 401 });
  }
  if (typeof claims.iat !== 'number' || claims.iat > now + 120 || claims.iat < now - 3600) {
    throw Object.assign(new Error('Data de emissão do ID token inválida.'), { statusCode: 401 });
  }
  if (typeof claims.sub !== 'string' || claims.sub.length < 5) {
    throw Object.assign(new Error('Identificador Google ausente.'), { statusCode: 401 });
  }
  return claims;
}

async function getGoogleKey(kid) {
  if (!cachedGoogleKeys || cachedGoogleKeysUntil <= Date.now()) await refreshGoogleKeys();
  return cachedGoogleKeys.find(key => key.kid === kid && key.kty === 'RSA' && (!key.use || key.use === 'sig')) || null;
}

async function refreshGoogleKeys() {
  const response = await fetch(GOOGLE_CERTS_URL, { cf: { cacheTtl: 1800, cacheEverything: true } });
  if (!response.ok) throw Object.assign(new Error('Não foi possível obter as chaves públicas do Google.'), { statusCode: 503 });
  const body = await response.json();
  cachedGoogleKeys = Array.isArray(body.keys) ? body.keys : [];
  const cacheControl = response.headers.get('Cache-Control') || '';
  const maxAge = Number(cacheControl.match(/max-age=(\d+)/i)?.[1] || 1800);
  cachedGoogleKeysUntil = Date.now() + Math.max(60, Math.min(maxAge, 86400)) * 1000;
}

async function requireUser(request, env) {
  const token = bearerToken(request);
  if (!token) return { ok: false, error: 'Sessão em falta.' };
  const tokenHash = await sha256Hex(token);
  const now = Math.floor(Date.now() / 1000);
  const row = await env.DB.prepare(`
    SELECT users.google_sub, users.email, users.display_name, users.picture_url, users.locale,
           sessions.expires_at
    FROM sessions
    INNER JOIN users ON users.google_sub = sessions.google_sub
    WHERE sessions.token_hash = ? AND sessions.expires_at > ?
  `).bind(tokenHash, now).first();
  if (!row) {
    await env.DB.prepare('DELETE FROM sessions WHERE token_hash = ?').bind(tokenHash).run();
    return { ok: false, error: 'Sessão inválida ou expirada.' };
  }
  return { ok: true, user: row };
}

function publicUser(user) {
  return {
    id: user.google_sub,
    email: user.email,
    displayName: user.display_name,
    photoUrl: user.picture_url,
    locale: user.locale,
  };
}

async function readJson(request) {
  const declaredLength = Number(request.headers.get('Content-Length') || 0);
  if (declaredLength > MAX_JSON_BYTES) throw Object.assign(new Error('Pedido excede o limite de 5 MB.'), { statusCode: 413 });
  const text = await request.text();
  if (text.length > MAX_JSON_BYTES) throw Object.assign(new Error('Pedido excede o limite de 5 MB.'), { statusCode: 413 });
  const body = JSON.parse(text || '{}');
  if (!body || typeof body !== 'object' || Array.isArray(body)) throw Object.assign(new Error('O corpo deve ser um objeto JSON.'), { statusCode: 400 });
  return body;
}

function corsHeaders(request, env) {
  const origin = request.headers.get('Origin');
  const configured = env.ALLOWED_ORIGIN || '*';
  const allowOrigin = configured === '*' ? '*' : (origin === configured ? origin : 'null');
  return {
    'Access-Control-Allow-Origin': allowOrigin,
    'Access-Control-Allow-Methods': 'GET,POST,PUT,DELETE,OPTIONS',
    'Access-Control-Allow-Headers': 'Authorization,Content-Type,If-None-Match,If-Modified-Since',
    'Access-Control-Max-Age': '86400',
    'Vary': 'Origin',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
  };
}

function json(value, status, headers) {
  return new Response(JSON.stringify(value), {
    status,
    headers: { ...headers, 'Content-Type': 'application/json; charset=utf-8' },
  });
}

function stringValue(value) {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function validNamespace(value) {
  return /^[A-Za-z0-9._-]{1,64}$/.test(value);
}

function bearerToken(request) {
  const header = request.headers.get('Authorization') || '';
  const match = header.match(/^Bearer\s+(.+)$/i);
  return match ? match[1].trim() : null;
}

function randomToken(byteLength) {
  const bytes = new Uint8Array(byteLength);
  crypto.getRandomValues(bytes);
  return bytesToBase64Url(bytes);
}

async function sha256Hex(value) {
  const bytes = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  return [...new Uint8Array(bytes)].map(byte => byte.toString(16).padStart(2, '0')).join('');
}

function decodeJson(value) {
  try {
    return JSON.parse(new TextDecoder().decode(base64UrlToBytes(value)));
  } catch {
    throw Object.assign(new Error('Conteúdo JWT inválido.'), { statusCode: 401 });
  }
}

function base64UrlToBytes(value) {
  const base64 = value.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - value.length % 4) % 4);
  const binary = atob(base64);
  const bytes = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index++) bytes[index] = binary.charCodeAt(index);
  return bytes;
}

function bytesToBase64Url(bytes) {
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

// -----------------------------------------------------------------------------
// BrowseIt News Aggregator
// Phone clients consume one compact JSON feed. Feed discovery, polling, parsing
// and deduplication happen in this Worker, outside the mobile data connection.
// -----------------------------------------------------------------------------
const NEWS_DIRECTORY_INDEX = 'https://safeandinformed.com/feeds';
const PLENARY_TREE_API = 'https://api.github.com/repos/plenaryapp/awesome-rss-feeds/git/trees/master?recursive=1';
const TIDINGS_OPML_URL = 'https://github.com/fuxiaoai/tidings-rss/releases/latest/download/tidings-all.opml';
const GDELT_DOC_API = 'https://api.gdeltproject.org/api/v2/doc/doc';
const NEWS_MAX_FEED_BYTES = 256 * 1024;
const NEWS_MAX_OPML_BYTES = 1024 * 1024;
const NEWS_OPML_IMPORT_CHUNK_SIZE = 35;
const NEWS_FEED_POLL_LIMIT = 2;
const NEWS_DOMAIN_DISCOVERY_LIMIT = 1;
const NEWS_MAX_ITEMS_PER_SOURCE = 12;
const NEWS_RETENTION_SECONDS = 60 * 60 * 24 * 7;
const NEWS_SOURCE_RECHECK_SECONDS = 60 * 60 * 24;
const NEWS_USER_AGENT = 'BrowseItNewsAggregator/1.0 (+https://github.com/alfredohub122/englishapp)';
const NEWS_GDELT_QUERIES = [
  '(international OR geopolitics OR diplomacy OR election OR conflict OR "world economy" OR climate OR energy)',
  '(Africa OR Angola OR Nigeria OR Ghana OR Mozambique OR Kenya OR "South Africa" OR "African Union")',
  '(technology OR software OR cybersecurity OR "artificial intelligence" OR science OR space)',
  '(business OR economy OR finance OR markets OR trade OR inflation OR energy)',
  '(football OR soccer OR FIFA OR UEFA OR Olympics OR basketball OR tennis)',
];
const NEWS_SOCIAL_HOSTS = new Set([
  'facebook.com', 'instagram.com', 'tiktok.com', 'youtube.com', 'youtu.be',
  'x.com', 'twitter.com', 'reddit.com', 'pinterest.com', 'telegram.me',
  't.me', 'whatsapp.com', 'threads.net',
]);

function newsCors(baseHeaders) {
  return {
    ...baseHeaders,
    'Cache-Control': 'public, max-age=60, s-maxage=120, stale-while-revalidate=300',
    'Access-Control-Expose-Headers': 'ETag,Last-Modified,Cache-Control',
  };
}

async function serveNewsFeed(request, url, env, cors) {
  if (!env.DB) return json({ error: 'A base D1 não está configurada.' }, 503, cors);
  const limit = Math.max(1, Math.min(120, Number.parseInt(url.searchParams.get('limit') || '100', 10) || 100));
  const category = cleanFilter(url.searchParams.get('category'));
  const country = cleanFilter(url.searchParams.get('country'));
  const cacheUrl = new URL(url.toString());
  cacheUrl.searchParams.set('limit', String(limit));
  if (category) cacheUrl.searchParams.set('category', category); else cacheUrl.searchParams.delete('category');
  if (country) cacheUrl.searchParams.set('country', country); else cacheUrl.searchParams.delete('country');
  const cacheKey = new Request(cacheUrl.toString(), { method: 'GET' });
  const cache = globalThis.caches?.default;
  if (cache) {
    const cached = await cache.match(cacheKey);
    if (cached) {
      const etag = cached.headers.get('ETag');
      if (etagMatches(request.headers.get('If-None-Match'), etag)) {
        return new Response(null, { status: 304, headers: { ...cors, 'ETag': etag || '', 'Cache-Control': cached.headers.get('Cache-Control') || newsCors(cors)['Cache-Control'] } });
      }
      return new Response(cached.body, { status: 200, headers: mergeHeaders(cached.headers, cors) });
    }
  }

  const conditions = [];
  const bindings = [];
  if (category) {
    conditions.push('LOWER(COALESCE(category, \'\')) = LOWER(?)');
    bindings.push(category);
  }
  if (country) {
    conditions.push('LOWER(COALESCE(country, \'\')) = LOWER(?)');
    bindings.push(country);
  }
  const where = conditions.length ? `WHERE ${conditions.join(' AND ')}` : '';
  const rows = await env.DB.prepare(`
    SELECT item_id, title, publisher, summary, canonical_url, image_url,
           published_at, category, language, country, fetched_at
    FROM news_feed_items
    ${where}
    ORDER BY COALESCE(published_at, '') DESC, fetched_at DESC
    LIMIT ?
  `).bind(...bindings, limit).all();
  const items = (rows.results || []).map(row => ({
    id: row.item_id,
    title: row.title,
    publisher: row.publisher,
    summary: row.summary || '',
    url: row.canonical_url,
    imageUrl: row.image_url || null,
    publishedAt: row.published_at || null,
    category: row.category || null,
    language: row.language || null,
    country: row.country || null,
  }));
  const latestFetched = (rows.results || []).reduce((latest, row) => Math.max(latest, Number(row.fetched_at || 0)), 0);
  const etag = `W/"browseit-news-${latestFetched}-${items.length}-${limit}-${hashText(`${category}|${country}`)}"`;
  if (etagMatches(request.headers.get('If-None-Match'), etag)) {
    return new Response(null, { status: 304, headers: { ...newsCors(cors), ETag: etag } });
  }
  const payload = {
    schemaVersion: 1,
    generatedAt: new Date().toISOString(),
    count: items.length,
    items,
  };
  const response = new Response(JSON.stringify(payload), {
    status: 200,
    headers: { ...newsCors(cors), 'Content-Type': 'application/json; charset=utf-8', ETag: etag },
  });
  if (cache) await cache.put(cacheKey, response.clone());
  return response;
}

async function serveNewsStatus(env, cors) {
  if (!env.DB) return json({ error: 'A base D1 não está configurada.' }, 503, cors);
  const [sources, items, pages, domains] = await Promise.all([
    env.DB.prepare('SELECT COUNT(*) AS total, SUM(CASE WHEN active = 1 THEN 1 ELSE 0 END) AS active FROM news_sources').first(),
    env.DB.prepare('SELECT COUNT(*) AS total, MAX(fetched_at) AS lastUpdate FROM news_feed_items').first(),
    env.DB.prepare('SELECT COUNT(*) AS total, SUM(CASE WHEN last_imported_at IS NOT NULL THEN 1 ELSE 0 END) AS imported FROM news_directory_pages').first(),
    env.DB.prepare('SELECT COUNT(*) AS total FROM news_discovered_hosts').first(),
  ]);
  return json({
    sources: Number(sources?.total || 0),
    activeSources: Number(sources?.active || 0),
    articles: Number(items?.total || 0),
    lastUpdate: items?.lastUpdate ? new Date(Number(items.lastUpdate) * 1000).toISOString() : null,
    catalogPages: Number(pages?.total || 0),
    importedCatalogPages: Number(pages?.imported || 0),
    gdeltDiscoveredDomains: Number(domains?.total || 0),
  }, 200, { ...cors, 'Cache-Control': 'no-store' });
}

function etagMatches(header, etag) {
  if (!header || !etag) return false;
  return header.split(',').some(value => value.trim() === '*' || value.trim() === etag || value.trim().replace(/^W\//, '') === etag.replace(/^W\//, ''));
}

function mergeHeaders(primary, extra) {
  const headers = new Headers(primary);
  for (const [key, value] of Object.entries(extra || {})) {
    if (!headers.has(key) || key.toLowerCase() === 'access-control-allow-origin' || key.toLowerCase() === 'vary') {
      headers.set(key, value);
    }
  }
  return headers;
}

function cleanFilter(value) {
  if (!value) return '';
  return value.trim().slice(0, 48).replace(/[\u0000-\u001f]/g, '');
}

async function runNewsMaintenance(env, controller) {
  if (!env.DB) throw new Error('D1 binding DB não configurada para o agregador de notícias.');
  const now = Math.floor(Date.now() / 1000);
  console.log('BrowseIt news job started', { cron: controller?.cron || 'manual', at: now });

  await refreshSafeInformedDirectory(env, now);
  await refreshPlenaryDirectory(env, now);
  await refreshTidingsDirectory(env, now);
  await importDirectoryPages(env, now);
  await ingestGdeltIfDue(env, now);
  await discoverRssForGdeltDomains(env, now);
  await pollRssFeeds(env, now);
  await pruneNewsItems(env, now);

  console.log('BrowseIt news job finished');
}

async function refreshSafeInformedDirectory(env, now) {
  if (await stateNumber(env.DB, 'safe_directory_index_at') > now - 86400) return;
  try {
    const { response, text } = await fetchPublicText(NEWS_DIRECTORY_INDEX, {
      headers: { 'User-Agent': NEWS_USER_AGENT, 'Accept': 'text/html' },
      maxBytes: NEWS_MAX_OPML_BYTES,
      timeoutMs: 8000,
    });
    if (!response.ok) throw new Error(`Safe & Informed index HTTP ${response.status}`);
    const countryStart = text.toLowerCase().indexOf('by country');
    const subjectStart = text.toLowerCase().indexOf('by subject');
    const magazinesStart = text.toLowerCase().indexOf('magazines');
    const countryHtml = countryStart >= 0 ? text.slice(countryStart, subjectStart > countryStart ? subjectStart : undefined) : '';
    const subjectHtml = subjectStart >= 0 ? text.slice(subjectStart, magazinesStart > subjectStart ? magazinesStart : undefined) : '';
    const pages = [
      ...extractDirectoryAnchors(countryHtml, 'safe-informed', 'country'),
      ...extractDirectoryAnchors(subjectHtml, 'safe-informed', 'category'),
    ];
    await upsertDirectoryPages(env.DB, pages);
    await setNewsState(env.DB, 'safe_directory_index_at', String(now));
    console.log('Safe & Informed directory pages queued', pages.length);
  } catch (error) {
    await setNewsState(env.DB, 'safe_directory_index_at', String(now - 23 * 3600));
    console.warn('Safe & Informed directory refresh failed', String(error));
  }
}

function extractDirectoryAnchors(html, source, kind) {
  const output = [];
  const pattern = /<a\b([^>]*\bhref\s*=\s*(["'])(.*?)\2[^>]*)>([\s\S]*?)<\/a>/gi;
  let match;
  while ((match = pattern.exec(html)) !== null) {
    const href = decodeXml(match[3] || '');
    if (!/^\/feeds\/[a-z0-9-]+\/?$/i.test(href)) continue;
    const slug = href.replace(/^\/feeds\//i, '').replace(/\/$/, '');
    if (!slug || slug === 'index') continue;
    const label = cleanFeedText(match[4]).replace(/[\u{1F1E6}-\u{1F1FF}]/gu, '').replace(/\s*\d[\d,]*\s+feeds?\s*$/i, '').trim() || titleFromSlug(slug);
    const pageUrl = `https://safeandinformed.com/feeds/${encodeURIComponent(slug)}`;
    output.push({
      pageKey: `safe-informed:${slug}`,
      catalogSource: source,
      catalogUrl: pageUrl,
      category: kind === 'category' ? normalizeCategory(label) : null,
      country: kind === 'country' ? label : null,
    });
  }
  return output;
}

async function refreshPlenaryDirectory(env, now) {
  if (await stateNumber(env.DB, 'plenary_tree_at') > now - 86400) return;
  try {
    const { response, text } = await fetchPublicText(PLENARY_TREE_API, {
      headers: {
        'User-Agent': NEWS_USER_AGENT,
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      },
      maxBytes: 1024 * 1024,
      timeoutMs: 10000,
    });
    if (!response.ok) throw new Error(`Plenary GitHub API HTTP ${response.status}`);
    const body = JSON.parse(text);
    const pages = [];
    for (const file of body.tree || []) {
      if (file.type !== 'blob' || !/\.opml$/i.test(file.path || '')) continue;
      const parts = file.path.split('/');
      const folder = parts[0];
      if (folder !== 'countries' && folder !== 'recommended') continue;
      const label = parts[parts.length - 1].replace(/\.opml$/i, '').replace(/[_-]+/g, ' ').trim();
      const rawPath = file.path.split('/').map(part => encodeURIComponent(part)).join('/');
      pages.push({
        pageKey: `plenary:${file.path}`,
        catalogSource: 'plenary-cc0',
        catalogUrl: `https://raw.githubusercontent.com/plenaryapp/awesome-rss-feeds/master/${rawPath}`,
        category: folder === 'recommended' ? normalizeCategory(label) : null,
        country: folder === 'countries' ? label : null,
      });
    }
    await upsertDirectoryPages(env.DB, pages);
    await setNewsState(env.DB, 'plenary_tree_at', String(now));
    console.log('Plenary OPML files queued', pages.length);
  } catch (error) {
    await setNewsState(env.DB, 'plenary_tree_at', String(now - 23 * 3600));
    console.warn('Plenary directory refresh failed', String(error));
  }
}

async function refreshTidingsDirectory(env, now) {
  if (await stateNumber(env.DB, 'tidings_opml_at') > now - 86400) return;
  try {
    await upsertDirectoryPages(env.DB, [{
      pageKey: 'tidings:all-cc0',
      catalogSource: 'tidings-cc0',
      catalogUrl: TIDINGS_OPML_URL,
      category: null,
      country: null,
    }]);
    await setNewsState(env.DB, 'tidings_opml_at', String(now));
    console.log('Tidings OPML catalog queued', 718, 'feeds (CC0-1.0)');
  } catch (error) {
    await setNewsState(env.DB, 'tidings_opml_at', String(now - 23 * 3600));
    console.warn('Tidings OPML catalog refresh failed', String(error));
  }
}

async function upsertDirectoryPages(db, pages) {
  const statements = pages.map(page => db.prepare(`
    INSERT INTO news_directory_pages
      (page_key, catalog_source, catalog_url, category, country, created_at)
    VALUES (?, ?, ?, ?, ?, ?)
    ON CONFLICT(page_key) DO UPDATE SET
      catalog_url = excluded.catalog_url,
      category = COALESCE(excluded.category, news_directory_pages.category),
      country = COALESCE(excluded.country, news_directory_pages.country)
  `).bind(page.pageKey, page.catalogSource, page.catalogUrl, page.category, page.country, Math.floor(Date.now() / 1000)));
  await runD1Batches(db, statements);
}

async function importDirectoryPages(env, now) {
  const due = await env.DB.prepare(`
    SELECT page_key, catalog_source, catalog_url, category, country,
           failure_count, opml_content, opml_cursor
    FROM news_directory_pages
    WHERE opml_content IS NOT NULL
       OR (
         (last_imported_at IS NULL OR last_imported_at < ?)
         AND (last_attempt_at IS NULL OR last_attempt_at < ?)
       )
    ORDER BY CASE WHEN opml_content IS NOT NULL THEN 0 ELSE 1 END,
             COALESCE(last_imported_at, 0), COALESCE(last_attempt_at, 0)
    LIMIT 1
  `).bind(now - 7 * 86400, now - 3600).first();
  if (!due) return;

  let opml = due.opml_content;
  let cursor = Number(due.opml_cursor || 0);
  try {
    if (!opml) {
      const catalogUrl = new URL(due.catalog_url);
      const isSafeInformedDownload = due.catalog_source === 'safe-informed' &&
        catalogUrl.hostname === 'directory.safeandinformed.com' &&
        catalogUrl.pathname === '/api/download' &&
        catalogUrl.searchParams.get('format') === 'opml';

      if (due.catalog_source === 'safe-informed' && !isSafeInformedDownload) {
        const { response: pageResponse, text: pageHtml, finalUrl } = await fetchPublicText(due.catalog_url, {
          headers: { 'User-Agent': NEWS_USER_AGENT, 'Accept': 'text/html,application/xhtml+xml' },
          maxBytes: 256 * 1024,
          timeoutMs: 9000,
        });
        if (!pageResponse.ok) throw new Error(`Página RSS directory HTTP ${pageResponse.status}`);
        const downloadUrl = discoverSafeInformedOpmlDownload(pageHtml, finalUrl || due.catalog_url);
        if (!downloadUrl) throw new Error('A página Safe & Informed não contém um link OPML público.');
        await env.DB.prepare('UPDATE news_directory_pages SET catalog_url = ? WHERE page_key = ?')
          .bind(downloadUrl, due.page_key).run();
        catalogUrl.href = downloadUrl;
      }

      const { response, text } = await fetchPublicText(catalogUrl.href, {
        headers: { 'User-Agent': NEWS_USER_AGENT, 'Accept': 'application/xml,text/xml,*/*;q=0.8' },
        maxBytes: NEWS_MAX_OPML_BYTES,
        timeoutMs: 10000,
      });
      if (!response.ok) throw new Error(`OPML HTTP ${response.status}`);
      opml = text;
      cursor = 0;
      await env.DB.prepare(`
        UPDATE news_directory_pages
        SET opml_content = ?, opml_cursor = 0, last_attempt_at = ?, failure_count = 0
        WHERE page_key = ?
      `).bind(opml, now, due.page_key).run();
    }

    const chunkSize = Math.max(10, Math.min(60, Number.parseInt(env.NEWS_OPML_IMPORT_CHUNK_SIZE || String(NEWS_OPML_IMPORT_CHUNK_SIZE), 10) || NEWS_OPML_IMPORT_CHUNK_SIZE));
    const parsed = parseOpmlChunk(opml, due, cursor, chunkSize);
    if (parsed.sources.length) {
      await upsertNewsSources(env.DB, parsed.sources, due.catalog_source, now);
    }

    if (parsed.complete) {
      await env.DB.prepare(`
        UPDATE news_directory_pages
        SET opml_content = NULL, opml_cursor = 0, last_attempt_at = ?,
            last_imported_at = ?, failure_count = 0
        WHERE page_key = ?
      `).bind(now, now, due.page_key).run();
      console.log('Imported OPML page', due.page_key, 'sources', parsed.totalSources);
    } else {
      await env.DB.prepare(`
        UPDATE news_directory_pages
        SET opml_cursor = ?, last_attempt_at = ?, failure_count = 0
        WHERE page_key = ?
      `).bind(parsed.cursor, now, due.page_key).run();
      console.log('Imported OPML chunk', due.page_key, parsed.sources.length, 'next cursor', parsed.cursor);
    }
  } catch (error) {
    await env.DB.prepare(`
      UPDATE news_directory_pages
      SET last_attempt_at = ?, failure_count = failure_count + 1
      WHERE page_key = ?
    `).bind(now, due.page_key).run();
    console.warn('OPML import failed', due.page_key, String(error));
  }
}

function discoverSafeInformedOpmlDownload(html, baseUrl) {
  const tags = String(html || '').match(/<a\b[^>]*>/gi) || [];
  for (const tag of tags) {
    const attrs = xmlAttributes(tag);
    if (!attrs.href) continue;
    try {
      const candidate = new URL(decodeXml(attrs.href), baseUrl);
      if (candidate.hostname !== 'directory.safeandinformed.com' || candidate.pathname !== '/api/download') continue;
      if (candidate.searchParams.get('format') !== 'opml' || !candidate.searchParams.get('key')) continue;
      if (!isPublicHttpUrl(candidate.toString())) continue;
      return candidate.toString();
    } catch (_) {}
  }
  return null;
}

function parseOpmlChunk(xml, page, cursor, limit) {
  const output = [];
  const seen = new Set();
  const pattern = /<outline\b[^>]*>/gi;
  pattern.lastIndex = Math.max(0, Number(cursor) || 0);
  let match;
  let scanned = 0;
  let nextCursor = pattern.lastIndex;
  while (scanned < limit && (match = pattern.exec(xml)) !== null) {
    scanned += 1;
    nextCursor = pattern.lastIndex;
    const attrs = xmlAttributes(match[0]);
    const feedUrl = attrs.xmlurl || attrs.url;
    if (!feedUrl || !isPublicHttpUrl(feedUrl)) continue;
    const canonicalFeedUrl = new URL(feedUrl).toString();
    if (seen.has(canonicalFeedUrl)) continue;
    seen.add(canonicalFeedUrl);
    output.push({
      title: attrs.title || attrs.text || titleFromHost(new URL(canonicalFeedUrl).hostname),
      feedUrl: canonicalFeedUrl,
      websiteUrl: attrs.htmlurl || null,
      language: attrs.language || attrs.lang || null,
      category: normalizeCategory(attrs.category || page.category || ''),
      country: page.country || null,
    });
  }
  const hasMore = scanned >= limit && /<outline\b/i.test(xml.slice(nextCursor));
  const complete = !hasMore;
  return {
    sources: output,
    cursor: complete ? 0 : nextCursor,
    complete,
    totalSources: output.length,
  };
}


async function upsertNewsSources(db, sources, catalogSource, now) {
  const statements = [];
  for (const source of sources) {
    const feedUrl = canonicalizeNewsUrl(source.feedUrl);
    if (!feedUrl || !isPublicHttpUrl(feedUrl)) continue;
    const id = `src-${hashText(feedUrl)}`;
    statements.push(db.prepare(`
      INSERT INTO news_sources
        (source_id, title, feed_url, website_url, category, country, language,
         catalog_source, active, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1, ?)
      ON CONFLICT(feed_url) DO UPDATE SET
        title = CASE WHEN excluded.title <> '' THEN excluded.title ELSE news_sources.title END,
        website_url = COALESCE(excluded.website_url, news_sources.website_url),
        category = COALESCE(excluded.category, news_sources.category),
        country = COALESCE(excluded.country, news_sources.country),
        language = COALESCE(excluded.language, news_sources.language),
        active = CASE WHEN news_sources.failure_count >= 10 THEN 1 ELSE news_sources.active END
    `).bind(
      id,
      cleanFeedText(source.title || '').slice(0, 120) || titleFromHost(new URL(feedUrl).hostname),
      feedUrl,
      safePublicUrlOrNull(source.websiteUrl),
      source.category || null,
      source.country || null,
      source.language || null,
      catalogSource,
      now,
    ));
  }
  await runD1Batches(db, statements);
}

async function ingestGdeltIfDue(env, now) {
  const previous = await stateNumber(env.DB, 'gdelt_last_run_at');
  if (previous > now - 1800) return;
  const cursor = await stateNumber(env.DB, 'gdelt_query_cursor');
  const query = NEWS_GDELT_QUERIES[cursor % NEWS_GDELT_QUERIES.length];
  const uri = new URL(GDELT_DOC_API);
  uri.search = new URLSearchParams({
    query,
    mode: 'ArtList',
    format: 'json',
    maxrecords: '75',
    timespan: '24h',
    sort: 'DateDesc',
  }).toString();
  try {
    const { response, text } = await fetchPublicText(uri.toString(), {
      headers: { 'User-Agent': NEWS_USER_AGENT, 'Accept': 'application/json' },
      maxBytes: 1024 * 1024,
      timeoutMs: 12000,
    });
    if (!response.ok) throw new Error(`GDELT HTTP ${response.status}`);
    const body = JSON.parse(text);
    const articles = Array.isArray(body.articles) ? body.articles : [];
    const nowIso = new Date(now * 1000).toISOString();
    const items = [];
    const hosts = [];
    for (const article of articles) {
      const item = normalizeGdeltItem(article, now, nowIso);
      if (!item) continue;
      items.push(item);
      const host = new URL(item.url).hostname.toLowerCase().replace(/^www\./, '');
      if (!NEWS_SOCIAL_HOSTS.has(host) && !isSocialHost(host)) {
        hosts.push({ host, country: item.country, language: item.language });
      }
    }
    if (items.length) await upsertNewsItems(env.DB, items);
    if (hosts.length) await upsertDiscoveredHosts(env.DB, hosts, now);
    await setNewsState(env.DB, 'gdelt_last_run_at', String(now));
    await setNewsState(env.DB, 'gdelt_query_cursor', String((cursor + 1) % NEWS_GDELT_QUERIES.length));
    console.log('GDELT articles ingested', items.length, 'domains discovered', hosts.length, 'query', cursor);
  } catch (error) {
    console.warn('GDELT ingest failed', String(error));
    // A failed GDELT request is retried after a short cool-down.
    await setNewsState(env.DB, 'gdelt_last_run_at', String(now - 20 * 60));
  }
}

function normalizeGdeltItem(article, now, fetchedIso) {
  const title = cleanFeedText(article.title || '').slice(0, 300);
  const url = canonicalizeNewsUrl(article.url || '');
  if (title.length < 12 || !url || !isPublicHttpsUrl(url)) return null;
  const host = new URL(url).hostname.replace(/^www\./, '').toLowerCase();
  if (isSocialHost(host)) return null;
  const publishedAt = parseGdeltDate(article.seendate);
  return {
    id: `news-${hashText(url)}`,
    sourceId: 'gdelt',
    title,
    publisher: cleanFeedText(article.domain || titleFromHost(host)).slice(0, 100),
    summary: '',
    url,
    imageUrl: safeImageUrl(article.socialimage),
    publishedAt,
    category: inferNewsCategory(title),
    language: cleanFeedText(article.language || '').slice(0, 20) || null,
    country: cleanFeedText(article.sourcecountry || '').slice(0, 60) || null,
    fetchedAt: now,
  };
}

async function upsertDiscoveredHosts(db, hosts, now) {
  const unique = new Map();
  for (const entry of hosts) {
    const host = String(entry.host || '').toLowerCase().replace(/^www\./, '');
    if (!host || !isPublicHost(host) || isSocialHost(host)) continue;
    unique.set(host, entry);
  }
  const statements = [...unique.entries()].map(([host, entry]) => db.prepare(`
    INSERT INTO news_discovered_hosts (host, country, language, first_seen_at, last_seen_at)
    VALUES (?, ?, ?, ?, ?)
    ON CONFLICT(host) DO UPDATE SET
      country = COALESCE(news_discovered_hosts.country, excluded.country),
      language = COALESCE(news_discovered_hosts.language, excluded.language),
      last_seen_at = excluded.last_seen_at
  `).bind(host, entry.country || null, entry.language || null, now, now));
  await runD1Batches(db, statements);
}

async function discoverRssForGdeltDomains(env, now) {
  const due = await env.DB.prepare(`
    SELECT host, country, language FROM news_discovered_hosts
    WHERE last_checked_at IS NULL OR last_checked_at < ?
    ORDER BY COALESCE(last_checked_at, 0), last_seen_at DESC
    LIMIT ?
  `).bind(now - 7 * 86400, NEWS_DOMAIN_DISCOVERY_LIMIT).all();
  for (const domain of due.results || []) {
    const homeUrl = `https://${domain.host}/`;
    try {
      const { response, text, finalUrl } = await fetchPublicText(homeUrl, {
        headers: { 'User-Agent': NEWS_USER_AGENT, 'Accept': 'text/html,application/xhtml+xml' },
        maxBytes: NEWS_MAX_FEED_BYTES,
        timeoutMs: 7000,
      });
      if (!response.ok) throw new Error(`Homepage HTTP ${response.status}`);
      const rssUrl = discoverAlternateFeed(text, finalUrl);
      if (rssUrl) {
        await upsertNewsSources(env.DB, [{
          title: titleFromHost(domain.host),
          feedUrl: rssUrl,
          websiteUrl: finalUrl,
          category: null,
          country: domain.country,
          language: domain.language,
        }], 'gdelt-discovered', now);
      }
      await env.DB.prepare('UPDATE news_discovered_hosts SET last_checked_at = ?, failure_count = 0 WHERE host = ?')
        .bind(now, domain.host).run();
    } catch (error) {
      await env.DB.prepare('UPDATE news_discovered_hosts SET last_checked_at = ?, failure_count = failure_count + 1 WHERE host = ?')
        .bind(now, domain.host).run();
      console.warn('GDELT RSS discovery failed', domain.host, String(error));
    }
  }
}

function discoverAlternateFeed(html, baseUrl) {
  const links = html.match(/<link\b[^>]*>/gi) || [];
  for (const tag of links) {
    const attrs = xmlAttributes(tag);
    const rel = String(attrs.rel || '').toLowerCase().split(/\s+/);
    const type = String(attrs.type || '').toLowerCase();
    if (!rel.includes('alternate')) continue;
    if (!type.includes('rss') && !type.includes('atom') && !type.includes('xml')) continue;
    const url = safePublicUrlOrNull(new URL(attrs.href || '', baseUrl).toString());
    if (url && isPublicHttpUrl(url)) return url;
  }
  return null;
}

async function pollRssFeeds(env, now) {
  const batchLimit = Math.max(1, Math.min(30, Number.parseInt(env.NEWS_RSS_BATCH_SIZE || String(NEWS_FEED_POLL_LIMIT), 10) || NEWS_FEED_POLL_LIMIT));
  const due = await env.DB.prepare(`
    SELECT source_id, title, feed_url, category, country, language, etag, last_modified
    FROM news_sources
    WHERE active = 1
      AND (last_checked_at IS NULL OR last_checked_at <= ?)
    ORDER BY COALESCE(last_checked_at, 0), source_id
    LIMIT ?
  `).bind(now - NEWS_SOURCE_RECHECK_SECONDS, batchLimit).all();
  const sources = due.results || [];
  for (let index = 0; index < sources.length; index += 4) {
    await Promise.all(sources.slice(index, index + 4).map(source => pollOneRssSource(env.DB, source, now)));
  }
  if (sources.length) console.log('RSS feeds checked', sources.length);
}

async function pollOneRssSource(db, source, now) {
  try {
    const headers = {
      'User-Agent': NEWS_USER_AGENT,
      'Accept': 'application/rss+xml, application/atom+xml, application/xml, text/xml;q=0.9, */*;q=0.5',
    };
    if (source.etag) headers['If-None-Match'] = source.etag;
    if (source.last_modified) headers['If-Modified-Since'] = source.last_modified;
    const { response, text, finalUrl } = await fetchPublicText(source.feed_url, {
      headers,
      maxBytes: NEWS_MAX_FEED_BYTES,
      timeoutMs: 8000,
      acceptNotModified: true,
      maxRedirects: 2,
    });
    if (response.status === 304) {
      await db.prepare(`
        UPDATE news_sources SET last_checked_at = ?, last_success_at = ?, failure_count = 0
        WHERE source_id = ?
      `).bind(now, now, source.source_id).run();
      return;
    }
    if (!response.ok) throw new Error(`RSS HTTP ${response.status}`);
    const entries = parseRssXml(text, finalUrl, source, now);
    if (entries.length) await upsertNewsItems(db, entries);
    await db.prepare(`
      UPDATE news_sources SET
        feed_url = ?,
        etag = COALESCE(?, etag),
        last_modified = COALESCE(?, last_modified),
        last_checked_at = ?, last_success_at = ?, failure_count = 0
      WHERE source_id = ?
    `).bind(
      finalUrl,
      response.headers.get('ETag'),
      response.headers.get('Last-Modified'),
      now,
      now,
      source.source_id,
    ).run();
  } catch (error) {
    await db.prepare(`
      UPDATE news_sources SET last_checked_at = ?, failure_count = failure_count + 1,
        active = CASE WHEN failure_count >= 9 THEN 0 ELSE active END
      WHERE source_id = ?
    `).bind(now, source.source_id).run();
    console.warn('RSS polling failed', source.feed_url, String(error));
  }
}

function parseRssXml(xml, feedUrl, source, now) {
  const blocks = [];
  const itemPattern = /<item\b[^>]*>([\s\S]*?)<\/item>/gi;
  const entryPattern = /<entry\b[^>]*>([\s\S]*?)<\/entry>/gi;
  let match;
  while ((match = itemPattern.exec(xml)) !== null && blocks.length < NEWS_MAX_ITEMS_PER_SOURCE) blocks.push(match[1]);
  if (!blocks.length) {
    while ((match = entryPattern.exec(xml)) !== null && blocks.length < NEWS_MAX_ITEMS_PER_SOURCE) blocks.push(match[1]);
  }
  const items = [];
  const seen = new Set();
  for (const block of blocks) {
    const title = cleanFeedText(xmlTagValue(block, ['title'])).slice(0, 300);
    const rawLink = xmlLinkValue(block);
    const link = resolvePublicHttps(rawLink, feedUrl);
    if (title.length < 8 || !link || seen.has(link)) continue;
    seen.add(link);
    const rawSummary = xmlTagValue(block, ['content:encoded', 'description', 'summary', 'content', 'subtitle']);
    const summary = cleanFeedText(rawSummary).slice(0, 520);
    const imageUrl = extractFeedImage(block, feedUrl);
    const published = xmlTagValue(block, ['pubDate', 'published', 'updated', 'date', 'dc:date']);
    const publishedAt = parseAnyDate(published);
    if (publishedAt && Date.parse(publishedAt) < (now - NEWS_RETENTION_SECONDS) * 1000) continue;
    const categoryValue = xmlTagValue(block, ['category']);
    const category = normalizeCategory(categoryValue || source.category || '') || inferNewsCategory(`${title} ${summary}`);
    items.push({
      id: `news-${hashText(link)}`,
      sourceId: source.source_id,
      title,
      publisher: cleanFeedText(source.title || titleFromHost(new URL(feedUrl).hostname)).slice(0, 100),
      summary,
      url: link,
      imageUrl,
      publishedAt,
      category,
      language: source.language || null,
      country: source.country || null,
      fetchedAt: now,
    });
  }
  return items;
}

function xmlLinkValue(block) {
  const tags = block.match(/<link\b[^>]*>/gi) || [];
  for (const tag of tags) {
    const attrs = xmlAttributes(tag);
    const rel = String(attrs.rel || '').toLowerCase();
    if (attrs.href && (!rel || rel === 'alternate')) return attrs.href;
  }
  const text = /<link\b[^>]*>([\s\S]*?)<\/link\s*>/i.exec(block)?.[1];
  return text ? decodeXml(text.replace(/<!\[CDATA\[|\]\]>/g, '').trim()) : '';
}

function xmlTagValue(block, names) {
  for (const name of names) {
    const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const pattern = new RegExp(`<${escaped}\\b[^>]*>([\\s\\S]*?)<\\/${escaped}\\s*>`, 'i');
    const value = pattern.exec(block)?.[1];
    if (value) return decodeXml(value.replace(/<!\[CDATA\[|\]\]>/g, ' ').trim());
    const emptyTag = new RegExp(`<${escaped}\\b([^>]*)\\/?\\s*>`, 'i').exec(block)?.[0];
    if (emptyTag && name.toLowerCase() === 'title') return decodeXml(xmlAttributes(emptyTag).value || '');
  }
  return '';
}

function extractFeedImage(block, baseUrl) {
  const candidates = [];
  const thumbnailTags = block.match(/<(?:media:thumbnail|itunes:image)\b[^>]*>/gi) || [];
  for (const tag of thumbnailTags) {
    const attrs = xmlAttributes(tag);
    candidates.push(attrs.url || attrs.href);
  }
  const contentTags = block.match(/<(?:media:content|enclosure)\b[^>]*>/gi) || [];
  for (const tag of contentTags) {
    const attrs = xmlAttributes(tag);
    const type = String(attrs.type || '').toLowerCase();
    const url = attrs.url || attrs.href;
    if (url && (!type || type.startsWith('image/'))) candidates.push(url);
  }
  const imageInSummary = /<img\b[^>]*\bsrc\s*=\s*(["'])(.*?)\1/i.exec(block)?.[2];
  if (imageInSummary) candidates.push(imageInSummary);
  for (const candidate of candidates) {
    const resolved = resolvePublicHttps(candidate, baseUrl);
    if (resolved) return resolved;
  }
  return null;
}

async function upsertNewsItems(db, items) {
  const statements = [];
  for (const item of items) {
    if (!item.url || !isPublicHttpsUrl(item.url) || !item.title) continue;
    statements.push(db.prepare(`
      INSERT INTO news_feed_items
        (item_id, source_id, canonical_url, title, publisher, summary, image_url,
         published_at, category, language, country, fetched_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(canonical_url) DO UPDATE SET
        item_id = excluded.item_id,
        source_id = CASE WHEN excluded.source_id <> 'gdelt' THEN excluded.source_id ELSE news_feed_items.source_id END,
        title = excluded.title,
        publisher = excluded.publisher,
        summary = CASE WHEN excluded.summary <> '' THEN excluded.summary ELSE news_feed_items.summary END,
        image_url = COALESCE(excluded.image_url, news_feed_items.image_url),
        published_at = COALESCE(excluded.published_at, news_feed_items.published_at),
        category = COALESCE(excluded.category, news_feed_items.category),
        language = COALESCE(excluded.language, news_feed_items.language),
        country = COALESCE(excluded.country, news_feed_items.country),
        fetched_at = excluded.fetched_at
    `).bind(
      item.id,
      item.sourceId,
      item.url,
      item.title,
      item.publisher,
      item.summary || '',
      item.imageUrl || null,
      item.publishedAt || null,
      item.category || null,
      item.language || null,
      item.country || null,
      item.fetchedAt,
    ));
  }
  await runD1Batches(db, statements);
}

async function pruneNewsItems(env, now) {
  if (await stateNumber(env.DB, 'news_prune_at') > now - 86400) return;
  await env.DB.prepare(`
    DELETE FROM news_feed_items
    WHERE COALESCE(CAST(strftime('%s', published_at) AS INTEGER), fetched_at) < ?
  `).bind(now - NEWS_RETENTION_SECONDS).run();
  await env.DB.prepare('DELETE FROM news_discovered_hosts WHERE last_seen_at < ? AND last_checked_at IS NOT NULL').bind(now - 60 * 86400).run();
  await setNewsState(env.DB, 'news_prune_at', String(now));
}

async function runD1Batches(db, statements, batchSize = 90) {
  for (let index = 0; index < statements.length; index += batchSize) {
    await db.batch(statements.slice(index, index + batchSize));
  }
}

async function stateNumber(db, key) {
  const row = await db.prepare('SELECT value FROM news_job_state WHERE job_key = ?').bind(key).first();
  return Number(row?.value || 0) || 0;
}

async function setNewsState(db, key, value) {
  const now = Math.floor(Date.now() / 1000);
  await db.prepare(`
    INSERT INTO news_job_state (job_key, value, updated_at) VALUES (?, ?, ?)
    ON CONFLICT(job_key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at
  `).bind(key, String(value), now).run();
}

async function fetchPublicText(inputUrl, options = {}) {
  let url = new URL(inputUrl);
  if (!isPublicHttpUrl(url.toString())) throw new Error('URL externa inválida ou não pública.');
  const timeoutMs = options.timeoutMs || 8000;
  const maxBytes = options.maxBytes || NEWS_MAX_FEED_BYTES;
  const maxRedirects = Math.max(0, Math.min(2, options.maxRedirects ?? 1));
  let response;
  for (let redirects = 0; redirects <= maxRedirects; redirects++) {
    response = await fetch(url.toString(), {
      method: 'GET',
      headers: options.headers || { 'User-Agent': NEWS_USER_AGENT },
      redirect: 'manual',
      signal: AbortSignal.timeout(timeoutMs),
    });
    if (response.status >= 300 && response.status < 400 && response.headers.get('Location')) {
      if (redirects === maxRedirects) throw new Error('Limite de redirecionamentos excedido.');
      url = new URL(response.headers.get('Location'), url);
      if (!isPublicHttpUrl(url.toString())) throw new Error('Redirecionamento para destino não público recusado.');
      continue;
    }
    break;
  }
  if (response.status === 304 && options.acceptNotModified) {
    return { response, text: '', finalUrl: url.toString() };
  }
  const length = Number(response.headers.get('Content-Length') || 0);
  if (length > maxBytes) throw new Error(`Resposta externa excede ${maxBytes} bytes.`);
  const text = await readResponseTextLimited(response, maxBytes);
  return { response, text, finalUrl: url.toString() };
}

// Read upstream RSS/OPML responses incrementally. Checking the final string
// size after response.text() would still allow an oversized body to occupy
// Worker memory before it is rejected.
async function readResponseTextLimited(response, maxBytes) {
  if (!response.body) return '';
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let received = 0;
  let text = '';
  try {
    while (true) {
      const chunk = await reader.read();
      if (chunk.done) break;
      received += chunk.value.byteLength;
      if (received > maxBytes) {
        try { await reader.cancel('Response exceeded configured size limit'); } catch (_) {}
        throw new Error(`Resposta externa excede ${maxBytes} bytes.`);
      }
      text += decoder.decode(chunk.value, { stream: true });
    }
    text += decoder.decode();
    return text;
  } finally {
    try { reader.releaseLock(); } catch (_) {}
  }
}

function isPublicHttpUrl(value) {
  try {
    const url = new URL(value);
    if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password) return false;
    return isPublicHost(url.hostname);
  } catch {
    return false;
  }
}

function isPublicHttpsUrl(value) {
  try { return new URL(value).protocol === 'https:' && isPublicHttpUrl(value); } catch { return false; }
}

function isPublicHost(hostname) {
  const host = String(hostname || '').toLowerCase().replace(/^\[|\]$/g, '').replace(/\.$/, '');
  if (!host || host === 'localhost' || host.endsWith('.localhost') || host.endsWith('.local') || host.endsWith('.internal')) return false;
  if (host.includes(':')) return false; // Reject IPv6 literals, including link-local/private ranges.
  if (/^\d{1,3}(?:\.\d{1,3}){3}$/.test(host)) {
    const octets = host.split('.').map(Number);
    if (octets.some(value => value < 0 || value > 255)) return false;
    const [a, b] = octets;
    if (a === 0 || a === 10 || a === 127 || a >= 224) return false;
    if (a === 169 && b === 254) return false;
    if (a === 172 && b >= 16 && b <= 31) return false;
    if (a === 192 && b === 168) return false;
    if (a === 100 && b >= 64 && b <= 127) return false;
    return true;
  }
  return /^[a-z0-9.-]+$/.test(host) && host.includes('.') && !host.startsWith('.') && !host.includes('..');
}

function safePublicUrlOrNull(value) {
  if (!value) return null;
  try {
    const url = new URL(value);
    return isPublicHttpUrl(url.toString()) ? url.toString() : null;
  } catch { return null; }
}

function resolvePublicHttps(value, baseUrl) {
  if (!value) return null;
  try {
    const url = new URL(decodeXml(String(value).trim()), baseUrl);
    if (url.protocol !== 'https:' || !isPublicHost(url.hostname)) return null;
    url.hash = '';
    return canonicalizeNewsUrl(url.toString());
  } catch { return null; }
}

function safeImageUrl(value) {
  return resolvePublicHttps(value, 'https://invalid.example/');
}

function canonicalizeNewsUrl(value) {
  try {
    const url = new URL(String(value).trim());
    if (!['http:', 'https:'].includes(url.protocol) || !isPublicHost(url.hostname)) return null;
    url.hash = '';
    for (const key of [...url.searchParams.keys()]) {
      const lower = key.toLowerCase();
      if (lower.startsWith('utm_') || ['fbclid', 'gclid', 'dclid', 'mc_cid', 'mc_eid', 'ocid', 'ref_src'].includes(lower)) {
        url.searchParams.delete(key);
      }
    }
    url.hostname = url.hostname.toLowerCase().replace(/^www\./, '');
    return url.toString();
  } catch { return null; }
}

function xmlAttributes(tag) {
  const attrs = {};
  const pattern = /([\w:.-]+)\s*=\s*(["'])([\s\S]*?)\2/g;
  let match;
  while ((match = pattern.exec(tag)) !== null) attrs[match[1].toLowerCase()] = decodeXml(match[3]);
  return attrs;
}

function decodeXml(value) {
  return String(value || '')
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1')
    .replace(/&#x([0-9a-f]+);/gi, (_, hex) => String.fromCodePoint(Number.parseInt(hex, 16)))
    .replace(/&#(\d+);/g, (_, dec) => String.fromCodePoint(Number.parseInt(dec, 10)))
    .replace(/&nbsp;/gi, ' ')
    .replace(/&amp;/gi, '&')
    .replace(/&lt;/gi, '<')
    .replace(/&gt;/gi, '>')
    .replace(/&quot;/gi, '"')
    .replace(/&apos;|&#39;/gi, "'");
}

function cleanFeedText(value) {
  return decodeXml(String(value || '')
    .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, ' ')
    .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, ' ')
    .replace(/<[^>]+>/g, ' '))
    .replace(/[\u0000-\u001f\u007f]/g, ' ')
    .replace(/\s+/g, ' ').trim();
}

function parseAnyDate(value) {
  if (!value) return null;
  const parsed = new Date(value);
  return Number.isNaN(parsed.getTime()) ? null : parsed.toISOString();
}

function parseGdeltDate(value) {
  if (!value) return null;
  const match = String(value).match(/^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})Z$/);
  if (!match) return parseAnyDate(value);
  return new Date(Date.UTC(...match.slice(1).map(Number))).toISOString();
}

function normalizeCategory(value) {
  const category = cleanFeedText(value).toLowerCase().replace(/&/g, ' and ').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
  if (!category) return null;
  const map = {
    'tech': 'technology', 'android': 'technology', 'android-development': 'technology',
    'programming': 'technology', 'web-development': 'technology', 'startups': 'technology',
    'football': 'sports', 'cricket': 'sports', 'tennis': 'sports',
    'business-and-economy': 'business', 'finance-and-economy': 'business',
    'world-news': 'world', 'local-news': 'local', 'politics': 'politics',
    'science': 'science', 'health': 'health', 'gaming': 'gaming',
  };
  return map[category] || category.slice(0, 48);
}

function inferNewsCategory(text) {
  const value = String(text || '').toLowerCase();
  if (/\b(football|soccer|fifa|uefa|premier league|champions league|afcon|basketball|tennis)\b/.test(value)) return 'sports';
  if (/\b(technology|artificial intelligence|software|smartphone|cybersecurity|startup|chip)\b/.test(value)) return 'technology';
  if (/\b(election|parliament|president|government|minister|politics|policy|diplomacy)\b/.test(value)) return 'politics';
  if (/\b(economy|markets|business|trade|inflation|finance|company|shares)\b/.test(value)) return 'business';
  if (/\b(science|research|climate|health|space|environment|energy)\b/.test(value)) return 'science';
  return 'world';
}

function isSocialHost(host) {
  const value = String(host || '').toLowerCase();
  for (const domain of NEWS_SOCIAL_HOSTS) if (value === domain || value.endsWith(`.${domain}`)) return true;
  return false;
}

function titleFromHost(host) {
  const first = String(host || '').replace(/^www\./, '').split('.')[0].replace(/[-_]+/g, ' ');
  return first.replace(/\b\w/g, char => char.toUpperCase()) || 'News source';
}

function titleFromSlug(slug) {
  return String(slug || '').replace(/[-_]+/g, ' ').replace(/\b\w/g, char => char.toUpperCase());
}

function hashText(value) {
  let hash = 0x811c9dc5;
  for (const char of String(value)) {
    hash ^= char.codePointAt(0);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash.toString(16).padStart(8, '0');
}

