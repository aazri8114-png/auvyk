// AUVYK server - created by azriinotdev | tiktok: realajriinii | telegram: nobledevelopment
const express = require('express');
const http = require('http');
const { WebSocketServer } = require('ws');
const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
// SQLite bawaan Node (>=22.5): tanpa kompilasi, jalan di Termux
const { DatabaseSync } = require('node:sqlite');
class Database {
  constructor(file) { this.d = new DatabaseSync(file); }
  exec(sql) { return this.d.exec(sql); }
  pragma(p) { try { this.d.exec('pragma ' + p); } catch {} }
  prepare(sql) {
    const st = this.d.prepare(sql);
    return {
      run: (...a) => { const r = st.run(...a); return { changes: r.changes, lastInsertRowid: Number(r.lastInsertRowid) }; },
      get: (...a) => st.get(...a),
      all: (...a) => st.all(...a),
    };
  }
  transaction(fn) {
    return (...a) => {
      this.d.exec('begin');
      try { const r = fn(...a); this.d.exec('commit'); return r; } catch (e) { this.d.exec('rollback'); throw e; }
    };
  }
}

const PORT = process.env.PORT || 3000;
const SECRET = process.env.JWT_SECRET || require('crypto').randomBytes(32).toString('hex');
if (!process.env.JWT_SECRET) console.warn('JWT_SECRET belum diisi: memakai kunci acak sementara (login akan keluar saat server restart).');

const db = new Database(process.env.DB_PATH || 'auvyk.db');
db.pragma('journal_mode = WAL');
{
  const cols = db.prepare('pragma table_info(users)').all();
  if (cols.length && !cols.some((c) => c.name === 'email')) {
    console.warn('Skema lama (nomor HP) terdeteksi: database direset ke skema email.');
    db.exec('drop table if exists users; drop table if exists chats; drop table if exists members; drop table if exists messages; drop table if exists reactions; drop table if exists blocks;');
  }
}
db.exec(`
create table if not exists users(id integer primary key autoincrement, email text unique not null, username text unique, name text not null default '', bio text default '', pass text not null, last_seen integer default 0);
create table if not exists usernames(username text primary key, user_id integer not null);
create table if not exists chats(id integer primary key autoincrement, type text not null, name text, created_by integer, created_at integer default 0);
create table if not exists members(chat_id integer, user_id integer, role text default 'member', last_read integer default 0, primary key(chat_id,user_id));
create table if not exists messages(id integer primary key autoincrement, chat_id integer not null, sender_id integer not null, text text not null default '', reply_to integer, created_at integer not null, edited integer default 0, deleted integer default 0);
create index if not exists idx_msg_chat on messages(chat_id,id);
create table if not exists reactions(message_id integer, user_id integer, emoji text, primary key(message_id,user_id));
create table if not exists blocks(user_id integer, blocked_id integer, primary key(user_id,blocked_id));
`);

const app = express();
app.set('trust proxy', 1);
app.use(express.json({ limit: '100kb' }));

// ---------- helpers ----------
const normEmail = (e) => String(e || '').trim().toLowerCase();
const RESERVED = ['admin', 'auvyk', 'support', 'system', 'official', 'moderator', 'help'];

// Tingkat kekuatan password: 0 Sangat lemah, 1 Lemah, 2 Sedang, 3 Kuat, 4 Sangat kuat
function pwLevel(pw, email = '') {
  const p = String(pw);
  const low = p.toLowerCase();
  const local = email.split('@')[0];
  const common = ['password', '12345678', '123456789', 'qwerty', '11111111', 'iloveyou', 'admin123', 'auvyk', 'abcdefgh'];
  if (p.length < 8 || common.some((c) => low.includes(c)) || (local.length >= 3 && low.includes(local))) return 0;
  let s = 1;
  if (p.length >= 12) s++;
  if (/[a-z]/.test(p) && /[A-Z]/.test(p)) s++;
  if (/\d/.test(p)) s++;
  if (/[^A-Za-z0-9]/.test(p)) s++;
  return s <= 2 ? 1 : s - 1;
}
const validUsername = (u) => /^[a-z0-9_]{3,20}$/.test(u) && !RESERVED.includes(u);
const usernameTaken = (u) => !!db.prepare('select 1 from usernames where username=?').get(u);
const pub = (u) => ({ id: u.id, name: u.name, username: u.username, bio: u.bio, lastSeen: u.last_seen });
const self = (u) => ({ ...pub(u), email: u.email });
const isMember = (chatId, uid) => !!db.prepare('select 1 from members where chat_id=? and user_id=?').get(+chatId, uid);
const isBlocked = (by, who) => !!db.prepare('select 1 from blocks where user_id=? and blocked_id=?').get(by, who);

