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
  .tabs{display:flex;gap:8px;margin-bottom:16px;flex-wrap:wrap}
  .tab-btn{background:var(--surf);color:var(--muted);border:1px solid var(--line);border-radius:999px;padding:8px 16px;font:600 13px inherit;cursor:pointer}
  .tab-btn.active{background:var(--cyan);color:#041418;border-color:var(--cyan)}
  .kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:12px;margin-bottom:18px}
  .kpi{background:var(--surf);border:1px solid var(--line);border-radius:14px;padding:14px}
  .kpi .lbl{font-size:11.5px;color:var(--muted);text-transform:uppercase;letter-spacing:.3px}
  .kpi .val{font-size:24px;font-weight:800;margin-top:4px;color:var(--txt)}
  .kpi .sub{font-size:11.5px;color:var(--cyan);margin-top:2px}
  .bar-wrap{background:rgba(255,255,255,.06);border-radius:999px;height:8px;overflow:hidden;min-width:110px}
  .bar-fill{background:linear-gradient(90deg,var(--cyan),var(--ok));height:100%;border-radius:999px}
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
    <div class="tabs">
      <button class="tab-btn active" id="tabBtnMac" onclick="switchTab('mac')">MAC Yönetimi</button>
      <button class="tab-btn" id="tabBtnStats" onclick="switchTab('stats')">Kullanıcı İstatistikleri</button>
    </div>

    <div id="panelMac">
    <div class="card">
      <div class="row" style="justify-content:space-between;margin-bottom:12px">
        <div>
          <strong style="font-size:16px">MAC Adresine Uzaktan Yayın Gönder</strong>
          <div class="muted">Dünyanın herhangi bir yerindeki Zıdlas IPTV cihazının MAC adresini girip yayın atayın — cihaz açıldığında veya yenilendiğinde otomatik düşer.</div>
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

    <div id="panelStats" class="hidden">
      <div class="card">
        <div class="row" style="justify-content:space-between;margin-bottom:14px">
          <div>
            <strong style="font-size:16px">Anonim Kullanım İstatistikleri (Cloudflare D1)</strong>
            <div class="muted">Kişisel veri veya yayın adresi toplanmaz; yalnızca anonim cihaz aktivitesi ve özellik sayaçları gösterilir.</div>
          </div>
          <button class="sec" onclick="loadStats()">Yenile</button>
        </div>
        <div class="kpis" id="statsKpis"></div>
        <div class="grid2">
          <div class="src-box">
            <strong style="font-size:13.5px;color:var(--cyan)">En Çok Kullanılan Özellikler (Son 30 Gün)</strong>
            <table><thead><tr><th>Özellik</th><th>Kullanım</th><th>Oran</th></tr></thead><tbody id="statsEvents"></tbody></table>
          </div>
          <div class="src-box">
            <strong style="font-size:13.5px;color:var(--cyan)">Platform ve Sürüm Dağılımı</strong>
            <table><thead><tr><th>Platform</th><th>Cihaz</th></tr></thead><tbody id="statsPlatforms"></tbody></table>
            <div style="margin-top:14px"><strong style="font-size:13px;color:var(--gold)">Uygulama Sürümleri</strong></div>
            <table><thead><tr><th>Sürüm</th><th>Cihaz</th></tr></thead><tbody id="statsVersions"></tbody></table>
          </div>
        </div>
        <div class="src-box" style="margin-top:14px">
          <strong style="font-size:13.5px;color:var(--cyan)">Son 14 Günlük Açılış Trendi</strong>
          <table><thead><tr><th>Tarih</th><th>Açılış</th><th>Toplam Etkileşim</th></tr></thead><tbody id="statsTrend"></tbody></table>
        </div>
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

