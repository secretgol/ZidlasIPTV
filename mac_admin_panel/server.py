#!/usr/bin/env python3
"""
Open IPTV - Yerel Şifreli MAC Yönetim Paneli
Sadece Python 3 standart kütüphanesi ile çalışır (ek kurulum gerekmez).
"""
import hashlib
import hmac
import json
import os
import re
import secrets
import socket
import sqlite3
import threading
import time
import urllib.parse
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HOST = os.environ.get("OPEN_IPTV_PANEL_HOST", "127.0.0.1")
PORT = int(os.environ.get("OPEN_IPTV_PANEL_PORT", "8787"))
DB_PATH = Path(__file__).resolve().parent / "mac_panel.db"
SESSIONS: dict[str, float] = {}
SESSION_TTL = 12 * 3600
RATE_LIMITS: dict[str, list[float]] = {}


def check_rate_limit(key: str, max_attempts: int = 5, window_sec: int = 900) -> bool:
    now = time.time()
    arr = [t for t in RATE_LIMITS.get(key, []) if now - t < window_sec]
    if len(arr) >= max_attempts:
        RATE_LIMITS[key] = arr
        return False
    arr.append(now)
    RATE_LIMITS[key] = arr
    return True


def clear_rate_limit(key: str) -> None:
    RATE_LIMITS.pop(key, None)


def sha256_hex(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def norm_mac(raw: str) -> str:
    h = re.sub(r"[^0-9A-Fa-f]", "", raw or "").upper()
    if len(h) != 12:
        return (raw or "").strip().upper()
    return ":".join(h[i : i + 2] for i in range(0, 12, 2))


def get_lan_ip() -> str:
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except Exception:
        return "127.0.0.1"


def init_db() -> None:
    with sqlite3.connect(DB_PATH) as con:
        con.execute("CREATE TABLE IF NOT EXISTS config(key TEXT PRIMARY KEY, value TEXT)")
        con.execute(
            """CREATE TABLE IF NOT EXISTS devices(
                mac TEXT PRIMARY KEY,
                label TEXT DEFAULT '',
                active INTEGER DEFAULT 1,
                expires_at TEXT DEFAULT '',
                sources_json TEXT DEFAULT '[]',
                last_seen INTEGER DEFAULT 0,
                updated_at INTEGER DEFAULT 0,
                token_hash TEXT DEFAULT '',
                device_key TEXT DEFAULT ''
            )"""
        )
        for col in ("token_hash", "device_key"):
            try:
                con.execute(f"ALTER TABLE devices ADD COLUMN {col} TEXT DEFAULT ''")
            except sqlite3.OperationalError:
                pass
        con.commit()


def hash_password(password: str, salt: str | None = None) -> str:
    salt = salt or secrets.token_hex(16)
    dk = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt.encode("utf-8"), 120_000)
    return f"{salt}${dk.hex()}"


def verify_password(password: str, stored: str) -> bool:
    if "$" not in stored:
        return False
    salt, _ = stored.split("$", 1)
    return hmac.compare_digest(hash_password(password, salt), stored)


def get_admin_hash() -> str:
    with sqlite3.connect(DB_PATH) as con:
        row = con.execute("SELECT value FROM config WHERE key='admin_hash'").fetchone()
        return row[0] if row else ""


def set_admin_password(password: str) -> None:
    with sqlite3.connect(DB_PATH) as con:
        con.execute(
            "INSERT OR REPLACE INTO config(key, value) VALUES('admin_hash', ?)",
            (hash_password(password),),
        )
        con.commit()


def check_token(headers) -> bool:
    auth = headers.get("Authorization", "")
    if not auth.startswith("Bearer "):
        return False
    tok = auth[7:].strip()
    exp = SESSIONS.get(tok)
    if not exp or exp < time.time():
        SESSIONS.pop(tok, None)
        return False
    return True