const hits = new Map();
function limit(req, res, next) {
  const now = Date.now();
  const a = (hits.get(req.ip) || []).filter((t) => now - t < 600000);
  if (a.length >= 30) return res.status(429).json({ error: 'Terlalu banyak percobaan, coba lagi nanti' });
  a.push(now);
  hits.set(req.ip, a);
  next();
}

function auth(req, res, next) {
  try {
    const t = (req.headers.authorization || '').replace('Bearer ', '');
    req.uid = jwt.verify(t, SECRET).uid;
    if (!db.prepare('select 1 from users where id=?').get(req.uid)) throw new Error('x');
    next();
  } catch {
    res.status(401).json({ error: 'Sesi tidak valid' });
  }
}

function msgOut(m) {
  const rs = db.prepare('select user_id,emoji from reactions where message_id=?').all(m.id);
  const reactions = {};
  for (const r of rs) (reactions[r.emoji] ||= []).push(r.user_id);
  const s = db.prepare('select name from users where id=?').get(m.sender_id);
  return {
    id: m.id, chatId: m.chat_id, senderId: m.sender_id, senderName: s ? s.name : '',
    text: m.deleted ? '' : m.text, replyTo: m.reply_to, createdAt: m.created_at,
    edited: !!m.edited, deleted: !!m.deleted, reactions,
  };
}

function chatsFor(uid) {
  const rows = db.prepare('select c.*,m.last_read from chats c join members m on m.chat_id=c.id where m.user_id=?').all(uid);
  const out = rows.map((c) => {
    const others = db.prepare('select u.id,u.name,m.last_read from members m join users u on u.id=m.user_id where m.chat_id=? and m.user_id!=?').all(c.id, uid);
    const last = db.prepare('select * from messages where chat_id=? order by id desc limit 1').get(c.id);
    const unread = db.prepare('select count(*) n from messages where chat_id=? and id>? and sender_id!=? and deleted=0').get(c.id, c.last_read, uid).n;
    const peer = c.type === 'direct' ? others[0] : null;
    return {
      id: c.id, type: c.type,
      title: c.type === 'direct' ? (peer ? peer.name : 'Pengguna') : c.name,
      peerId: peer ? peer.id : null, memberCount: others.length + 1, unread,
      readUpTo: others.length ? Math.min(...others.map((o) => o.last_read)) : 0,
      last: last ? { text: last.deleted ? 'Pesan dihapus' : last.text, createdAt: last.created_at, senderId: last.sender_id } : null,
      sortKey: last ? last.created_at : c.created_at,
    };
  });
  out.sort((a, b) => b.sortKey - a.sortKey);
  return out;
}

// ---------- REST ----------
app.get('/', (_, res) => res.send('AUVYK server OK'));

app.post('/api/register', limit, (req, res) => {
  const email = normEmail(req.body.email);
  const password = String(req.body.password || '');
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email) || email.length > 120) return res.status(400).json({ error: 'Email tidak valid' });
  if (pwLevel(password, email) < 2) return res.status(400).json({ error: 'Password terlalu lemah. Minimal tingkat Sedang' });
  try {
    const id = db.prepare('insert into users(email,pass) values(?,?)').run(email, bcrypt.hashSync(password, 10)).lastInsertRowid;
    const u = db.prepare('select * from users where id=?').get(id);
    res.json({ token: jwt.sign({ uid: u.id }, SECRET, { expiresIn: '90d' }), user: self(u) });
  } catch {
    res.status(409).json({ error: 'Email sudah terdaftar' });
  }
});

