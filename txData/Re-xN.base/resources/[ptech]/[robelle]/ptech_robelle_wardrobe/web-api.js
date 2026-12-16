'use strict';

const http = require('node:http');
const { createHash, randomBytes, scrypt, timingSafeEqual } = require('node:crypto');
const { promisify } = require('node:util');

const derive = promisify(scrypt);
const models = new Set(['mp_m_freemode_01', 'mp_f_freemode_01']);
const slots = new Set(['head', 'torso', 'legs', 'feet']);
const sessionLifetime = 8 * 60 * 60 * 1000;
const fakeHash = '00000000000000000000000000000000:' + '0'.repeat(128);

class RequestError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function hash(value) {
  return createHash('sha256').update(value).digest('hex');
}

function query(sql, parameters = []) {
  return new Promise((resolve, reject) => {
    // Node HTTP callbacks can run off the FXServer tick thread.
    setImmediate(() => {
      try {
        global.exports.oxmysql.query(sql, parameters, (result, error) => {
          if (result == null) reject(new Error(error || 'Database query failed'));
          else resolve(result);
        });
      } catch (error) {
        reject(error);
      }
    });
  });
}

function asInteger(value, min, max) {
  return Number.isInteger(value) && value >= min && value <= max;
}

function accountFields(body) {
  const name = typeof body.account === 'string' ? body.account.trim().toLowerCase() : '';
  const password = body.password;
  if (!/^[a-z0-9_.-]{3,32}$/.test(name) || typeof password !== 'string'
    || [...password].length < 12 || Buffer.byteLength(password) > 256) {
    throw new RequestError(400, 'アカウントIDは半角3〜32文字、パスワードは12文字以上で入力してください。');
  }
  return { name, password };
}

async function passwordKey(password, salt) {
  return derive(password, salt, 64, { N: 131072, r: 8, p: 1, maxmem: 192 * 1024 * 1024 });
}

function parseLabel(value) {
  const label = typeof value === 'string' ? value.trim() : '';
  if (!label || [...label].length > 80 || /[\u0000-\u001f\u007f]/.test(label)) {
    throw new RequestError(400, 'コーデ名は1〜80文字で入力してください。');
  }
  return label;
}

function catalogLabel(entry) {
  const fallback = (entry.collection || 'GTA標準') + ' #' + entry.drawable;
  let label = '';
  for (const character of (entry.label || fallback)) {
    if (Buffer.byteLength(label + character) > 80) break;
    label += character;
  }
  return label;
}

async function readBody(req) {
  if (!(req.headers['content-type'] || '').startsWith('application/json')) {
    throw new RequestError(415, 'JSONを送信してください。');
  }
  if (Number(req.headers['content-length']) > 8192) {
    throw new RequestError(413, '送信内容が大きすぎます。');
  }
  const chunks = [];
  let length = 0;
  for await (const chunk of req) {
    length += chunk.length;
    if (length > 8192) throw new RequestError(413, '送信内容が大きすぎます。');
    chunks.push(chunk);
  }
  try {
    const result = JSON.parse(Buffer.concat(chunks).toString('utf8'));
    if (result && typeof result === 'object' && !Array.isArray(result)) return result;
  } catch {}
  throw new RequestError(400, '送信内容の形式が無効です。');
}

async function resolvePieces(db, model, picks) {
  if (!models.has(model) || !Array.isArray(picks) || picks.length < 1 || picks.length > 4
    || picks.some(pick => !pick || !asInteger(pick.id, 1, 4294967295)
      || !asInteger(pick.texture, 0, 10000))) {
    throw new RequestError(400, '対応モデルの衣装を1〜4点選択してください。');
  }
  const placeholders = picks.map(() => '?').join(', ');
  const entries = await db(
    'SELECT * FROM pokit_clothing_catalog WHERE active = 1 AND model = ? AND id IN (' + placeholders + ')',
    [model, ...picks.map(pick => pick.id)],
  );
  const byId = new Map(entries.map(entry => [Number(entry.id), entry]));
  const taken = new Set();
  return picks.map(pick => {
    const entry = byId.get(pick.id);
    if (!entry || taken.has(entry.slot) || pick.texture >= Number(entry.textures)) {
      throw new RequestError(400, '同じ部位の重複や、利用できない衣装・色があります。');
    }
    taken.add(entry.slot);
    return {
      catalogId: pick.id, model, slot: entry.slot, label: catalogLabel(entry), weight: 0,
      variations: [{ kind: entry.kind, id: Number(entry.component), collection: entry.collection,
        drawable: Number(entry.drawable), texture: pick.texture }],
    };
  });
}

