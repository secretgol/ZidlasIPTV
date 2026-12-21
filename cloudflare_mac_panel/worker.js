/**
 * Zıdlas IPTV — Cloudflare Workers + KV Global Şifreli MAC Yönetim Paneli
 * 7/24 dünyanın her yerinden cihazlara otomatik MAC yayın gönderimi.
 */

const DEVICE_CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET,POST,OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type,X-Device-Token,X-Device-Key",
  "Vary": "Origin",
};

function normMac(raw) {
  const h = String(raw || "").replace(/[^0-9A-Fa-f]/g, "").toUpperCase();
  if (h.length !== 12) return String(raw || "").trim().toUpperCase();
  return h.match(/.{2}/g).join(":");
}

function jsonResp(obj, status = 200, corsHeaders = {}) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8", ...corsHeaders },
  });
}

function toHex(buf) {
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function randomHex(bytes = 16) {
  const a = new Uint8Array(bytes);
  crypto.getRandomValues(a);
  return toHex(a);
}

function safeEqual(a, b) {
  const s1 = String(a || "");
  const s2 = String(b || "");
  if (s1.length !== s2.length || s1.length === 0) return false;
  let diff = 0;
  for (let i = 0; i < s1.length; i++) {
    diff |= s1.charCodeAt(i) ^ s2.charCodeAt(i);
  }
  return diff === 0;
}

async function sha256Hex(text) {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(String(text || "")));
  return toHex(buf);
}

function clientIp(request) {
  return request.headers.get("CF-Connecting-IP") || request.headers.get("X-Forwarded-For") || "unknown";
}

async function checkRateLimit(env, key, maxAttempts = 5, windowSec = 900) {
  const cur = Number((await env.MAC_KV.get(`rl:${key}`)) || "0");
  if (cur >= maxAttempts) return false;
  await env.MAC_KV.put(`rl:${key}`, String(cur + 1), { expirationTtl: windowSec });
  return true;
}

async function clearRateLimit(env, key) {
  await env.MAC_KV.delete(`rl:${key}`);
}

async function hashPassword(password, salt) {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey("raw", enc.encode(password), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", salt: enc.encode(salt), iterations: 100000, hash: "SHA-256" },
    key,
    256
  );
  return `${salt}$${toHex(bits)}`;
}

async function verifyPassword(password, stored) {
  if (!stored || !stored.includes("$")) return false;
  const [salt] = stored.split("$");
  const calc = await hashPassword(password, salt);
  return safeEqual(calc, stored);
}

async function createSession(env) {
  const tok = randomHex(24);
  await env.MAC_KV.put(`sess:${tok}`, "1", { expirationTtl: 12 * 3600 });
  return tok;
}

async function checkAuth(request, env) {
  const auth = request.headers.get("Authorization") || "";
  if (!auth.startsWith("Bearer ")) return false;
  const tok = auth.slice(7).trim();
  if (!tok) return false;
  const v = await env.MAC_KV.get(`sess:${tok}`);
  return v === "1";
}

