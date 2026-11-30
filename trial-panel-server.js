const http = require('http');
const fs = require('fs');
const path = require('path');

const PORT = 8095;
const DB = '/opt/km-verify/server/data/db.json';
const PAGE = '/opt/km-verify/server/trial-panel.html';

const now = () => Math.floor(Date.now() / 1000);

function readDB() {
  try { return JSON.parse(fs.readFileSync(DB, 'utf8')); } catch (e) { return {}; }
}
function writeDB(d) {
  try { fs.writeFileSync(DB, JSON.stringify(d, null, 2)); } catch (e) {}
}

function send(res, st, body, ct) {
  res.writeHead(st, {
    'Content-Type': ct || 'application/json; charset=utf-8',
    'Cache-Control': 'no-store'
  });
  res.end(typeof body === 'string' ? body : JSON.stringify(body));
}

function readBody(req) {
  return new Promise(r => {
    let raw = '';
    req.on('data', c => { raw += c; if (raw.length > 65536) req.destroy(); });
    req.on('end', () => { try { r(JSON.parse(raw || '{}')); } catch (e) { r({}); } });
    req.on('error', () => r({}));
  });
}

// 剩余时间
function remainText(expiresAt) {
  if (!expiresAt) return '-';
  const exp = new Date(expiresAt).getTime() / 1000;
  const left = exp - now();
  if (left <= 0) return '已过期';
  const h = Math.floor(left / 3600);
  const m = Math.floor((left % 3600) / 60);
  if (h > 0) return h + '小时' + m + '分';
  return m + '分钟';
}

// 试用列表
function getTrialList() {
  const db = readDB();
  const keys = db.keys || [];

  return keys.filter(k => k.type === 'trial').map(k => {
    let state = 'unused';
    let remain = '-';

    if (k.status === 'activated') {
      state = 'active';
      remain = remainText(k.expiresAt);
      // 超过 3 分钟没心跳算离线
      if (k.lastHeartbeatAt) {
        const hb = new Date(k.lastHeartbeatAt).getTime() / 1000;
        if (now() - hb > 180) state = 'offline';
      }
      // 到期判断
      if (k.expiresAt && new Date(k.expiresAt).getTime() / 1000 < now()) {
        state = 'expired';
      }
    } else if (k.status === 'expired') {
      state = 'expired';
      remain = '已过期';
    } else if (k.status === 'banned') {
      state = 'banned';
      remain = '已封禁';
    }

    // 格式化心跳时间
    let hbText = '';
    if (k.lastHeartbeatAt) {
      try {
        const d = new Date(k.lastHeartbeatAt);
        hbText = d.getFullYear() + '-' +
          String(d.getMonth()+1).padStart(2,'0') + '-' +
          String(d.getDate()).padStart(2,'0') + ' ' +
          String(d.getHours()).padStart(2,'0') + ':' +
          String(d.getMinutes()).padStart(2,'0') + ':' +
          String(d.getSeconds()).padStart(2,'0');
      } catch (e) {}
    }

    return {
      id: k.id,
      mask: k.keyMask || '',
      state,
      remain,
      device: k.deviceName || '',
      deviceId: k.deviceId || '',
      lastHeartbeat: hbText,
      expiresAt: k.expiresAt || null,
      activatedAt: k.activatedAt || null
    };
  }).sort((a, b) => b.id - a.id);
}

// 执行操作
function doAction(id, action) {
  const db = readDB();
  const keys = db.keys || [];
  const k = keys.find(x => x.id === Number(id));
  if (!k) return { ok: false, msg: '卡密不存在' };

  if (action === 'ban') {
    k.status = 'banned';
    k.bannedAt = new Date().toISOString();
  } else if (action === 'unban') {
    const expired = k.expiresAt && new Date(k.expiresAt).getTime() / 1000 < now();
    k.status = expired ? 'expired' : (k.activatedAt ? 'activated' : 'unused');
  } else if (action === 'del') {
    const idx = keys.indexOf(k);
    if (idx >= 0) keys.splice(idx, 1);
  } else {
    return { ok: false, msg: '未知操作' };
  }

  writeDB(db);
  return { ok: true };
}

http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  const p = url.pathname;

  // 页面
  if (p === '/' || p === '/trial-panel' || p === '/trial-panel/') {
    try {
      const html = fs.readFileSync(PAGE, 'utf8');
      return send(res, 200, html, 'text/html; charset=utf-8');
    } catch (e) {
      return send(res, 500, 'panel not found', 'text/plain');
    }
  }

  // 列表
  if (p === '/api/list') {
    return send(res, 200, { ok: true, list: getTrialList() });
  }

  // 操作
  if (p === '/api/act' && req.method === 'POST') {
    const b = await readBody(req);
    return send(res, 200, doAction(b.id, b.action));
  }

  send(res, 404, { ok: false, msg: 'not found' });
}).listen(PORT, '127.0.0.1', () => {
  console.log('trial panel on ' + PORT);
});