ADMIN_HTML = r"""<!doctype html>
<html lang="tr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Open IPTV — MAC Yönetim Paneli</title>
<style>
  :root{--bg:#05060B;--panel:#0C0E16;--surf:#141826;--line:rgba(255,255,255,.10);--cyan:#22D3EE;--gold:#D9BC84;--red:#EF4444;--ok:#34D399;--txt:#EDEFF7;--muted:#8B93A7}
  *{box-sizing:border-box} body{margin:0;background:var(--bg);color:var(--txt);font:14px/1.5 'Segoe UI',system-ui,sans-serif}
  header{display:flex;align-items:center;gap:12px;padding:16px 24px;background:var(--panel);border-bottom:1px solid var(--line);flex-wrap:wrap}
  .dot{width:10px;height:10px;border-radius:50%;background:var(--gold)}
  h1{margin:0;font-size:18px;letter-spacing:-.3px}
  .pill{padding:4px 11px;border-radius:999px;background:var(--surf);border:1px solid var(--line);font-size:12px;color:var(--cyan)}
  .wrap{max-width:1080px;margin:24px auto;padding:0 18px}
  .card{background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:20px;margin-bottom:18px}
  .row{display:flex;gap:10px;flex-wrap:wrap;align-items:center}
  input,select,textarea{background:var(--surf);color:var(--txt);border:1px solid var(--line);border-radius:10px;padding:9px 12px;font:inherit;outline:none}
  input:focus,select:focus{border-color:var(--cyan)}
  button{cursor:pointer;border:0;border-radius:999px;padding:9px 16px;font:600 13px inherit;background:var(--cyan);color:#041418}
  button.sec{background:var(--surf);color:var(--txt);border:1px solid var(--line)}
  button.danger{background:rgba(239,68,68,.16);color:var(--red);border:1px solid rgba(239,68,68,.35)}
  table{width:100%;border-collapse:collapse;margin-top:10px}
  th,td{text-align:left;padding:11px 10px;border-bottom:1px solid var(--line);font-size:13px}
  th{color:var(--muted);font-size:11.5px;text-transform:uppercase;letter-spacing:.4px}
  .tag{display:inline-block;padding:2px 8px;border-radius:6px;font-size:11px;font-weight:700;background:var(--surf);border:1px solid var(--line)}
  .tag.ok{color:var(--ok)} .tag.off{color:var(--red)}
  .muted{color:var(--muted);font-size:12.5px}
  .hidden{display:none!important}
  .src-box{background:var(--surf);border:1px solid var(--line);border-radius:12px;padding:12px;margin-top:10px}
  .grid2{display:grid;grid-template-columns:1fr 1fr;gap:10px}
  @media(max-width:720px){.grid2{grid-template-columns:1fr}}
</style>
</head>
<body>
<header>
  <span class="dot"></span>
  <h1>Open IPTV — MAC Yönetim Paneli</h1>
  <span class="pill" id="lanUrl">Yükleniyor…</span>
  <span style="flex:1"></span>
  <button class="sec hidden" id="btnLogout" onclick="logout()">Çıkış</button>
</header>

<div class="wrap">
  <!-- Giriş / İlk Şifre -->
  <div class="card" id="authCard" style="max-width:440px;margin:48px auto">
    <h2 id="authTitle" style="margin-top:0">Admin Girişi</h2>
    <p class="muted" id="authSub">Devam etmek için yönetici şifrenizi girin.</p>
    <div class="row" style="flex-direction:column;align-items:stretch">
      <input type="password" id="authPass" placeholder="Yönetici şifresi" onkeydown="if(event.key==='Enter')doAuth()">
      <button onclick="doAuth()" id="authBtn">Giriş Yap</button>
      <div id="authErr" style="color:var(--red);font-size:12.5px"></div>
    </div>
  </div>

  <!-- Ana Panel -->
  <div id="appArea" class="hidden">
    <div class="card">
      <div class="row" style="justify-content:space-between;margin-bottom:12px">
        <div>
          <strong style="font-size:16px">MAC Adresine Yayın Ekle / Düzenle</strong>
          <div class="muted">Kullanıcının Open IPTV uygulamasında görünen MAC adresini girip M3U veya Xtream yayınını atayın.</div>
        </div>
        <button class="sec" onclick="clearForm()">Formu Temizle</button>
      </div>
      <div class="grid2">
        <input id="fMac" placeholder="MAC Adresi (örn: 00:1A:79:AB:CD:EF)">
        <input id="fLabel" placeholder="Müşteri / Cihaz Notu (örn: Ahmet - Salon TV)">
        <input id="fExp" type="date" title="Bitiş tarihi (isteğe bağlı)">
        <label class="row" style="gap:8px;padding:6px 4px">
          <input type="checkbox" id="fActive" checked> <span>Aktif (yayın gönderilsin)</span>
        </label>
      </div>

      <div style="margin-top:14px">
        <div class="row" style="justify-content:space-between">
          <strong style="font-size:13.5px;color:var(--cyan)">Atanan Yayın Listeleri</strong>
          <button class="sec" onclick="addSourceRow()">+ Yayın Satırı Ekle</button>
        </div>
        <div id="sourcesWrap"></div>
      </div>

      <div class="row" style="margin-top:16px">
        <button onclick="saveDevice()">Cihazı Kaydet ve Yayınla</button>
        <span id="saveMsg" class="muted"></span>
      </div>
    </div>

    <div class="card">
      <div class="row" style="justify-content:space-between">
        <strong style="font-size:16px">Kayıtlı Cihazlar (<span id="devCount">0</span>)</strong>
        <input id="searchMac" placeholder="MAC veya isim ara…" oninput="renderList()" style="width:240px">
      </div>
      <div style="overflow-x:auto">
        <table>
          <thead><tr><th>MAC Adresi</th><th>Not</th><th>Liste</th><th>Durum</th><th>Son Bağlantı</th><th>İşlem</th></tr></thead>
          <tbody id="devRows"></tbody>
        </table>
      </div>
    </div>
  </div>
</div>

<script>
let token = localStorage.getItem('oiptv_tok') || '';
let hasPass = true;
let devices = [];

async function api(path, opts={}){
  const headers = {'Content-Type':'application/json', ...(opts.headers||{})};
  if(token) headers['Authorization'] = 'Bearer ' + token;
  const r = await fetch(path, {...opts, headers});
  const j = await r.json().catch(()=>({}));
  if(!r.ok) throw new Error(j.error || ('HTTP ' + r.status));
  return j;
}

async function boot(){
  const info = await api('/api/status');
  document.getElementById('lanUrl').textContent = 'Cihaz Bağlantı Adresi: ' + info.lan_url;
  hasPass = info.configured;
  if(!hasPass){
    document.getElementById('authTitle').textContent = 'İlk Kurulum: Admin Şifresi Belirle';
    document.getElementById('authSub').textContent = 'Sadece sizin erişebileceğiniz güçlü bir şifre oluşturun (en az 4 karakter).';
    document.getElementById('authBtn').textContent = 'Şifreyi Kaydet ve Başla';
  }
  if(token){
    try { await loadDevices(); showApp(); return; } catch(e){ token=''; localStorage.removeItem('oiptv_tok'); }
  }
}

async function doAuth(){
  const pass = document.getElementById('authPass').value;
  const err = document.getElementById('authErr');
  err.textContent = '';
  try {
    const endpoint = hasPass ? '/api/admin/login' : '/api/admin/setup';
    const res = await api(endpoint, {method:'POST', body: JSON.stringify({password: pass})});
    token = res.token;
    localStorage.setItem('oiptv_tok', token);
    hasPass = true;
    await loadDevices();
    showApp();
  } catch(e){ err.textContent = e.message; }
}

function showApp(){
  document.getElementById('authCard').classList.add('hidden');
  document.getElementById('appArea').classList.remove('hidden');
  document.getElementById('btnLogout').classList.remove('hidden');
  if(!document.querySelector('.src-box')) addSourceRow();
}

function logout(){
  token = '';
  localStorage.removeItem('oiptv_tok');
  location.reload();
}

function addSourceRow(s={}){
  const div = document.createElement('div');
  div.className = 'src-box';
  const type = s.type || 'xtream';
  div.innerHTML = `
    <div class="grid2">
      <select class="s-type" onchange="toggleFields(this)">
        <option value="xtream" ${type==='xtream'?'selected':''}>Xtream Codes</option>
        <option value="m3u" ${type==='m3u'?'selected':''}>M3U URL</option>
        <option value="stalker" ${type==='stalker'?'selected':''}>MAC / Stalker Portal</option>
      </select>
      <input class="s-name" placeholder="Liste Adı (örn: VIP IPTV)" value="${esc(s.name||'')}">
      <input class="s-url" placeholder="Sunucu veya M3U URL" value="${esc(s.url||'')}">
      <input class="s-epg" placeholder="Ek EPG XMLTV URL (isteğe bağlı)" value="${esc(s.epgUrl||'')}">
      <input class="s-user" placeholder="Kullanıcı adı / Portal MAC" value="${esc(s.user||'')}">
      <input class="s-pass" placeholder="Şifre" value="${esc(s.pass||'')}">
    </div>
    <div style="margin-top:8px;text-align:right"><button class="danger" onclick="this.closest('.src-box').remove()">Satırı Kaldır</button></div>
  `;
  document.getElementById('sourcesWrap').appendChild(div);
  toggleFields(div.querySelector('.s-type'));
}

function toggleFields(sel){
  const box = sel.closest('.src-box');
  const t = sel.value;
  box.querySelector('.s-user').style.display = (t==='m3u') ? 'none' : '';
  box.querySelector('.s-pass').style.display = (t==='xtream') ? '' : 'none';
}

function esc(v){ return String(v).replace(/&/g,'&amp;').replace(/"/g,'&quot;').replace(/</g,'&lt;'); }

function clearForm(){
  document.getElementById('fMac').value = '';
  document.getElementById('fLabel').value = '';
  document.getElementById('fExp').value = '';
  document.getElementById('fActive').checked = true;
  document.getElementById('sourcesWrap').innerHTML = '';
  addSourceRow();
}

async function saveDevice(){
  const mac = document.getElementById('fMac').value.trim();
  const label = document.getElementById('fLabel').value.trim();
  const expires_at = document.getElementById('fExp').value.trim();
  const active = document.getElementById('fActive').checked;
  const sources = [];
  document.querySelectorAll('.src-box').forEach((b, idx) => {
    const url = b.querySelector('.s-url').value.trim();
    if(!url) return;
    sources.push({
      id: 'mac_' + idx + '_' + Date.now(),
      name: b.querySelector('.s-name').value.trim() || 'Playlist',
      type: b.querySelector('.s-type').value,
      url,
      user: b.querySelector('.s-user').value.trim(),
      pass: b.querySelector('.s-pass').value.trim(),
      epgUrl: b.querySelector('.s-epg').value.trim(),
    });
  });
  const msg = document.getElementById('saveMsg');
  try {
    await api('/api/admin/device', {method:'POST', body: JSON.stringify({mac, label, expires_at, active, sources})});
    msg.textContent = 'Kaydedildi!';
    setTimeout(()=>msg.textContent='', 3000);
    await loadDevices();
  } catch(e){ msg.textContent = 'Hata: ' + e.message; }
}

async function loadDevices(){
  const res = await api('/api/admin/devices');
  devices = res.devices || [];
  renderList();
}

function renderList(){
  const q = (document.getElementById('searchMac').value || '').toLowerCase();
  const list = devices.filter(d => !q || d.mac.toLowerCase().includes(q) || (d.label||'').toLowerCase().includes(q));
  document.getElementById('devCount').textContent = list.length;
  document.getElementById('devRows').innerHTML = list.map(d => {
    const seen = d.last_seen ? new Date(d.last_seen * 1000).toLocaleString('tr-TR') : 'Henüz bağlanmadı';
    return `<tr>
      <td><strong>${esc(d.mac)}</strong></td>
      <td>${esc(d.label || '-')}</td>
      <td>${(d.sources||[]).length} liste</td>
      <td><span class="tag ${d.active?'ok':'off'}">${d.active?'Aktif':'Pasif'}</span>${d.expires_at ? ' <span class="muted">('+esc(d.expires_at)+')</span>' : ''}</td>
      <td class="muted">${esc(seen)}</td>
      <td class="row">
        <button class="sec" onclick='editDev(${JSON.stringify(d.mac)})'>Düzenle</button>
        <button class="danger" onclick='delDev(${JSON.stringify(d.mac)})'>Sil</button>
      </td>
    </tr>`;
  }).join('');
}

function editDev(mac){
  const d = devices.find(x => x.mac === mac);
  if(!d) return;
  document.getElementById('fMac').value = d.mac;
  document.getElementById('fLabel').value = d.label || '';
  document.getElementById('fExp').value = d.expires_at || '';
  document.getElementById('fActive').checked = !!d.active;
  document.getElementById('sourcesWrap').innerHTML = '';
  (d.sources && d.sources.length ? d.sources : [{}]).forEach(s => addSourceRow(s));
  window.scrollTo({top:0, behavior:'smooth'});
}

async function delDev(mac){
  if(!confirm(mac + ' cihazı silinsin mi?')) return;
  await api('/api/admin/device/' + encodeURIComponent(mac), {method:'DELETE'});
  await loadDevices();
}

boot();
</script>
</body>
</html>
"""


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _send(self, code: int, body: bytes, ctype: str = "application/json; charset=utf-8", allow_cors: bool = False):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        if allow_cors:
            self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(body)

    def _json(self, code: int, obj: dict, allow_cors: bool = False):
        self._send(code, json.dumps(obj, ensure_ascii=False).encode("utf-8"), allow_cors=allow_cors)

    def _read_json(self) -> dict:
        ln = int(self.headers.get("Content-Length", "0"))
        if ln <= 0:
            return {}
        return json.loads(self.rfile.read(ln).decode("utf-8"))

    def do_OPTIONS(self):
        parsed = urllib.parse.urlparse(self.path)
        self.send_response(204)
        if parsed.path.startswith("/api/device"):
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Access-Control-Allow-Methods", "GET,POST,OPTIONS")
            self.send_header("Access-Control-Allow-Headers", "Content-Type,X-Device-Token,X-Device-Key")
            self.send_header("Vary", "Origin")
        self.end_headers()

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        ip = self.client_address[0] if self.client_address else "unknown"
        if path in ("/", "/index.html"):
            self._send(200, ADMIN_HTML.encode("utf-8"), "text/html; charset=utf-8")
            return
        if path == "/api/status":
            self._json(200, {"configured": bool(get_admin_hash()), "lan_url": f"http://{HOST if HOST != '0.0.0.0' else get_lan_ip()}:{PORT}"})
            return
        if path.startswith("/api/device/"):
            if not check_rate_limit(f"dev:{ip}", 30, 60):
                self._json(429, {"error": "Çok fazla istek. Lütfen biraz bekleyin."}, allow_cors=True)
                return
            mac = norm_mac(urllib.parse.unquote(path[len("/api/device/") :]))
            req_token = (self.headers.get("X-Device-Token") or "").strip()
            if len(req_token) < 32:
                self._json(401, {"error": "Cihaz doğrulama anahtarı (X-Device-Token) gerekli."}, allow_cors=True)
                return
            req_hash = sha256_hex(req_token)
            with sqlite3.connect(DB_PATH) as con:
                row = con.execute(
                    "SELECT label, active, expires_at, sources_json, updated_at, token_hash, device_key FROM devices WHERE mac=?",
                    (mac,),
                ).fetchone()
                if not row:
                    self._json(404, {"error": "Bu MAC adresine tanımlı yayın bulunamadı."}, allow_cors=True)
                    return
                label, active, expires_at, sources_json, updated_at, token_hash, device_key = row
                if token_hash and not hmac.compare_digest(token_hash, req_hash):
                    self._json(401, {"error": "Cihaz doğrulama anahtarı geçersiz."}, allow_cors=True)
                    return
                if not token_hash:
                    req_key = (self.headers.get("X-Device-Key") or "").strip()
                    if not device_key or not hmac.compare_digest(device_key, req_key):
                        self._json(401, {"error": "Cihaz henüz eşleştirilmemiş. İlk bağlantı için 6 haneli X-Device-Key gerekli."}, allow_cors=True)
                        return
                    con.execute("UPDATE devices SET token_hash=? WHERE mac=?", (req_hash, mac))
                if not active:
                    self._json(403, {"error": "Bu cihazın aboneliği pasif durumda."}, allow_cors=True)
                    return
                if expires_at and expires_at < time.strftime("%Y-%m-%d"):
                    self._json(403, {"error": f"Abonelik süresi dolmuş ({expires_at})."}, allow_cors=True)
                    return
                con.execute("UPDATE devices SET last_seen=? WHERE mac=?", (int(time.time()), mac))
                con.commit()
            self._json(
                200,
                {
                    "mac": mac,
                    "label": label,
                    "device_key": device_key or "",
                    "updated_at": updated_at or 0,
                    "sources": json.loads(sources_json or "[]"),
                },
                allow_cors=True,
            )
            return
        if path == "/api/admin/devices":
            if not check_token(self.headers):
                self._json(401, {"error": "Yetkisiz erişim"})
                return
            with sqlite3.connect(DB_PATH) as con:
                rows = con.execute(
                    "SELECT mac, label, active, expires_at, sources_json, last_seen FROM devices ORDER BY updated_at DESC"
                ).fetchall()
            out = [
                {
                    "mac": r[0],
                    "label": r[1],
                    "active": bool(r[2]),
                    "expires_at": r[3],
                    "sources": json.loads(r[4] or "[]"),
                    "last_seen": r[5],
                }
                for r in rows
            ]
            self._json(200, {"devices": out})
            return
        self._json(404, {"error": "Bulunamadı"})

    def do_POST(self):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        data = self._read_json()

        ip = self.client_address[0] if self.client_address else "unknown"

        if path == "/api/device/register":
            if not check_rate_limit(f"reg:{ip}", 20, 600):
                self._json(429, {"error": "Çok fazla istek. Biraz bekleyin."}, allow_cors=True)
                return
            mac = norm_mac(str(data.get("mac", "")))
            tok = str(data.get("device_token", "")).strip()
            if len(re.sub(r"[^0-9A-F]", "", mac)) != 12 or len(tok) < 32:
                self._json(400, {"error": "Geçersiz MAC veya cihaz anahtarı."}, allow_cors=True)
                return
            th = sha256_hex(tok)
            with sqlite3.connect(DB_PATH) as con:
                row = con.execute("SELECT token_hash, device_key FROM devices WHERE mac=?", (mac,)).fetchone()
                if row and row[0] and not hmac.compare_digest(row[0], th):
                    self._json(403, {"error": "Bu MAC başka bir cihaz anahtarıyla kayıtlı."}, allow_cors=True)
                    return
                if row and not row[0]:
                    req_key = str(data.get("device_key") or self.headers.get("X-Device-Key") or "").strip()
                    if not row[1] or not hmac.compare_digest(row[1], req_key):
                        self._json(403, {"error": "Ön-tanımlı MAC kaydı için 6 haneli device_key gerekli."}, allow_cors=True)
                        return
                dkey = (row[1] if row and row[1] else str(100000 + secrets.randbelow(900000)))
                con.execute(
                    """INSERT INTO devices(mac, label, active, sources_json, last_seen, token_hash, device_key)
                       VALUES(?, 'Yeni Cihaz', 1, '[]', ?, ?, ?)
                       ON CONFLICT(mac) DO UPDATE SET token_hash=excluded.token_hash, device_key=excluded.device_key, last_seen=excluded.last_seen""",
                    (mac, int(time.time()), th, dkey),
                )
                con.commit()
            self._json(200, {"ok": True, "mac": mac, "device_key": dkey}, allow_cors=True)
            return

        if path == "/api/admin/setup":
            if get_admin_hash():
                self._json(403, {"error": "İlk kurulum kilitli."})
                return
            pw = str(data.get("password", "")).strip()
            if len(pw) < 10:
                self._json(400, {"error": "Şifre en az 10 karakter olmalıdır."})
                return
            set_admin_password(pw)
            tok = secrets.token_urlsafe(32)
            SESSIONS[tok] = time.time() + SESSION_TTL
            self._json(200, {"token": tok})
            return

        if path == "/api/admin/login":
            rl_key = f"login:{ip}"
            if not check_rate_limit(rl_key, 5, 900):
                self._json(429, {"error": "Çok fazla hatalı giriş denemesi. 15 dakika bekleyin."})
                return
            pw = str(data.get("password", ""))
            if not verify_password(pw, get_admin_hash()):
                self._json(401, {"error": "Şifre yanlış."})
                return
            clear_rate_limit(rl_key)
            tok = secrets.token_urlsafe(32)
            SESSIONS[tok] = time.time() + SESSION_TTL
            self._json(200, {"token": tok})
            return

        if path == "/api/admin/device":
            if not check_token(self.headers):
                self._json(401, {"error": "Yetkisiz erişim"})
                return
            mac = norm_mac(str(data.get("mac", "")))
            if len(re.sub(r"[^0-9A-F]", "", mac)) != 12:
                self._json(400, {"error": "Geçerli bir MAC adresi girin (örn: 00:1A:79:11:22:33)."})
                return
            label = str(data.get("label", "")).strip()
            expires_at = str(data.get("expires_at", "")).strip()
            active = 1 if data.get("active", True) else 0
            sources = data.get("sources") or []
            with sqlite3.connect(DB_PATH) as con:
                prev = con.execute("SELECT device_key FROM devices WHERE mac=?", (mac,)).fetchone()
                dkey = (prev[0] if prev and prev[0] else str(data.get("device_key") or "").strip()) or str(100000 + secrets.randbelow(900000))
                con.execute(
                    """INSERT INTO devices(mac, label, active, expires_at, sources_json, updated_at, device_key)
                       VALUES(?, ?, ?, ?, ?, ?, ?)
                       ON CONFLICT(mac) DO UPDATE SET
                         label=excluded.label, active=excluded.active,
                         expires_at=excluded.expires_at, sources_json=excluded.sources_json,
                         updated_at=excluded.updated_at, device_key=excluded.device_key""",
                    (mac, label, active, expires_at, json.dumps(sources, ensure_ascii=False), int(time.time()), dkey),
                )
                con.commit()
            self._json(200, {"ok": True, "mac": mac, "device_key": dkey})
            return

        self._json(404, {"error": "Bulunamadı"})

    def do_DELETE(self):
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path.startswith("/api/admin/device/"):
            if not check_token(self.headers):
                self._json(401, {"error": "Yetkisiz erişim"})
                return
            mac = norm_mac(urllib.parse.unquote(parsed.path[len("/api/admin/device/") :]))
            with sqlite3.connect(DB_PATH) as con:
                con.execute("DELETE FROM devices WHERE mac=?", (mac,))
                con.commit()
            self._json(200, {"ok": True})
            return
        self._json(404, {"error": "Bulunamadı"})