const ADMIN_HTML = `<!doctype html>
<html lang="tr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Zıdlas IPTV — Global MAC Yönetim Paneli</title>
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
  input,select{background:var(--surf);color:var(--txt);border:1px solid var(--line);border-radius:10px;padding:9px 12px;font:inherit;outline:none}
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
  <h1>Zıdlas IPTV — Global MAC Yönetim Paneli</h1>
  <span class="pill">Cloudflare 7/24 Aktif</span>
  <span style="flex:1"></span>
  <button class="sec hidden" id="btnLogout" onclick="logout()">Çıkış</button>
</header>

<div class="wrap">
  <div class="card" id="authCard" style="max-width:440px;margin:48px auto">
    <h2 id="authTitle" style="margin-top:0">Admin Girişi</h2>
    <p class="muted" id="authSub">Devam etmek için yönetici şifrenizi girin.</p>
    <div class="row" style="flex-direction:column;align-items:stretch">
      <input type="password" id="authPass" placeholder="Yönetici şifresi" onkeydown="if(event.key==='Enter')doAuth()">
      <button onclick="doAuth()" id="authBtn">Giriş Yap</button>
      <div id="authErr" style="color:var(--red);font-size:12.5px"></div>
    </div>
  </div>

  <div id="appArea" class="hidden">
    <div class="card">
      <div class="row" style="justify-content:space-between;margin-bottom:12px">
        <div>
          <strong style="font-size:16px">MAC Adresine Uzaktan Yayın Gönder</strong>
          <div class="muted">Dünyanın herhangi bir yerindeki Open IPTV cihazının MAC adresini girip yayın atayın — 15 saniye içinde cihaza otomatik düşer.</div>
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
      <div class="row" style="justify-content:space-between;flex-wrap:wrap;gap:8px">
        <strong style="font-size:16px">Kayıtlı Cihazlar (<span id="devCount">0</span>)</strong>
        <div class="row" style="gap:8px;flex-wrap:wrap">
          <label class="row muted" style="gap:5px;font-size:12.5px;cursor:pointer">
            <input type="checkbox" id="hideEmpty" checked onchange="renderList()"> Boşları gizle (0 liste)
          </label>
          <button class="danger" onclick="pruneEmpty()" style="padding:7px 12px;font-size:12.5px">Boşları Temizle</button>
          <input id="searchMac" placeholder="MAC veya isim ara…" oninput="renderList()" style="width:220px">
        </div>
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
let token = localStorage.getItem('oiptv_cf_tok') || '';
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
  hasPass = info.configured;
  if(!hasPass){
    document.getElementById('authTitle').textContent = 'İlk Kurulum: Admin Şifresi Belirle';
    document.getElementById('authSub').textContent = 'Sadece sizin erişebileceğiniz güçlü bir şifre oluşturun (en az 10 karakter).';
    document.getElementById('authBtn').textContent = 'Şifreyi Kaydet ve Başla';
  }
  if(token){
    try { await loadDevices(); showApp(); return; } catch(e){ token=''; localStorage.removeItem('oiptv_cf_tok'); }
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
    localStorage.setItem('oiptv_cf_tok', token);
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
  localStorage.removeItem('oiptv_cf_tok');
  location.reload();
}

function addSourceRow(s={}){
  const div = document.createElement('div');
  div.className = 'src-box';
  const type = s.type || 'xtream';
  div.innerHTML = \`
    <div class="grid2">
      <select class="s-type" onchange="toggleFields(this)">
        <option value="xtream" \${type==='xtream'?'selected':''}>Xtream Codes</option>
        <option value="m3u" \${type==='m3u'?'selected':''}>M3U URL</option>
        <option value="stalker" \${type==='stalker'?'selected':''}>MAC / Stalker Portal</option>
      </select>
      <input class="s-name" placeholder="Liste Adı (örn: VIP IPTV)" value="\${esc(s.name||'')}">
      <input class="s-url" placeholder="Sunucu veya M3U URL" value="\${esc(s.url||'')}">
      <input class="s-epg" placeholder="Ek EPG XMLTV URL (isteğe bağlı)" value="\${esc(s.epgUrl||'')}">
      <input class="s-user" placeholder="Kullanıcı adı / Portal MAC" value="\${esc(s.user||'')}">
      <input class="s-pass" placeholder="Şifre" value="\${esc(s.pass||'')}">
    </div>
    <div style="margin-top:8px;text-align:right"><button class="danger" onclick="this.closest('.src-box').remove()">Satırı Kaldır</button></div>
  \`;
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
    msg.textContent = 'Kaydedildi! Cihaz 15 sn içinde otomatik alacak.';
    setTimeout(()=>msg.textContent='', 4000);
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
  const hideEmpty = !!(document.getElementById('hideEmpty') && document.getElementById('hideEmpty').checked);
  const list = devices.filter(d => {
    if (hideEmpty && (d.sources || []).length === 0) return false;
    return !q || d.mac.toLowerCase().includes(q) || (d.label||'').toLowerCase().includes(q);
  });
  document.getElementById('devCount').textContent = list.length;
  document.getElementById('devRows').innerHTML = list.map(d => {
    const seen = d.last_seen ? new Date(d.last_seen * 1000).toLocaleString('tr-TR') : 'Henüz bağlanmadı';
    return \`<tr>
      <td><strong>\${esc(d.mac)}</strong></td>
      <td>\${esc(d.label || '-')}</td>
      <td>\${(d.sources||[]).length} liste</td>
      <td><span class="tag \${d.active?'ok':'off'}">\${d.active?'Aktif':'Pasif'}</span>\${d.expires_at ? ' <span class="muted">('+esc(d.expires_at)+')</span>' : ''}</td>
      <td class="muted">\${esc(seen)}</td>
      <td class="row">
        <button class="sec" onclick='editDev(\${JSON.stringify(d.mac)})'>Düzenle</button>
        <button class="danger" onclick='delDev(\${JSON.stringify(d.mac)})'>Sil</button>
      </td>
    </tr>\`;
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

async function pruneEmpty(){
  const emptyCount = devices.filter(d => (d.sources || []).length === 0).length;
  if(!emptyCount){ alert('Silinecek boş (0 liste) cihaz yok.'); return; }
  if(!confirm(emptyCount + ' adet boş (0 liste) cihaz kaydı silinsin mi?')) return;
  await api('/api/admin/devices/empty', {method:'DELETE'});
  await loadDevices();
}

boot();
</script>
</body>
</html>`;