function createWardrobeApi({ origin, db = query, passwordDerivation = passwordKey }) {
  const sessions = new Map();
  const attempts = new Map();
  let activePasswordChecks = 0;

  function pruneSessions(now) {
    for (const [key, session] of sessions) if (session.expires <= now) sessions.delete(key);
  }

  function rateLimit(key, max, interval) {
    const now = Date.now();
    if (attempts.size >= 4096) {
      for (const [old, entry] of attempts) if (entry.expires <= now) attempts.delete(old);
    }
    let entry = attempts.get(key);
    if (!entry || entry.expires <= now) {
      if (!entry && attempts.size >= 4096) throw new RequestError(429, '時間を置いて再試行してください。');
      entry = { count: 0, expires: now + interval };
      attempts.set(key, entry);
    }
    if (++entry.count > max) throw new RequestError(429, '時間を置いて再試行してください。');
  }

  async function authenticate(route, body) {
    const { name, password } = accountFields(body);
    rateLimit('auth-all', 120, 60000);
    rateLimit('auth:' + name, 8, 60000);
    if (activePasswordChecks >= 2) throw new RequestError(429, '混雑しています。少し待って再試行してください。');
    activePasswordChecks++;
    try {
      const [account] = await db('SELECT id, password_hash FROM pokit_wardrobe_accounts WHERE account_name = ?', [name]);
      if (route === '/register') {
        const salt = randomBytes(16);
        const key = await passwordDerivation(password, salt);
        const result = await db(
          'INSERT IGNORE INTO pokit_wardrobe_accounts (account_name, password_hash) VALUES (?, ?)',
          [name, salt.toString('hex') + ':' + key.toString('hex')],
        );
        if (result.affectedRows !== 1) throw new RequestError(409, 'このアカウントIDは登録済みです。');
        return { registered: true };
      }

      const [salt, expected] = (account ? account.password_hash : fakeHash).split(':');
      const key = await passwordDerivation(password, Buffer.from(salt, 'hex'));
      const stored = Buffer.from(expected, 'hex');
      if (!account || stored.length !== key.length || !timingSafeEqual(key, stored)) {
        throw new RequestError(401, 'アカウントIDかパスワードを確認してください。');
      }
      const now = Date.now();
      pruneSessions(now);
      if (sessions.size >= 5000) throw new RequestError(503, '混雑しています。少し待って再試行してください。');
      const token = randomBytes(32).toString('hex');
      sessions.set(hash(token), { id: account.id, expires: now + sessionLifetime });
      return { token };
    } finally {
      activePasswordChecks--;
    }
  }

  function requireSession(req) {
    const match = /^Bearer ([0-9a-f]{64})$/.exec(req.headers.authorization || '');
    const key = match && hash(match[1]);
    const session = key && sessions.get(key);
    if (!session || session.expires <= Date.now()) {
      if (key) sessions.delete(key);
      throw new RequestError(401, 'ログインしてください。');
    }
    return { key, id: session.id };
  }

  async function route(req, url) {
    const path = url.pathname.replace(/^\/wardrobe(?=\/)/, '');
    const method = req.method;
    if (method === 'POST' && (path === '/register' || path === '/login')) {
      rateLimit('auth-requests', 180, 60000);
      return authenticate(path, await readBody(req));
    }

    const session = requireSession(req);
    rateLimit('session:' + session.key, 150, 60000);
    if (path === '/logout' && method === 'POST') {
      sessions.delete(session.key);
      return { ok: true };
    }
    if (path === '/link' && method === 'POST') {
      const code = randomBytes(12).toString('hex');
      const result = await db(
        'UPDATE pokit_wardrobe_accounts SET link_hash = ?, link_expires_at = DATE_ADD(CURRENT_TIMESTAMP, INTERVAL 10 MINUTE)'
        + ' WHERE id = ? AND game_hash IS NULL',
        [hash(code), session.id],
      );
      if (result.affectedRows !== 1) throw new RequestError(409, 'ゲームアカウントと連携済みです。');
      return { code, expiresIn: 600 };
    }
    if (path === '/catalog' && method === 'GET') {
      const model = url.searchParams.get('model');
      const slot = url.searchParams.get('slot');
      const after = Number(url.searchParams.get('after') || 0);
      const word = (url.searchParams.get('q') || '').trim().slice(0, 80);
      if (!models.has(model) || !slots.has(slot) || !asInteger(after, 0, 4294967295)) {
        throw new RequestError(400, 'カタログの絞り込み条件が無効です。');
      }
      const items = await db(
        'SELECT id, model, slot, collection, drawable, textures, label, category, image_url'
        + ' FROM pokit_clothing_catalog WHERE active = 1 AND model = ? AND slot = ? AND id > ?'
        + ' AND (? = \'\' OR LOCATE(?, CONCAT_WS(\' \', label, category, collection, drawable)) > 0)'
        + ' ORDER BY id LIMIT 51',
        [model, slot, after, word, word],
      );
      return {
        items: items.slice(0, 50).map(entry => ({ ...entry, label: catalogLabel(entry) })),
        next: items.length > 50 ? items[49].id : null,
      };
    }
    if (path === '/outfits' && method === 'GET') {
      const outfits = await db(
        'SELECT id, label, model, pieces_json FROM pokit_wardrobe_outfits WHERE account_id = ? ORDER BY id DESC LIMIT 200',
        [session.id],
      );
      return { outfits: outfits.map(({ pieces_json, ...outfit }) => ({ ...outfit, pieces: JSON.parse(pieces_json) })) };
    }
    if (path === '/outfits' && method === 'POST') {
      const body = await readBody(req);
      const label = parseLabel(body.label);
      const pieces = await resolvePieces(db, body.model, body.picks);
      const result = await db(
        'INSERT IGNORE INTO pokit_wardrobe_outfits (account_id, label, model, pieces_json)'
        + ' SELECT a.id, ?, ?, ? FROM pokit_wardrobe_accounts a'
        + ' LEFT JOIN pokit_wardrobe_outfits o ON o.account_id = a.id WHERE a.id = ? GROUP BY a.id HAVING COUNT(o.id) < 200',
        [label, body.model, JSON.stringify(pieces), session.id],
      );
      if (result.affectedRows !== 1) throw new RequestError(409, 'コーデ名が重複しているか、200件に達しています。');
      return { id: result.insertId };
    }
    const match = /^\/outfits\/([1-9][0-9]{0,9})$/.exec(path);
    if (match && method === 'DELETE') {
      const result = await db('DELETE FROM pokit_wardrobe_outfits WHERE id = ? AND account_id = ?', [Number(match[1]), session.id]);
      if (result.affectedRows !== 1) throw new RequestError(404, 'コーデが見つかりません。');
      return { ok: true };
    }
    throw new RequestError(404, 'この操作は利用できません。');
  }

  return http.createServer({ requestTimeout: 15000, headersTimeout: 10000 }, async (req, res) => {
    const headers = {
      'Cache-Control': 'no-store', 'Content-Type': 'application/json; charset=utf-8',
      Vary: 'Origin', 'X-Content-Type-Options': 'nosniff',
    };
    if (req.headers.origin !== origin) {
      res.writeHead(403, headers).end(JSON.stringify({ error: 'このページからは利用できません。' }));
      return;
    }
    headers['Access-Control-Allow-Origin'] = origin;
    if (req.method === 'OPTIONS') {
      headers['Access-Control-Allow-Methods'] = 'GET, POST, DELETE, OPTIONS';
      headers['Access-Control-Allow-Headers'] = 'Authorization, Content-Type';
      res.writeHead(204, headers).end();
      return;
    }
    try {
      const data = await route(req, new URL(req.url, 'http://localhost'));
      res.writeHead(200, headers).end(JSON.stringify(data));
    } catch (error) {
      const known = error instanceof RequestError;
      if (!known) console.error('[Robelle Wardrobe] Web API request failed');
      res.writeHead(known ? error.status : 500, headers).end(JSON.stringify({
        error: known ? error.message : '処理できませんでした。',
      }));
    }
  });
}

if (typeof GetCurrentResourceName === 'function') {
  const port = Number(GetConvar('pokit_wardrobe_port', '0'));
  const origin = GetConvar('pokit_wardrobe_origin', '');
  let originUrl;
  try { originUrl = new URL(origin); } catch {}
  if (asInteger(port, 1024, 65535) && originUrl?.protocol === 'https:' && originUrl.origin === origin) {
    const server = createWardrobeApi({ origin });
    server.on('error', error => console.error('[Robelle Wardrobe] Web listener error:', error.code));
    server.listen(port, '127.0.0.1', () => console.log('[Robelle Wardrobe] Web API listening on loopback port', port));
    on('onResourceStop', resource => {
      if (resource === GetCurrentResourceName()) {
        server.close();
        server.closeAllConnections();
      }
    });
  } else {
    console.log('[Robelle Wardrobe] Web API disabled. Set HTTPS origin and loopback port to enable.');
  }
} else {
  module.exports = { createWardrobeApi };
}