app.post('/api/login', limit, (req, res) => {
  const u = db.prepare('select * from users where email=?').get(normEmail(req.body.email));
  if (!u || !bcrypt.compareSync(String(req.body.password || ''), u.pass)) return res.status(401).json({ error: 'Email atau password salah' });
  res.json({ token: jwt.sign({ uid: u.id }, SECRET, { expiresIn: '90d' }), user: self(u) });
});

app.get('/api/me', auth, (req, res) => res.json({ user: self(db.prepare('select * from users where id=?').get(req.uid)) }));

app.get('/api/username/check', auth, (req, res) => {
  const u = String(req.query.u || '').trim().toLowerCase().replace(/^@/, '');
  if (!/^[a-z0-9_]{3,20}$/.test(u)) return res.json({ available: false, reason: '3-20 karakter: huruf kecil, angka, _' });
  if (RESERVED.includes(u) || usernameTaken(u)) return res.json({ available: false, reason: 'Username sudah dipakai' });
  res.json({ available: true });
});

// Dipanggil sekali setelah daftar: nama + username unik permanen
app.post('/api/setup', auth, (req, res) => {
  const cur = db.prepare('select * from users where id=?').get(req.uid);
  if (cur.username) return res.status(400).json({ error: 'Username sudah diatur dan tidak bisa diganti' });
  const name = String(req.body.name || '').trim().slice(0, 40);
  const u = String(req.body.username || '').trim().toLowerCase().replace(/^@/, '');
  if (!name) return res.status(400).json({ error: 'Nama wajib diisi' });
  if (!validUsername(u)) return res.status(400).json({ error: 'Username 3-20 karakter: huruf kecil, angka, _' });
  try {
    db.transaction(() => {
      db.prepare('insert into usernames(username,user_id) values(?,?)').run(u, req.uid);
      db.prepare('update users set name=?,username=? where id=?').run(name, u, req.uid);
    })();
  } catch {
    return res.status(409).json({ error: 'Username sudah dipakai' });
  }
  res.json({ user: self(db.prepare('select * from users where id=?').get(req.uid)) });
});

// Username tidak bisa diubah; hanya nama dan bio
app.put('/api/me', auth, (req, res) => {
  const name = String(req.body.name || '').trim().slice(0, 40);
  const bio = String(req.body.bio || '').trim().slice(0, 140);
  if (!name) return res.status(400).json({ error: 'Nama wajib diisi' });
  db.prepare('update users set name=?,bio=? where id=?').run(name, bio, req.uid);
  res.json({ user: self(db.prepare('select * from users where id=?').get(req.uid)) });
});

app.get('/api/users/search', auth, (req, res) => {
  const q = String(req.query.q || '').trim().toLowerCase().replace(/^@/, '');
  if (!q) return res.json({ users: [] });
  const rows = db.prepare('select * from users where id!=? and username is not null and (lower(name) like ? or lower(username) like ? or email=?) limit 20').all(req.uid, `%${q}%`, `%${q}%`, q);
  res.json({ users: rows.map(pub) });
});

app.get('/api/chats', auth, (req, res) => res.json({ chats: chatsFor(req.uid) }));

app.post('/api/chats/direct', auth, (req, res) => {
  const other = +req.body.userId;
  if (!other || other === req.uid) return res.status(400).json({ error: 'Pengguna tidak valid' });
  if (!db.prepare('select 1 from users where id=?').get(other)) return res.status(404).json({ error: 'Pengguna tidak ditemukan' });
  const ex = db.prepare("select c.id from chats c where c.type='direct' and exists(select 1 from members where chat_id=c.id and user_id=?) and exists(select 1 from members where chat_id=c.id and user_id=?)").get(req.uid, other);
  if (ex) return res.json({ chatId: ex.id });
  const id = db.transaction(() => {
    const cid = db.prepare("insert into chats(type,created_by,created_at) values('direct',?,?)").run(req.uid, Date.now()).lastInsertRowid;
    const im = db.prepare('insert into members(chat_id,user_id) values(?,?)');
    im.run(cid, req.uid); im.run(cid, other);
    return Number(cid);
  })();
  res.json({ chatId: id });
});