const PAIR_HTML = `<!doctype html>
<html lang="tr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Zıdlas IPTV — TV'ye Güvenli Yayın Gönder</title>
<style>
  :root{--bg:#0B0E17;--panel:#131826;--surf:#1B2236;--line:rgba(255,255,255,.11);--acc:#10B981;--gold:#D9BC84;--red:#EF4444;--txt:#F2F4F8;--muted:#8B93A7}
  *{box-sizing:border-box} body{margin:0;background:var(--bg);color:var(--txt);font:15px/1.5 'Segoe UI',system-ui,sans-serif;padding:18px}
  .box{max-width:440px;margin:16px auto;background:var(--panel);border:1px solid var(--line);border-radius:18px;padding:22px}
  h1{margin:0 0 6px;font-size:20px} .muted{color:var(--muted);font-size:13px;margin:0 0 16px}
  .mac{display:inline-block;padding:4px 10px;border-radius:8px;background:var(--surf);color:var(--gold);font-weight:700;font-size:12.5px;margin-bottom:14px}
  label{display:block;font-size:12px;color:var(--muted);margin:10px 0 4px;font-weight:600}
  input,select{width:100%;background:var(--surf);color:var(--txt);border:1px solid var(--line);border-radius:11px;padding:11px 13px;font:inherit;outline:none}
  input:focus,select:focus{border-color:var(--acc)}
  .pin{font-size:26px;font-weight:800;letter-spacing:10px;text-align:center;color:var(--gold)}
  button{width:100%;margin-top:16px;border:0;border-radius:999px;padding:13px;font:700 15px inherit;background:var(--acc);color:#041C13;cursor:pointer}
  .msg{margin-top:12px;font-size:13.5px;font-weight:600;text-align:center}
  .hidden{display:none}
</style>
</head>
<body>
<div class="box">
  <h1>Zıdlas IPTV — TV Eşleştirme</h1>
  <p class="muted">TV ekranında görünen 6 haneli güvenlik kodunu ve yayın bilgilerinizi girin.</p>
  <div class="mac" id="macBadge">MAC: ...</div>
  <label>TV'deki 6 Haneli Doğrulama Kodu</label>
  <input id="pin" class="pin" inputmode="numeric" maxlength="6" placeholder="••••••" autocomplete="off">
  <label>Kaynak Türü</label>
  <select id="type" onchange="toggleType()">
    <option value="m3u">M3U / M3U8 Bağlantısı</option>
    <option value="xtream">Xtream Codes</option>
  </select>
  <label>Playlist Adı</label>
  <input id="name" placeholder="Örn: Benim IPTV Hattım">
  <label id="urlLbl">M3U Bağlantısı (http://...)</label>
  <input id="url" placeholder="http://...">
  <div id="xtBox" class="hidden">
    <label>Kullanıcı Adı</label>
    <input id="user" placeholder="Kullanıcı adı">
    <label>Şifre</label>
    <input id="pass" type="password" placeholder="Şifre">
  </div>
  <button onclick="send()">TV'ye Güvenli Gönder</button>
  <div class="msg" id="msg"></div>
</div>
<script>
const params = new URLSearchParams(location.search);
const mac = (params.get('mac') || '').trim().toUpperCase();
document.getElementById('macBadge').textContent = 'TV MAC: ' + (mac || 'Bilinmiyor');
function toggleType(){
  const t = document.getElementById('type').value;
  document.getElementById('xtBox').classList.toggle('hidden', t !== 'xtream');
  document.getElementById('urlLbl').textContent = t === 'xtream' ? 'Sunucu Adresi (http://host:port)' : 'M3U Bağlantısı (http://...)';
}
async function send(){
  const msg = document.getElementById('msg');
  msg.style.color = '#8B93A7'; msg.textContent = 'Gönderiliyor...';
  try{
    const r = await fetch('/api/pair/submit', {
      method: 'POST',
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({
        mac,
        pin: document.getElementById('pin').value.trim(),
        type: document.getElementById('type').value,
        name: document.getElementById('name').value.trim() || 'Mobil Playlist',
        url: document.getElementById('url').value.trim(),
        user: document.getElementById('user').value.trim(),
        pass: document.getElementById('pass').value.trim()
      })
    });
    const j = await r.json();
    if(!r.ok) throw new Error(j.error || 'Hata oluştu');
    msg.style.color = '#10B981';
    msg.textContent = 'Başarılı! Yayın TV\'nize gönderildi, birkaç saniye içinde otomatik yüklenecektir.';
  }catch(e){
    msg.style.color = '#EF4444';
    msg.textContent = e.message;
  }
}
</script>
</body>
</html>`;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname;
    const isDeviceEndpoint = path.startsWith("/api/device") || path.startsWith("/api/pair");
    const cors = isDeviceEndpoint ? DEVICE_CORS : {};

    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: cors });
    }

    const ip = clientIp(request);

    if (request.method === "GET" && path === "/pair") {
      return new Response(PAIR_HTML, { headers: { "Content-Type": "text/html; charset=utf-8" } });
    }

    // Cihaz ilk aktivasyonu: 256-bit device_token + 6 haneli device_key kaydı
    if (request.method === "POST" && path === "/api/device/register") {
      if (!(await checkRateLimit(env, `reg:${ip}`, 20, 600))) {
        return jsonResp({ error: "Çok fazla istek. Lütfen biraz bekleyin." }, 429, cors);
      }
      const data = await request.json().catch(() => ({}));
      const mac = normMac(data.mac);
      const token = String(data.device_token || "").trim();
      if (mac.replace(/[^0-9A-F]/g, "").length !== 12 || token.length < 32) {
        return jsonResp({ error: "Geçersiz MAC veya cihaz anahtarı" }, 400, cors);
      }
      const tokenHash = await sha256Hex(token);
      const prevRaw = await env.MAC_KV.get(`dev:${mac}`);
      if (prevRaw) {
        const prev = JSON.parse(prevRaw);
        if (prev.token_hash && !safeEqual(prev.token_hash, tokenHash)) {
          return jsonResp({ error: "Bu MAC başka bir cihaz anahtarıyla kayıtlı." }, 403, cors);
        }
        if (!prev.token_hash) {
          const reqKey = String(data.device_key || request.headers.get("X-Device-Key") || "").trim();
          if (!prev.device_key || !safeEqual(prev.device_key, reqKey)) {
            return jsonResp({ error: "Ön-tanımlı MAC kaydı için 6 haneli Cihaz Anahtarı (device_key) gerekli." }, 403, cors);
          }
          prev.token_hash = tokenHash;
        }
        if (!prev.device_key) {
          const rnd = new Uint32Array(1);
          crypto.getRandomValues(rnd);
          prev.device_key = String(100000 + (rnd[0] % 900000));
        }
        prev.last_seen = Math.floor(Date.now() / 1000);
        await env.MAC_KV.put(`dev:${mac}`, JSON.stringify(prev));
        return jsonResp({ ok: true, mac, device_key: prev.device_key }, 200, cors);
      }
      // Yalnızca admin tarafından önceden tanımlanmış cihazlara veya ALLOW_OPEN_REGISTER="true" ise yeni kayda izin ver.
      if (String(env.ALLOW_OPEN_REGISTER || "").toLowerCase() !== "true") {
        return jsonResp({ error: "Bu MAC henüz admin paneline eklenmemiş." }, 403, cors);
      }
      const rnd = new Uint32Array(1);
      crypto.getRandomValues(rnd);
      const deviceKey = String(100000 + (rnd[0] % 900000));
      const dev = {
        mac,
        device_key: deviceKey,
        token_hash: tokenHash,
        label: String(data.label || "Yeni Cihaz").trim(),
        expires_at: "",
        active: true,
        sources: [],
        last_seen: Math.floor(Date.now() / 1000),
        updated_at: 0,
      };
      await env.MAC_KV.put(`dev:${mac}`, JSON.stringify(dev));
      return jsonResp({ ok: true, mac, device_key: deviceKey }, 200, cors);
    }

    if (request.method === "POST" && path === "/api/pair/start") {
      if (!(await checkRateLimit(env, `pstart:${ip}`, 10, 600))) {
        return jsonResp({ error: "Çok fazla eşleştirme isteği. Lütfen bekleyin." }, 429, cors);
      }
      const data = await request.json().catch(() => ({}));
      const mac = normMac(data.mac);
      const token = String(request.headers.get("X-Device-Token") || data.device_token || "").trim();
      if (mac.replace(/[^0-9A-F]/g, "").length !== 12 || token.length < 32) {
        return jsonResp({ error: "Geçersiz MAC adresi veya cihaz anahtarı" }, 400, cors);
      }
      const tokenHash = await sha256Hex(token);
      const prevRaw = await env.MAC_KV.get(`dev:${mac}`);
      if (prevRaw) {
        const prev = JSON.parse(prevRaw);
        if (prev.token_hash && !safeEqual(prev.token_hash, tokenHash)) {
          return jsonResp({ error: "Cihaz doğrulaması başarısız." }, 403, cors);
        }
      }
      const rnd = new Uint32Array(1);
      crypto.getRandomValues(rnd);
      const pin = String(100000 + (rnd[0] % 900000));
      await env.MAC_KV.put(`pair:${mac}`, JSON.stringify({ pin, token_hash: tokenHash }), { expirationTtl: 300 });
      return jsonResp({ pin, expires_in: 300 }, 200, cors);
    }

    if (request.method === "POST" && path === "/api/pair/submit") {
      const data = await request.json().catch(() => ({}));
      const mac = normMac(data.mac);
      const rlKey = `psub:${ip}:${mac}`;
      if (!(await checkRateLimit(env, rlKey, 5, 900))) {
        return jsonResp({ error: "Çok fazla hatalı deneme. 15 dakika sonra tekrar deneyin." }, 429, cors);
      }
      const pin = String(data.pin || "").trim();
      const storedRaw = await env.MAC_KV.get(`pair:${mac}`);
      const stored = storedRaw ? JSON.parse(storedRaw) : null;
      if (!stored || !safeEqual(stored.pin, pin)) {
        return jsonResp({ error: "6 haneli doğrulama kodu hatalı veya süresi dolmuş." }, 403, cors);
      }
      const srcUrl = String(data.url || "").trim();
      if (!srcUrl) return jsonResp({ error: "Lütfen yayın adresini girin." }, 400, cors);
      await clearRateLimit(env, rlKey);
      const type = data.type === "xtream" ? "xtream" : "m3u";
      const prevRaw = await env.MAC_KV.get(`dev:${mac}`);
      const prev = prevRaw ? JSON.parse(prevRaw) : { mac, label: "QR Eşleştirme", active: true, sources: [] };
      prev.token_hash = prev.token_hash || stored.token_hash;
      const newSrc = {
        id: `mac_qr_${Date.now()}`,
        name: String(data.name || "Mobil Playlist").trim(),
        type,
        url: srcUrl,
        user: String(data.user || "").trim(),
        pass: String(data.pass || "").trim(),
        epgUrl: "",
        userAgent: "",
        refreshHours: 12,
        epgOffsetMin: 0,
      };
      const existingSources = Array.isArray(prev.sources) ? prev.sources : [];
      prev.sources = [newSrc, ...existingSources];
      prev.active = true;
      prev.updated_at = Math.floor(Date.now() / 1000);
      await env.MAC_KV.put(`dev:${mac}`, JSON.stringify(prev));
      await env.MAC_KV.delete(`pair:${mac}`);
      return jsonResp({ ok: true }, 200, cors);
    }

    if (request.method === "GET" && (path === "/" || path === "/index.html")) {
      return new Response(ADMIN_HTML, { headers: { "Content-Type": "text/html; charset=utf-8" } });
    }

    if (request.method === "GET" && path === "/api/status") {
      const h = await env.MAC_KV.get("config:admin_hash");
      return jsonResp({ configured: !!h });
    }

    if (request.method === "GET" && path.startsWith("/api/device/")) {
      if (!(await checkRateLimit(env, `dev:${ip}`, 30, 60))) {
        return jsonResp({ error: "Çok fazla istek. Lütfen biraz bekleyin." }, 429, cors);
      }
      const mac = normMac(decodeURIComponent(path.slice("/api/device/".length)));
      const reqToken = String(request.headers.get("X-Device-Token") || "").trim();
      if (reqToken.length < 32) {
        return jsonResp({ error: "Cihaz doğrulama anahtarı (X-Device-Token) gerekli." }, 401, cors);
      }
      const raw = await env.MAC_KV.get(`dev:${mac}`);
      if (!raw) return jsonResp({ error: "Bu MAC adresine tanımlı yayın bulunamadı." }, 404, cors);
      const dev = JSON.parse(raw);
      const reqHash = await sha256Hex(reqToken);
      if (dev.token_hash && !safeEqual(dev.token_hash, reqHash)) {
        return jsonResp({ error: "Cihaz doğrulama anahtarı geçersiz." }, 401, cors);
      }
      if (!dev.token_hash) {
        const reqKey = String(request.headers.get("X-Device-Key") || "").trim();
        if (!dev.device_key || !safeEqual(dev.device_key, reqKey)) {
          return jsonResp({ error: "Cihaz henüz eşleştirilmemiş. İlk bağlantı için 6 haneli X-Device-Key gerekli." }, 401, cors);
        }
        dev.token_hash = reqHash;
      }
      if (!dev.active) return jsonResp({ error: "Bu cihazın aboneliği pasif durumda." }, 403, cors);
      const today = new Date().toISOString().slice(0, 10);
      if (dev.expires_at && dev.expires_at < today) {
        return jsonResp({ error: `Abonelik süresi dolmuş (${dev.expires_at}).` }, 403, cors);
      }
      dev.last_seen = Math.floor(Date.now() / 1000);
      await env.MAC_KV.put(`dev:${mac}`, JSON.stringify(dev));
      return jsonResp({
        mac: dev.mac,
        label: dev.label || "",
        device_key: dev.device_key || "",
        updated_at: dev.updated_at || 0,
        sources: dev.sources || [],
      }, 200, cors);
    }

    if (request.method === "POST" && path === "/api/admin/setup") {
      if (!(await checkRateLimit(env, `setup:${ip}`, 5, 900))) {
        return jsonResp({ error: "Çok fazla kurulum denemesi. 15 dakika bekleyin." }, 429);
      }
      const existing = await env.MAC_KV.get("config:admin_hash");
      if (existing) return jsonResp({ error: "İlk kurulum kilitli." }, 403);
      const data = await request.json().catch(() => ({}));
      if (env.SETUP_SECRET) {
        const providedSecret = String(data.setup_secret || request.headers.get("X-Setup-Secret") || "").trim();
        if (!safeEqual(providedSecret, env.SETUP_SECRET)) {
          return jsonResp({ error: "Kurulum anahtarı (SETUP_SECRET) geçersiz." }, 403);
        }
      }
      const pw = String(data.password || "").trim();
      if (pw.length < 10) return jsonResp({ error: "Şifre en az 10 karakter olmalıdır." }, 400);
      await env.MAC_KV.put("config:admin_hash", await hashPassword(pw, randomHex(16)));
      return jsonResp({ token: await createSession(env) });
    }

    if (request.method === "POST" && path === "/api/admin/login") {
      const rlKey = `login:${ip}`;
      if (!(await checkRateLimit(env, rlKey, 5, 900))) {
        return jsonResp({ error: "Çok fazla hatalı giriş denemesi. 15 dakika bekleyin." }, 429);
      }
      const stored = await env.MAC_KV.get("config:admin_hash");
      const data = await request.json().catch(() => ({}));
      if (!(await verifyPassword(String(data.password || ""), stored))) {
        return jsonResp({ error: "Şifre yanlış." }, 401);
      }
      await clearRateLimit(env, rlKey);
      return jsonResp({ token: await createSession(env) });
    }

    if (request.method === "GET" && path === "/api/admin/devices") {
      if (!(await checkAuth(request, env))) return jsonResp({ error: "Yetkisiz erişim" }, 401);
      const devices = [];
      let cursor = undefined;
      for (;;) {
        const list = await env.MAC_KV.list({ prefix: "dev:", cursor });
        for (const k of list.keys) {
          const v = await env.MAC_KV.get(k.name);
          if (v) {
            const parsed = JSON.parse(v);
            delete parsed.token_hash;
            devices.push(parsed);
          }
        }
        if (list.list_complete || !list.cursor) break;
        cursor = list.cursor;
      }
      devices.sort((a, b) => (b.updated_at || b.last_seen || 0) - (a.updated_at || a.last_seen || 0));
      return jsonResp({ devices });
    }

    if (request.method === "POST" && path === "/api/admin/device") {
      if (!(await checkAuth(request, env))) return jsonResp({ error: "Yetkisiz erişim" }, 401);
      const data = await request.json().catch(() => ({}));
      const mac = normMac(data.mac);
      if (mac.replace(/[^0-9A-F]/g, "").length !== 12) {
        return jsonResp({ error: "Geçerli bir MAC adresi girin (örn: 00:1A:79:11:22:33)." }, 400);
      }
      const prevRaw = await env.MAC_KV.get(`dev:${mac}`);
      const prev = prevRaw ? JSON.parse(prevRaw) : {};
      let dKey = prev.device_key || String(data.device_key || "").trim();
      if (!dKey) {
        const rnd = new Uint32Array(1);
        crypto.getRandomValues(rnd);
        dKey = String(100000 + (rnd[0] % 900000));
      }
      const dev = {
        mac,
        device_key: dKey,
        token_hash: prev.token_hash || "",
        label: String(data.label || "").trim(),
        expires_at: String(data.expires_at || "").trim(),
        active: data.active !== false,
        sources: Array.isArray(data.sources) ? data.sources : [],
        last_seen: prev.last_seen || 0,
        updated_at: Math.floor(Date.now() / 1000),
      };
      await env.MAC_KV.put(`dev:${mac}`, JSON.stringify(dev));
      return jsonResp({ ok: true, mac, device_key: dKey });
    }

    if (request.method === "DELETE" && path === "/api/admin/devices/empty") {
      if (!(await checkAuth(request, env))) return jsonResp({ error: "Yetkisiz erişim" }, 401);
      const list = await env.MAC_KV.list({ prefix: "dev:" });
      let deleted = 0;
      for (const k of list.keys) {
        const raw = await env.MAC_KV.get(k.name);
        if (!raw) continue;
        try {
          const parsed = JSON.parse(raw);
          if (!Array.isArray(parsed.sources) || parsed.sources.length === 0) {
            await env.MAC_KV.delete(k.name);
            deleted++;
          }
        } catch (_) {}
      }
      return jsonResp({ ok: true, deleted });
    }

    if (request.method === "DELETE" && path.startsWith("/api/admin/device/")) {
      if (!(await checkAuth(request, env))) return jsonResp({ error: "Yetkisiz erişim" }, 401);
      const mac = normMac(decodeURIComponent(path.slice("/api/admin/device/".length)));
      await env.MAC_KV.delete(`dev:${mac}`);
      return jsonResp({ ok: true });
    }

    return jsonResp({ error: "Bulunamadı" }, 404);
  },
};