const EVENT_LABELS = {
  app_open: 'Uygulama Açılışı',
  play_live: 'Canlı TV İzleme',
  play_movie: 'Film (VOD) İzleme',
  play_series: 'Dizi İzleme',
  open_epg: 'EPG / Yayın Rehberi',
  open_multiview: 'Çoklu Ekran (Multiview)',
  open_sports: 'Spor / Maç Takibi',
  open_addons: 'Eklentiler (Addons)',
  open_media: 'Yerel Medya / İndirmeler',
  source_xtream: 'Xtream Kaynak Ekleme',
  source_m3u: 'M3U Kaynak Ekleme',
  source_stalker: 'Stalker / MAC Portal Ekleme',
  mac_sync: 'MAC Panel Senkronizasyon',
  qr_pair: 'QR / Bulut Eşleştirme',
};

function switchTab(tab){
  const isStats = tab === 'stats';
  document.getElementById('panelMac').classList.toggle('hidden', isStats);
  document.getElementById('panelStats').classList.toggle('hidden', !isStats);
  document.getElementById('tabBtnMac').classList.toggle('active', !isStats);
  document.getElementById('tabBtnStats').classList.toggle('active', isStats);
  if(isStats) loadStats();
}

async function loadStats(){
  const kpis = document.getElementById('statsKpis');
  kpis.innerHTML = '<div class="muted">Yükleniyor...</div>';
  try {
    const s = await api('/api/admin/stats');
    const sm = s.summary || {};
    const total = sm.total_devices || 0;
    const withSrc = sm.with_source || 0;
    const empty = Math.max(0, total - withSrc);
    const pctSrc = total ? Math.round((withSrc / total) * 100) : 0;
    const pctRet = total ? Math.round(((sm.returning_devices || 0) / total) * 100) : 0;
    kpis.innerHTML = \`
      <div class="kpi"><div class="lbl">Toplam Cihaz</div><div class="val">\${total}</div><div class="sub">Anonim kurulum</div></div>
      <div class="kpi"><div class="lbl">Bugün Aktif (DAU)</div><div class="val">\${sm.dau || 0}</div><div class="sub">Son 24 saat</div></div>
      <div class="kpi"><div class="lbl">7 Gün Aktif (WAU)</div><div class="val">\${sm.wau || 0}</div><div class="sub">Son 7 gün</div></div>
      <div class="kpi"><div class="lbl">30 Gün Aktif (MAU)</div><div class="val">\${sm.mau || 0}</div><div class="sub">Son 30 gün</div></div>
      <div class="kpi"><div class="lbl">Yayın Ekleyen</div><div class="val">\${withSrc}</div><div class="sub">%\${pctSrc} aktif / \${empty} boş</div></div>
      <div class="kpi"><div class="lbl">Geri Dönen</div><div class="val">\${sm.returning_devices || 0}</div><div class="sub">%\${pctRet} (2+ farklı gün)</div></div>
    \`;
    const evs = s.top_events_30d || [];
    const maxEv = evs.length ? Math.max(...evs.map(e => e.total || 0), 1) : 1;
    document.getElementById('statsEvents').innerHTML = evs.length ? evs.map(e => {
      const pct = Math.max(4, Math.round(((e.total || 0) / maxEv) * 100));
      return \`<tr><td>\${esc(EVENT_LABELS[e.event] || e.event)}</td><td><strong>\${e.total}</strong></td><td><div class="bar-wrap"><div class="bar-fill" style="width:\${pct}%"></div></div></td></tr>\`;
    }).join('') : '<tr><td colspan="3" class="muted">Henüz veri yok</td></tr>';

    const plats = s.platforms || [];
    document.getElementById('statsPlatforms').innerHTML = plats.length ? plats.map(p =>
      \`<tr><td>\${esc(p.platform || 'unknown')}</td><td><strong>\${p.cnt}</strong></td></tr>\`
    ).join('') : '<tr><td colspan="2" class="muted">Veri yok</td></tr>';

    const vers = s.versions || [];
    document.getElementById('statsVersions').innerHTML = vers.length ? vers.map(v =>
      \`<tr><td>\${esc(v.app_version || '-')}</td><td><strong>\${v.cnt}</strong></td></tr>\`
    ).join('') : '<tr><td colspan="2" class="muted">Veri yok</td></tr>';

    const trend = s.daily_trend_14d || [];
    document.getElementById('statsTrend').innerHTML = trend.length ? trend.map(t =>
      \`<tr><td>\${esc(t.day)}</td><td><strong>\${t.opens || 0}</strong></td><td>\${t.total || 0}</td></tr>\`
    ).join('') : '<tr><td colspan="3" class="muted">Henüz günlük veri yok</td></tr>';
  } catch(e){
    kpis.innerHTML = '<div style="color:var(--red)">İstatistik alınamadı: ' + esc(e.message) + '</div>';
  }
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

const ALLOWED_EVENTS = new Set([
  "app_open",
  "play_live",
  "play_movie",
  "play_series",
  "open_epg",
  "open_multiview",
  "open_sports",
  "open_addons",
  "open_media",
  "source_xtream",
  "source_m3u",
  "source_stalker",
  "mac_sync",
  "qr_pair",
]);

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname;
    const isDeviceEndpoint =
      path.startsWith("/api/device") ||
      path.startsWith("/api/pair") ||
      path.startsWith("/api/telemetry");
    const cors = isDeviceEndpoint ? DEVICE_CORS : {};

    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: cors });
    }

    const ip = clientIp(request);

    if (request.method === "POST" && path === "/api/telemetry/batch") {
      if (!env.ANALYTICS_DB) return jsonResp({ ok: true, disabled: true }, 200, cors);
      const data = await request.json().catch(() => ({}));
      const anonId = String(data.anon_id || "").replace(/[^a-zA-Z0-9_-]/g, "").slice(0, 64);
      if (anonId.length < 8) return jsonResp({ error: "Geçersiz anon_id" }, 400, cors);
      const platform = String(data.platform || "unknown").toLowerCase().replace(/[^a-z0-9_-]/g, "").slice(0, 24) || "unknown";
      const appVersion = String(data.app_version || "0.0.0").replace(/[^0-9a-zA-Z._+-]/g, "").slice(0, 24) || "0.0.0";
      const hasSource = data.has_source ? 1 : 0;
      const nowSec = Math.floor(Date.now() / 1000);
      const today = new Date().toISOString().slice(0, 10);
      const eventsObj = data.events && typeof data.events === "object" ? data.events : {};
      const openInc = Math.min(50, Math.max(0, Number(eventsObj.app_open) || 0));

      const stmts = [
        env.ANALYTICS_DB.prepare(
          `INSERT INTO devices_stats (anon_id, platform, app_version, has_source, first_seen, last_seen, open_count, active_days, last_day)
           VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?)
           ON CONFLICT(anon_id) DO UPDATE SET
             platform = excluded.platform,
             app_version = excluded.app_version,
             has_source = excluded.has_source,
             last_seen = excluded.last_seen,
             open_count = devices_stats.open_count + ?,
             active_days = devices_stats.active_days + CASE WHEN devices_stats.last_day != excluded.last_day THEN 1 ELSE 0 END,
             last_day = excluded.last_day`
        ).bind(anonId, platform, appVersion, hasSource, nowSec, nowSec, Math.max(1, openInc), today, openInc),
      ];

      for (const [ev, rawCnt] of Object.entries(eventsObj)) {
        if (!ALLOWED_EVENTS.has(ev)) continue;
        const cnt = Math.min(1000, Math.max(0, Math.floor(Number(rawCnt) || 0)));
        if (cnt <= 0) continue;
        stmts.push(
          env.ANALYTICS_DB.prepare(
            `INSERT INTO daily_events (day, event, count) VALUES (?, ?, ?)
             ON CONFLICT(day, event) DO UPDATE SET count = daily_events.count + excluded.count`
          ).bind(today, ev, cnt)
        );
      }

      try {
        await env.ANALYTICS_DB.batch(stmts);
      } catch (_) {
        return jsonResp({ ok: false }, 200, cors);
      }
      return jsonResp({ ok: true }, 200, cors);
    }

    if (request.method === "GET" && path === "/pair") {
      return new Response(PAIR_HTML, { headers: { "Content-Type": "text/html; charset=utf-8" } });
    }

    // Cihaz ilk aktivasyonu: 256-bit device_token + 6 haneli device_key kaydı
    if (request.method === "POST" && path === "/api/device/register") {
      const data = await request.json().catch(() => ({}));
      const mac = normMac(data.mac);
      const token = String(data.device_token || "").trim();
      if (mac.replace(/[^0-9A-F]/g, "").length !== 12 || token.length < 32) {
        return jsonResp({ error: "Geçersiz MAC veya cihaz anahtarı" }, 400, cors);
      }
      const tokenHash = await sha256Hex(token);
      const prevRaw = await env.MAC_KV.get(`dev:${mac}`);
      const nowSec = Math.floor(Date.now() / 1000);
      if (prevRaw) {
        const prev = JSON.parse(prevRaw);
        let dirty = false;
        if (prev.token_hash && !safeEqual(prev.token_hash, tokenHash)) {
          return jsonResp({ error: "Bu MAC başka bir cihaz anahtarıyla kayıtlı." }, 403, cors);
        }
        if (!prev.token_hash) {
          const reqKey = String(data.device_key || request.headers.get("X-Device-Key") || "").trim();
          if (!prev.device_key || !safeEqual(prev.device_key, reqKey)) {
            if (!(await checkRateLimit(env, `regfail:${ip}`, 10, 900))) {
              return jsonResp({ error: "Çok fazla hatalı deneme. Lütfen biraz bekleyin." }, 429, cors);
            }
            return jsonResp({ error: "Ön-tanımlı MAC kaydı için 6 haneli Cihaz Anahtarı (device_key) gerekli." }, 403, cors);
          }
          prev.token_hash = tokenHash;
          dirty = true;
        }
        if (!prev.device_key) {
          const rnd = new Uint32Array(1);
          crypto.getRandomValues(rnd);
          prev.device_key = String(100000 + (rnd[0] % 900000));
          dirty = true;
        }
        if (dirty || nowSec - (prev.last_seen || 0) >= 86400) {
          prev.last_seen = nowSec;
          try {
            await env.MAC_KV.put(`dev:${mac}`, JSON.stringify(prev));
          } catch (_) {
            if (dirty) throw _;
          }
        }
        return jsonResp({ ok: true, mac, device_key: prev.device_key }, 200, cors);
      }
      // Yalnızca admin tarafından önceden tanımlanmış cihazlara veya ALLOW_OPEN_REGISTER="true" ise yeni kayda izin ver.
      if (String(env.ALLOW_OPEN_REGISTER || "").toLowerCase() !== "true") {
        return jsonResp({ error: "Bu MAC henüz admin paneline eklenmemiş." }, 403, cors);
      }
      if (!(await checkRateLimit(env, `reg:${ip}`, 20, 600))) {
        return jsonResp({ error: "Çok fazla istek. Lütfen biraz bekleyin." }, 429, cors);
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
        last_seen: nowSec,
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
      const mac = normMac(decodeURIComponent(path.slice("/api/device/".length)));
      const reqToken = String(request.headers.get("X-Device-Token") || "").trim();
      if (reqToken.length < 32) {
        return jsonResp({ error: "Cihaz doğrulama anahtarı (X-Device-Token) gerekli." }, 401, cors);
      }
      const raw = await env.MAC_KV.get(`dev:${mac}`);
      if (!raw) return jsonResp({ error: "Bu MAC adresine tanımlı yayın bulunamadı." }, 404, cors);
      const dev = JSON.parse(raw);
      const reqHash = await sha256Hex(reqToken);
      let dirty = false;
      if (dev.token_hash && !safeEqual(dev.token_hash, reqHash)) {
        return jsonResp({ error: "Cihaz doğrulama anahtarı geçersiz." }, 401, cors);
      }
      if (!dev.token_hash) {
        const reqKey = String(request.headers.get("X-Device-Key") || "").trim();
        if (!dev.device_key || !safeEqual(dev.device_key, reqKey)) {
          return jsonResp({ error: "Cihaz henüz eşleştirilmemiş. İlk bağlantı için 6 haneli X-Device-Key gerekli." }, 401, cors);
        }
        dev.token_hash = reqHash;
        dirty = true;
      }
      if (!dev.active) return jsonResp({ error: "Bu cihazın aboneliği pasif durumda." }, 403, cors);
      const today = new Date().toISOString().slice(0, 10);
      if (dev.expires_at && dev.expires_at < today) {
        return jsonResp({ error: `Abonelik süresi dolmuş (${dev.expires_at}).` }, 403, cors);
      }
      const nowSec = Math.floor(Date.now() / 1000);
      if (dirty || nowSec - (dev.last_seen || 0) >= 86400) {
        dev.last_seen = nowSec;
        try {
          await env.MAC_KV.put(`dev:${mac}`, JSON.stringify(dev));
        } catch (_) {
          // KV günlük yazma limiti dolu olsa bile okuma yanıtını kesme
        }
      }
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

    if (request.method === "GET" && path === "/api/admin/stats") {
      if (!(await checkAuth(request, env))) return jsonResp({ error: "Yetkisiz erişim" }, 401);
      if (!env.ANALYTICS_DB) return jsonResp({ error: "ANALYTICS_DB tanımlı değil." }, 500);
      const nowSec = Math.floor(Date.now() / 1000);
      const d1 = nowSec - 86400;
      const d7 = nowSec - 7 * 86400;
      const d30 = nowSec - 30 * 86400;
      const day30 = new Date(Date.now() - 30 * 86400 * 1000).toISOString().slice(0, 10);
      const day14 = new Date(Date.now() - 14 * 86400 * 1000).toISOString().slice(0, 10);

      const [summaryRes, eventsRes, platRes, verRes, trendRes] = await env.ANALYTICS_DB.batch([
        env.ANALYTICS_DB.prepare(
          `SELECT
             COUNT(*) AS total_devices,
             SUM(CASE WHEN last_seen >= ? THEN 1 ELSE 0 END) AS dau,
             SUM(CASE WHEN last_seen >= ? THEN 1 ELSE 0 END) AS wau,
             SUM(CASE WHEN last_seen >= ? THEN 1 ELSE 0 END) AS mau,
             SUM(CASE WHEN has_source = 1 THEN 1 ELSE 0 END) AS with_source,
             SUM(CASE WHEN active_days >= 2 THEN 1 ELSE 0 END) AS returning_devices
           FROM devices_stats`
        ).bind(d1, d7, d30),
        env.ANALYTICS_DB.prepare(
          `SELECT event, SUM(count) AS total
           FROM daily_events
           WHERE day >= ?
           GROUP BY event
           ORDER BY total DESC`
        ).bind(day30),
        env.ANALYTICS_DB.prepare(
          `SELECT platform, COUNT(*) AS cnt FROM devices_stats GROUP BY platform ORDER BY cnt DESC`
        ),
        env.ANALYTICS_DB.prepare(
          `SELECT app_version, COUNT(*) AS cnt FROM devices_stats GROUP BY app_version ORDER BY cnt DESC LIMIT 12`
        ),
        env.ANALYTICS_DB.prepare(
          `SELECT day,
             SUM(CASE WHEN event = 'app_open' THEN count ELSE 0 END) AS opens,
             SUM(count) AS total
           FROM daily_events
           WHERE day >= ?
           GROUP BY day
           ORDER BY day DESC`
        ).bind(day14),
      ]);

      return jsonResp({
        summary: (summaryRes.results && summaryRes.results[0]) || {},
        top_events_30d: eventsRes.results || [],
        platforms: platRes.results || [],
        versions: verRes.results || [],
        daily_trend_14d: trendRes.results || [],
      });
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