def _udp_discovery_loop():
    """Aynı ağdaki Open IPTV cihazlarının paneli otomatik bulması için UDP 8788 dinleyici."""
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        sock.bind(("", 8788))
        while True:
            data, addr = sock.recvfrom(256)
            if data.strip() == b"OPEN_IPTV_DISCOVER":
                reply = f"OPEN_IPTV_PANEL|http://{get_lan_ip()}:{PORT}".encode("utf-8")
                sock.sendto(reply, addr)
    except Exception:
        pass


def main():
    init_db()
    if HOST == "0.0.0.0":
        threading.Thread(target=_udp_discovery_loop, daemon=True).start()
    lan = get_lan_ip()
    srv = ThreadingHTTPServer((HOST, PORT), Handler)
    print("Zidlas IPTV MAC Admin Paneli calisiyor:")
    print(f"  Dinleme adresi: http://{HOST}:{PORT}")
    if HOST == "0.0.0.0":
        print(f"  Yerel ag (LAN): http://{lan}:{PORT} (UDP 8788 aktif)")
    else:
        print("  Guvenlik modu : Yalnizca yerel erisim (127.0.0.1). LAN acmak icin OPEN_IPTV_PANEL_HOST=0.0.0.0 ayarlayin.")
    if os.environ.get("OPEN_IPTV_NO_BROWSER") != "1":
        try:
            webbrowser.open(f"http://localhost:{PORT}")
        except Exception:
            pass
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