app.post('/api/chats/group', auth, (req, res) => {
  const name = String(req.body.name || '').trim().slice(0, 40);
  const ids = [...new Set((req.body.memberIds || []).map(Number))].filter((x) => x && x !== req.uid && db.prepare('select 1 from users where id=?').get(x));
  if (!name) return res.status(400).json({ error: 'Nama grup wajib diisi' });
  if (!ids.length) return res.status(400).json({ error: 'Pilih minimal 1 anggota' });
  const id = db.transaction(() => {
    const cid = db.prepare("insert into chats(type,name,created_by,created_at) values('group',?,?,?)").run(name, req.uid, Date.now()).lastInsertRowid;
    db.prepare("insert into members(chat_id,user_id,role) values(?,?,'admin')").run(cid, req.uid);
    for (const m of ids) db.prepare('insert into members(chat_id,user_id) values(?,?)').run(cid, m);
    return Number(cid);
  })();
  for (const m of ids) emit(m, { type: 'chats_changed' });
  res.json({ chatId: id });
});

app.get('/api/chats/:id/messages', auth, (req, res) => {
  if (!isMember(req.params.id, req.uid)) return res.status(403).json({ error: 'Bukan anggota' });
  const rows = db.prepare('select * from (select * from messages where chat_id=? order by id desc limit 200) order by id').all(+req.params.id);
  res.json({ messages: rows.map(msgOut) });
});

app.post('/api/chats/:id/leave', auth, (req, res) => {
  const c = db.prepare("select * from chats where id=? and type='group'").get(+req.params.id);
  if (!c || !isMember(c.id, req.uid)) return res.status(404).json({ error: 'Grup tidak ditemukan' });
  db.prepare('delete from members where chat_id=? and user_id=?').run(c.id, req.uid);
  res.json({ ok: true });
});

app.post('/api/block', auth, (req, res) => {
  const who = +req.body.userId;
  if (!who || who === req.uid) return res.status(400).json({ error: 'Pengguna tidak valid' });
  if (req.body.block === false) db.prepare('delete from blocks where user_id=? and blocked_id=?').run(req.uid, who);
  else db.prepare('insert or ignore into blocks(user_id,blocked_id) values(?,?)').run(req.uid, who);
  res.json({ ok: true });
});

app.use((err, _req, res, _next) => res.status(500).json({ error: 'Kesalahan server' }));

// ---------- WebSocket ----------
const server = http.createServer(app);
const wss = new WebSocketServer({ server, path: '/ws' });
const sockets = new Map();

function emit(uid, payload) {
  const s = sockets.get(uid);
  if (s) for (const w of s) if (w.readyState === 1) w.send(JSON.stringify(payload));
}
function emitChat(chatId, payload, except) {
  for (const m of db.prepare('select user_id from members where chat_id=?').all(chatId)) if (m.user_id !== except) emit(m.user_id, payload);
}
function emitAll(payload) { for (const uid of sockets.keys()) emit(uid, payload); }
function emitRead(chatId) {
  const ms = db.prepare('select user_id,last_read from members where chat_id=?').all(chatId);
  for (const m of ms) {
    const o = ms.filter((x) => x.user_id !== m.user_id).map((x) => x.last_read);
    emit(m.user_id, { type: 'read', chatId, readUpTo: o.length ? Math.min(...o) : 0 });
  }
}

function handle(uid, d) {
  const t = d.type;
  const chatId = +d.chatId;
  if (t === 'typing') {
    if (isMember(chatId, uid)) emitChat(chatId, { type: 'typing', chatId, userId: uid }, uid);
    return;
  }
  if (t === 'read') {
    if (!isMember(chatId, uid)) return;
    db.prepare('update members set last_read=max(last_read,?) where chat_id=? and user_id=?').run(+d.upTo || 0, chatId, uid);
    emitRead(chatId);
    return;
  }
  if (t === 'send') {
    const text = String(d.text || '').trim().slice(0, 4000);
    if (!text || !isMember(chatId, uid)) return;
    const chat = db.prepare('select * from chats where id=?').get(chatId);
    if (chat.type === 'direct') {
      const peer = db.prepare('select user_id from members where chat_id=? and user_id!=?').get(chatId, uid);
      if (peer && isBlocked(peer.user_id, uid)) return emit(uid, { type: 'error', text: 'Pesan tidak dapat dikirim' });
      if (peer && isBlocked(uid, peer.user_id)) return emit(uid, { type: 'error', text: 'Buka blokir untuk mengirim pesan' });
    }
    let reply = null;
    if (d.replyTo) {
      const r = db.prepare('select id from messages where id=? and chat_id=?').get(+d.replyTo, chatId);
      reply = r ? r.id : null;
    }
    const id = db.prepare('insert into messages(chat_id,sender_id,text,reply_to,created_at) values(?,?,?,?,?)').run(chatId, uid, text, reply, Date.now()).lastInsertRowid;
    emitChat(chatId, { type: 'message', message: msgOut(db.prepare('select * from messages where id=?').get(id)) });
    return;
  }
  if (t === 'edit' || t === 'delete' || t === 'react') {
    const m = db.prepare('select * from messages where id=?').get(+d.id);
    if (!m || m.deleted || !isMember(m.chat_id, uid)) return;
    if (t === 'edit' || t === 'delete') {
      if (m.sender_id !== uid) return;
      if (t === 'edit') {
        const text = String(d.text || '').trim().slice(0, 4000);
        if (!text) return;
        db.prepare('update messages set text=?,edited=1 where id=?').run(text, m.id);
      } else {
        db.prepare("update messages set deleted=1,text='' where id=?").run(m.id);
        db.prepare('delete from reactions where message_id=?').run(m.id);
      }
    } else {
      const emoji = String(d.emoji || '').slice(0, 8);
      if (!emoji) return;
      const ex = db.prepare('select emoji from reactions where message_id=? and user_id=?').get(m.id, uid);
      if (ex && ex.emoji === emoji) db.prepare('delete from reactions where message_id=? and user_id=?').run(m.id, uid);
      else db.prepare('insert or replace into reactions(message_id,user_id,emoji) values(?,?,?)').run(m.id, uid, emoji);
    }
    emitChat(m.chat_id, { type: 'message_updated', message: msgOut(db.prepare('select * from messages where id=?').get(m.id)) });
  }
}

wss.on('connection', (ws, req) => {
  let uid;
  try {
    uid = jwt.verify(new URL(req.url, 'http://x').searchParams.get('token'), SECRET).uid;
  } catch { return ws.close(4001); }
  ws.alive = true;
  ws.on('pong', () => { ws.alive = true; });
  if (!sockets.has(uid)) sockets.set(uid, new Set());
  const first = sockets.get(uid).size === 0;
  sockets.get(uid).add(ws);
  ws.send(JSON.stringify({ type: 'online', ids: [...sockets.keys()] }));
  if (first) emitAll({ type: 'presence', userId: uid, online: true });
  ws.on('message', (raw) => {
    try { handle(uid, JSON.parse(raw)); } catch { emit(uid, { type: 'error', text: 'Permintaan tidak valid' }); }
  });
  ws.on('close', () => {
    const s = sockets.get(uid);
    s.delete(ws);
    if (!s.size) {
      sockets.delete(uid);
      db.prepare('update users set last_seen=? where id=?').run(Date.now(), uid);
      emitAll({ type: 'presence', userId: uid, online: false });
    }
  });
});

setInterval(() => {
  wss.clients.forEach((w) => {
    if (w.alive === false) return w.terminate();
    w.alive = false;
    w.ping();
  });
}, 30000);

server.listen(PORT, () => console.log('AUVYK server jalan di port ' + PORT));
