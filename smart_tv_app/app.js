/**
 * Zidlas IPTV — Samsung Tizen & LG webOS Smart TV Sürümü
 * 7/24 Global Cloudflare MAC Paneli ile otomatik uzaktan yayın senkronizasyonu.
 * Tam kumanda (D-pad) + LG Magic Remote / fare tıklama desteği.
 */
const DEFAULT_PANEL_URL = "https://open-iptv-mac.nurettinsaldiz.workers.dev";
const BUILTIN_PANEL_URL = "__MAC_PANEL_URL__".startsWith("http") ? "__MAC_PANEL_URL__" : DEFAULT_PANEL_URL;
function getPanelUrl() {
  return (localStorage.getItem("zidlas_panel_url") || BUILTIN_PANEL_URL || DEFAULT_PANEL_URL).replace(/\/+$/, "");
}

const state = {
  mac: "",
  deviceToken: "",
  deviceKey: "",
  pairPin: "",
  lastUpdatedAt: 0,
  tab: "live", // live | movie | series | mac
  zone: "nav", // nav | cat | list | player | drawer | episodes
  navIdx: 0,
  catIdx: 0,
  listIdx: 0,
  drawerIdx: 0,
  epIdx: 0,
  episodes: [],
  epSeriesName: "",
  pageLimit: 200,
  categories: ["Tümü"],
  channels: [],
  movies: [],
  series: [],
  filtered: [],
  filteredTotal: 0,
  activeSource: null,
  hls: null,
  hudTimer: null,
  pairPollTimer: null,
  registerAttempted: false,
  platform: "web", // tizen | webos | web
};

function detectPlatform() {
  try {
    if (window.webapis && webapis.avplay) return "tizen";
    if (window.webOS || window.PalmSystem || /web0s|webos/i.test(navigator.userAgent)) return "webos";
  } catch (_) {}
  return "web";
}

function genDeviceToken() {
  const saved = localStorage.getItem("zidlas_tv_token");
  if (saved && saved.length >= 32) return saved;
  const arr = new Uint8Array(32);
  if (window.crypto && crypto.getRandomValues) crypto.getRandomValues(arr);
  else for (let i = 0; i < 32; i++) arr[i] = Math.floor(Math.random() * 256);
  const tok = [...arr].map((b) => b.toString(16).padStart(2, "0")).join("");
  localStorage.setItem("zidlas_tv_token", tok);
  return tok;
}

function genMac() {
  const saved = localStorage.getItem("zidlas_tv_mac");
  if (saved) return saved;
  try {
    if (window.webapis && webapis.network && webapis.network.getMac) {
      const hw = String(webapis.network.getMac() || "").toUpperCase();
      if (hw.length >= 17) {
        localStorage.setItem("zidlas_tv_mac", hw);
        return hw;
      }
    }
  } catch (_) {}
  const hex = () => Math.floor(Math.random() * 256).toString(16).padStart(2, "0").toUpperCase();
  const m = `00:1A:79:${hex()}:${hex()}:${hex()}`;
  localStorage.setItem("zidlas_tv_mac", m);
  return m;
}

const TV_APP_VERSION = "1.6.11";
const _tvPendingEvents = {};
let _tvLastFlush = 0;

function getTvAnonId() {
  let id = localStorage.getItem("zidlas_tv_anon_id") || "";
  if (id.length >= 16) return id;
  const arr = new Uint8Array(16);
  if (window.crypto && crypto.getRandomValues) crypto.getRandomValues(arr);
  else for (let i = 0; i < 16; i++) arr[i] = Math.floor(Math.random() * 256);
  id = [...arr].map((b) => b.toString(16).padStart(2, "0")).join("");
  localStorage.setItem("zidlas_tv_anon_id", id);
  return id;
}

function trackTvEvent(ev, flushNow = false) {
  if (localStorage.getItem("zidlas_telemetry_off") === "1") return;
  _tvPendingEvents[ev] = (_tvPendingEvents[ev] || 0) + 1;
  const total = Object.values(_tvPendingEvents).reduce((a, b) => a + b, 0);
  const now = Date.now();
  if (!flushNow && total < 5 && now - _tvLastFlush < 600000) return;
  if (!flushNow && now - _tvLastFlush < 20000) return;
  const base = getPanelUrl();
  if (!base) return;
  const snap = { ..._tvPendingEvents };
  Object.keys(snap).forEach((k) => delete _tvPendingEvents[k]);
  _tvLastFlush = now;
  fetch(`${base}/api/telemetry/batch`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      anon_id: getTvAnonId(),
      platform: `smarttv_${state.platform || "web"}`,
      app_version: TV_APP_VERSION,
      has_source: !!state.activeSource,
      events: snap,
    }),
  }).catch(() => {});
}

function setStatus(txt) {
  document.getElementById("statusText").textContent = txt;
}

async function registerDevice() {
  const base = getPanelUrl();
  if (!base) return;
  try {
    const r = await fetch(`${base}/api/device/register`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ mac: state.mac, device_token: state.deviceToken, label: `Smart TV (${state.platform})` }),
    });
    const j = await r.json().catch(() => ({}));
    if (r.ok && j.device_key) {
      state.deviceKey = j.device_key;
      setStatus("Cihaz kaydedildi, yayın bekleniyor…");
    } else if (j.error) {
      setStatus(j.error);
    }
  } catch (_) {
    setStatus("Panel bağlantısı kurulamadı");
  }
}

async function startPairPin() {
  const base = getPanelUrl();
  if (!base) {
    setStatus("Önce MAC panel adresini kaydedin");
    return;
  }
  setStatus("Eşleştirme kodu alınıyor…");
  try {
    const r = await fetch(`${base}/api/pair/start`, {
      method: "POST",
      headers: { "Content-Type": "application/json", "X-Device-Token": state.deviceToken },
      body: JSON.stringify({ mac: state.mac, device_token: state.deviceToken }),
    });
    const j = await r.json().catch(() => ({}));
    if (r.ok && j.pin) {
      state.pairPin = j.pin;
      trackTvEvent("qr_pair");
      setStatus(`Eşleştirme kodu hazır (${j.pin})`);
      refreshView();
      if (state.pairPollTimer) clearInterval(state.pairPollTimer);
      const pairDeadline = Date.now() + 300000;
      state.pairPollTimer = setInterval(() => {
        if (Date.now() > pairDeadline) {
          clearInterval(state.pairPollTimer);
          state.pairPollTimer = null;
          return;
        }
        syncMacPanel();
      }, 10000);
    } else {
      setStatus(j.error || `Kod alınamadı (HTTP ${r.status})`);
    }
  } catch (_) {
    setStatus("Eşleştirme sunucusuna ulaşılamadı");
  }
}

async function syncMacPanel() {
  const base = getPanelUrl();
  if (!base) {
    if (!state.activeSource) setStatus("Panel adresi tanımlı değil — Cihaz MAC Bilgisi'nden ekleyin");
    return;
  }
  try {
    const r = await fetch(`${base}/api/device/${encodeURIComponent(state.mac)}`, {
      headers: { "X-Device-Token": state.deviceToken },
    });
    if (r.status === 404) {
      if (!state.registerAttempted) {
        state.registerAttempted = true;
        await registerDevice();
      }
      if (!state.activeSource) setStatus("Bu MAC için yayın bekleniyor…");
      refreshView();
      return;
    }
    if (!r.ok) {
      if (!state.activeSource) setStatus("Bu MAC için yayın bekleniyor…");
      return;
    }
    const j = await r.json();
    if (j.device_key) state.deviceKey = j.device_key;
    const upd = j.updated_at || 0;
    if (upd && upd === state.lastUpdatedAt && state.activeSource) return;
    const srcs = Array.isArray(j.sources) ? j.sources : [];
    if (!srcs.length) {
      setStatus("Bu MAC'e henüz yayın atanmamış");
      refreshView();
      return;
    }
    state.lastUpdatedAt = upd;
    state.activeSource = srcs[0];
    try {
      localStorage.setItem("zidlas_tv_source", JSON.stringify(srcs[0]));
      localStorage.setItem("zidlas_tv_updated_at", String(upd));
    } catch (_) {}
    if (state.pairPollTimer) {
      clearInterval(state.pairPollTimer);
      state.pairPollTimer = null;
    }
    setStatus(`Yayın yükleniyor (${srcs[0].name || "Liste"})…`);
    await loadSource(srcs[0]);
  } catch (_) {
    if (!state.activeSource) setStatus("Bağlantı bekleniyor…");
  }
}

async function loadSource(src) {
  try {
    if (src.type === "xtream") {
      const base = src.url.replace(/\/+$/, "");
      const api = `${base}/player_api.php?username=${encodeURIComponent(src.user)}&password=${encodeURIComponent(src.pass)}`;
      const [lc, ls] = await Promise.all([
        fetch(`${api}&action=get_live_categories`).then((r) => r.json()).catch(() => []),
        fetch(`${api}&action=get_live_streams`).then((r) => r.json()).catch(() => []),
      ]);
      const catMap = {};
      (Array.isArray(lc) ? lc : []).forEach((c) => (catMap[String(c.category_id)] = c.category_name || ""));
      state.channels = (Array.isArray(ls) ? ls : []).map((x) => ({
        name: x.name || "Kanal",
        group: catMap[String(x.category_id)] || "Genel",
        logo: x.stream_icon || "",
        url: `${base}/live/${encodeURIComponent(src.user)}/${encodeURIComponent(src.pass)}/${x.stream_id}.m3u8`,
      }));
      Promise.all([
        fetch(`${api}&action=get_vod_categories`).then((r) => r.json()).catch(() => []),
        fetch(`${api}&action=get_vod_streams`).then((r) => r.json()).catch(() => []),
      ])
        .then(([vc, list]) => {
          const vMap = {};
          (Array.isArray(vc) ? vc : []).forEach((c) => (vMap[String(c.category_id)] = c.category_name || ""));
          state.movies = (Array.isArray(list) ? list : []).map((m) => ({
            name: m.name || "",
            group: vMap[String(m.category_id)] || "Filmler",
            logo: m.stream_icon || "",
            url: `${base}/movie/${encodeURIComponent(src.user)}/${encodeURIComponent(src.pass)}/${m.stream_id}.${m.container_extension || "mp4"}`,
          }));
          if (state.tab === "movie") refreshView();
        })
        .catch(() => {});
      Promise.all([
        fetch(`${api}&action=get_series_categories`).then((r) => r.json()).catch(() => []),
        fetch(`${api}&action=get_series`).then((r) => r.json()).catch(() => []),
      ])
        .then(([sc, list]) => {
          const sMap = {};
          (Array.isArray(sc) ? sc : []).forEach((c) => (sMap[String(c.category_id)] = c.category_name || ""));
          state.series = (Array.isArray(list) ? list : []).map((sr) => ({
            name: sr.name || "",
            group: sMap[String(sr.category_id)] || "Diziler",
            logo: sr.cover || "",
            seriesId: String(sr.series_id || ""),
            isSeries: true,
            url: "",
          }));
          if (state.tab === "series") refreshView();
        })
        .catch(() => {});
    } else {
      const text = await fetch(src.url).then((r) => r.text());
      parseM3u(text);
    }
    setStatus(`${state.channels.length} canlı kanal hazır`);
    refreshView();
  } catch (_) {
    setStatus("Yayın listesi alınamadı");
  }
}

async function openSeriesItem(item) {
  const src = state.activeSource;
  if (!src || src.type !== "xtream" || !item.seriesId) return;
  setStatus(`${item.name} bölümleri yükleniyor…`);
  try {
    const base = src.url.replace(/\/+$/, "");
    const api = `${base}/player_api.php?username=${encodeURIComponent(src.user)}&password=${encodeURIComponent(src.pass)}`;
    const j = await fetch(`${api}&action=get_series_info&series_id=${encodeURIComponent(item.seriesId)}`).then((r) => r.json());
    const epsObj = j && j.episodes ? j.episodes : {};
    const flat = [];
    Object.keys(epsObj)
      .sort((a, b) => Number(a) - Number(b))
      .forEach((season) => {
        (Array.isArray(epsObj[season]) ? epsObj[season] : []).forEach((e) => {
          const ext = e.container_extension || "mp4";
          flat.push({
            name: `${item.name} · S${season}B${e.episode_num || 1}`,
            label: `Sezon ${season} · Bölüm ${e.episode_num || 1}${e.title ? " — " + e.title : ""}`,
            url: `${base}/series/${encodeURIComponent(src.user)}/${encodeURIComponent(src.pass)}/${e.id}.${ext}`,
          });
        });
      });
    if (!flat.length) {
      setStatus("Bu dizi için bölüm bulunamadı");
      return;
    }
    state.episodes = flat;
    state.epSeriesName = item.name;
    state.epIdx = 0;
    state.zone = "episodes";
    renderEpisodeModal();
    document.getElementById("epModal").classList.add("show");
  } catch (_) {
    setStatus("Dizi bölümleri alınamadı");
  }
}

function renderEpisodeModal() {
  document.getElementById("epTitle").textContent = `${state.epSeriesName} (${state.episodes.length} bölüm)`;
  const listEl = document.getElementById("epList");
  listEl.innerHTML = state.episodes
    .map(
      (ep, i) => `<div class="chan-row ${i === state.epIdx ? "focused" : ""}" role="button" tabindex="0" data-ep-idx="${i}">
        <span style="font-weight:700">${esc(ep.label)}</span>
      </div>`
    )
    .join("");
  listEl.querySelectorAll("[data-ep-idx]").forEach((el) => {
    el.addEventListener("click", () => {
      const idx = Number(el.dataset.epIdx);
      const picked = state.episodes[idx];
      if (!picked) return;
      closeEpisodeModal();
      playItem(picked);
    });
  });
  const f = listEl.querySelector(".focused");
  if (f) f.scrollIntoView({ block: "nearest" });
}

function closeEpisodeModal() {
  document.getElementById("epModal").classList.remove("show");
  if (state.zone === "episodes") state.zone = "list";
}

function parseM3u(text) {
  const chans = [], movies = [];
  let meta = null;
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line) continue;
    if (line.startsWith("#EXTINF")) {
      const grp = (line.match(/group-title="([^"]*)"/i) || [])[1] || "Genel";
      const logo = (line.match(/tvg-logo="([^"]*)"/i) || [])[1] || "";
      const comma = line.lastIndexOf(",");
      const name = (comma >= 0 ? line.slice(comma + 1).trim() : "") || (line.match(/tvg-name="([^"]*)"/i) || [])[1] || "Kanal";
      meta = { name, group: grp, logo };
    } else if (!line.startsWith("#") && meta) {
      const item = { ...meta, url: line };
      if (/\/movie\/|\.(mp4|mkv|avi)(\?|$)/i.test(line)) movies.push(item);
      else chans.push(item);
      meta = null;
    }
  }
  state.channels = chans;
  state.movies = movies;
}

function currentPool() {
  if (state.tab === "movie") return state.movies;
  if (state.tab === "series") return state.series;
  return state.channels;
}

function selectTab(tabName) {
  const tabs = ["live", "movie", "series", "mac"];
  state.tab = tabName;
  state.navIdx = Math.max(0, tabs.indexOf(tabName));
  state.catIdx = 0;
  state.listIdx = 0;
  state.zone = "nav";
  refreshView();
}

function refreshView() {
  const navItems = [...document.querySelectorAll(".nav-item")];
  navItems.forEach((el, i) => {
    el.classList.toggle("active", el.dataset.tab === state.tab);
    el.classList.toggle("focused", state.zone === "nav" && i === state.navIdx);
  });

  const catCol = document.getElementById("catCol");
  const area = document.getElementById("contentArea");
  const title = document.getElementById("mainTitle");

  if (state.tab === "mac") {
    catCol.style.display = "none";
    title.textContent = "Cihaz MAC & Güvenli Aktivasyon";
    const curPanel = getPanelUrl();
    const pairUrl = curPanel ? `${curPanel}/pair?mac=${encodeURIComponent(state.mac)}` : "";
    const pairQr = pairUrl
      ? `https://api.qrserver.com/v1/create-qr-code/?size=160x160&margin=6&data=${encodeURIComponent(pairUrl)}`
      : "";
    const platLabel = state.platform === "tizen" ? "Samsung Tizen" : state.platform === "webos" ? "LG webOS" : "Smart TV / Tarayıcı";
    const freeCountries = [
      ["tr", "Türkiye (TR)"],
      ["de", "Almanya (DE)"],
      ["gb", "İngiltere (UK)"],
      ["us", "ABD (US)"],
      ["fr", "Fransa (FR)"],
      ["es", "İspanya (ES)"],
      ["it", "İtalya (IT)"],
      ["nl", "Hollanda (NL)"],
      ["ru", "Rusya (RU)"],
    ];
    area.innerHTML = `<div class="mac-screen">
      <div style="color:var(--cyan);font-weight:700;font-size:13px;letter-spacing:1px">Zidlas IPTV · ${platLabel.toUpperCase()}</div>
      <div class="mac-big">${state.mac}</div>
      ${state.deviceKey ? `<div style="font-size:19px;color:var(--cyan);font-weight:800;margin-bottom:8px">Cihaz Anahtarı: ${esc(state.deviceKey)}</div>` : ""}
      ${state.pairPin ? `<div style="display:flex;align-items:center;gap:18px;flex-wrap:wrap;margin:12px 0;padding:12px;background:var(--surf);border-radius:12px;border:1px solid var(--cyan)">
        ${pairQr ? `<img src="${pairQr}" alt="QR" width="136" height="136" style="background:#fff;border-radius:8px;padding:4px">` : ""}
        <div>
          <div style="font-size:12.5px;color:var(--muted)">Telefondan QR okutup 6 haneli kodu girin:</div>
          <div style="font-size:26px;color:var(--gold);font-weight:900;letter-spacing:5px;margin:4px 0">${esc(state.pairPin)}</div>
        </div>
      </div>` : ""}
      <p style="color:#C6CCDA;font-size:14px;margin:8px 0">Kendi listenizi QR kodu ile telefonunuzdan gönderin veya ücretsiz yerel kanalları hemen yükleyin.</p>
      <div class="btn-row">
        <button id="genPinBtn" class="btn gold" type="button">QR &amp; Eşleştirme Kodu Üret</button>
        <button id="syncNowBtn" class="btn sec" type="button">Durumu Yenile</button>
      </div>
      <details style="margin-top:14px;color:var(--muted);font-size:13px">
        <summary style="cursor:pointer">Gelişmiş (Özel Sunucu Adresi)</summary>
        <div class="panel-row" style="margin-top:8px">
          <input id="panelUrlInput" class="panel-input" type="url" placeholder="https://..." value="${esc(localStorage.getItem("zidlas_panel_url") || "")}">
          <button id="savePanelBtn" class="btn sec" type="button">Kaydet</button>
        </div>
      </details>
      <div style="margin-top:18px;padding-top:14px;border-top:1px solid var(--line)">
        <div style="font-weight:700;font-size:14px;color:var(--cyan);margin-bottom:8px">Ücretsiz Yerel Kanallar (iptv-org)</div>
        <div class="panel-row" style="margin-top:0">
          <select id="freeCountrySel" class="panel-input" style="min-width:180px">
            ${freeCountries.map(([code, label]) => `<option value="${code}">${esc(label)}</option>`).join("")}
          </select>
          <button id="loadFreeBtn" class="btn" type="button">Ücretsiz Kanalları Yükle</button>
        </div>
      </div>
    </div>`;
    const saveBtn = document.getElementById("savePanelBtn");
    if (saveBtn) {
      saveBtn.addEventListener("click", () => {
        const val = (document.getElementById("panelUrlInput").value || "").trim().replace(/\/+$/, "");
        if (!val) {
          localStorage.removeItem("zidlas_panel_url");
          setStatus("Panel adresi temizlendi");
          return;
        }
        const normalized = /^https?:\/\//i.test(val) ? val : `https://${val}`;
        localStorage.setItem("zidlas_panel_url", normalized);
        setStatus("Panel adresi kaydedildi, bağlanılıyor…");
        syncMacPanel();
      });
    }
    const pinBtn = document.getElementById("genPinBtn");
    if (pinBtn) pinBtn.addEventListener("click", startPairPin);
    const syncBtn = document.getElementById("syncNowBtn");
    if (syncBtn) syncBtn.addEventListener("click", syncMacPanel);
    const freeBtn = document.getElementById("loadFreeBtn");
    if (freeBtn) {
      freeBtn.addEventListener("click", async () => {
        const sel = document.getElementById("freeCountrySel");
        const code = (sel && sel.value) || "tr";
        const url = `https://iptv-org.github.io/iptv/countries/${code}.m3u`;
        state.activeSource = { name: `Ücretsiz (${code.toUpperCase()})`, type: "m3u", url };
        setStatus(`Ücretsiz ${code.toUpperCase()} kanalları yükleniyor…`);
        await loadSource(state.activeSource);
        if (state.channels.length > 0) selectTab("live");
      });
    }
    return;
  }

  catCol.style.display = "block";
  const pool = currentPool();
  const set = new Set(["Tümü"]);
  pool.forEach((x) => { if (x.group) set.add(x.group); });
  state.categories = [...set];
  if (state.catIdx >= state.categories.length) state.catIdx = 0;

  catCol.innerHTML = state.categories
    .map((c, i) => `<div class="cat-item ${i === state.catIdx ? "active" : ""} ${state.zone === "cat" && i === state.catIdx ? "focused" : ""}" role="button" tabindex="0" data-cat-idx="${i}">${esc(c)}</div>`)
    .join("");
  catCol.querySelectorAll("[data-cat-idx]").forEach((el) => {
    el.addEventListener("click", () => {
      state.catIdx = Number(el.dataset.catIdx);
      state.listIdx = 0;
      state.zone = "cat";
      refreshView();
    });
  });

  const activeCat = state.categories[state.catIdx] || "Tümü";
  const fullFiltered = activeCat === "Tümü" ? pool : pool.filter((x) => x.group === activeCat);
  state.filteredTotal = fullFiltered.length;
  state.filtered = fullFiltered.slice(0, state.pageLimit);
  if (state.filtered.length === 0 && state.zone === "list") state.zone = "cat";
  if (state.listIdx >= state.filtered.length) state.listIdx = 0;

  const moreNote = state.filteredTotal > state.filtered.length ? ` (${state.filtered.length}/${state.filteredTotal})` : ` (${state.filteredTotal})`;
  title.textContent = `${state.tab === "movie" ? "Filmler" : state.tab === "series" ? "Diziler" : "Canlı TV"} · ${activeCat}${moreNote}`;
  if (!state.filtered.length) {
    area.innerHTML = `<div style="padding:28px;color:var(--muted);background:var(--panel);border:1px solid var(--line);border-radius:14px">
      <div style="margin-bottom:12px">İçerik bulunamadı. MAC adresiniz: <strong style="color:var(--gold)">${state.mac}</strong></div>
      <div class="btn-row" style="margin-top:0">
        <button class="btn" id="quickFreeTrBtn" type="button">Ücretsiz TR Kanallarını Yükle</button>
        <button class="btn sec" id="goMacSetupBtn" type="button">MAC &amp; QR Ayarlarını Aç</button>
      </div>
    </div>`;
    const freeTrBtn = document.getElementById("quickFreeTrBtn");
    if (freeTrBtn) {
      freeTrBtn.addEventListener("click", async () => {
        state.activeSource = { name: "Ücretsiz (TR)", type: "m3u", url: "https://iptv-org.github.io/iptv/countries/tr.m3u" };
        setStatus("Ücretsiz TR kanalları yükleniyor…");
        await loadSource(state.activeSource);
      });
    }
    const btn = document.getElementById("goMacSetupBtn");
    if (btn) btn.addEventListener("click", () => selectTab("mac"));
    return;
  }

  if (state.tab === "movie" || state.tab === "series") {
    area.innerHTML = `<div class="vod-grid">${state.filtered
      .map(
        (m, i) => `<div class="vod-card ${state.zone === "list" && i === state.listIdx ? "focused" : ""}" role="button" tabindex="0" data-list-idx="${i}">
          <img src="${esc(m.logo)}" onerror="this.style.opacity=0.1">
          <div class="vod-title">${esc(m.name)}</div>
        </div>`
      )
      .join("")}</div>`;
  } else {
    area.innerHTML = state.filtered
      .map(
        (c, i) => `<div class="chan-row ${state.zone === "list" && i === state.listIdx ? "focused" : ""}" role="button" tabindex="0" data-list-idx="${i}">
          <img class="logo" src="${esc(c.logo)}" onerror="this.style.visibility='hidden'">
          <div style="flex:1;overflow:hidden">
            <div style="font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(c.name)}</div>
            <div style="font-size:13px;color:var(--muted)">${esc(c.group)}</div>
          </div>
        </div>`
      )
      .join("");
  }

  area.querySelectorAll("[data-list-idx]").forEach((el) => {
    el.addEventListener("click", () => {
      const idx = Number(el.dataset.listIdx);
      const picked = state.filtered[idx];
      if (!picked) return;
      state.listIdx = idx;
      state.zone = "list";
      if (picked.isSeries) openSeriesItem(picked);
      else playItem(picked);
    });
  });

  const focusedEl = document.querySelector(".focused");
  if (focusedEl) focusedEl.scrollIntoView({ block: "nearest" });
}

function playItem(item) {
  const wrap = document.getElementById("playerWrap");
  const vid = document.getElementById("videoEl");
  const avObj = document.getElementById("avplayObj");
  document.getElementById("playerTitle").textContent = item.name;
  wrap.classList.add("show");
  state.zone = "player";
  bumpHud();

  stopPlayback();
  if (window.webapis && webapis.avplay) {
    vid.style.display = "none";
    avObj.style.display = "block";
    try {
      webapis.avplay.open(item.url);
      webapis.avplay.setDisplayRect(0, 0, 1920, 1080);
      webapis.avplay.prepareAsync(() => webapis.avplay.play(), () => {});
      return;
    } catch (_) {}
  }
  avObj.style.display = "none";
  vid.style.display = "block";
  if (window.Hls && Hls.isSupported() && /\.m3u8/i.test(item.url)) {
    state.hls = new Hls();
    state.hls.loadSource(item.url);
    state.hls.attachMedia(vid);
  } else {
    vid.src = item.url;
  }
  vid.play().catch(() => {});
}

function stopPlayback() {
  if (state.hls) {
    state.hls.destroy();
    state.hls = null;
  }
  try {
    if (window.webapis && webapis.avplay) {
      webapis.avplay.stop();
      webapis.avplay.close();
    }
  } catch (_) {}
  const vid = document.getElementById("videoEl");
  vid.pause();
  vid.removeAttribute("src");
  vid.load();
}

function closePlayer() {
  stopPlayback();
  document.getElementById("quickDrawer").classList.remove("show");
  document.getElementById("playerWrap").classList.remove("show");
  state.zone = state.filtered.length > 0 ? "list" : "cat";
  refreshView();
}

function bumpHud() {
  const hud = document.getElementById("playerHud");
  hud.style.opacity = "1";
  clearTimeout(state.hudTimer);
  state.hudTimer = setTimeout(() => (hud.style.opacity = "0"), 4000);
}

function renderDrawer() {
  const dr = document.getElementById("quickDrawer");
  dr.innerHTML = `<div style="font-weight:800;color:var(--cyan);margin-bottom:10px">Hızlı Kanal Listesi</div>` +
    state.filtered
      .map((c, i) => `<div class="chan-row ${i === state.drawerIdx ? "focused" : ""}" role="button" tabindex="0" data-dr-idx="${i}" style="padding:9px 12px">${esc(c.name)}</div>`)
      .join("");
  dr.querySelectorAll("[data-dr-idx]").forEach((el) => {
    el.addEventListener("click", () => {
      const idx = Number(el.dataset.drIdx);
      if (!state.filtered[idx]) return;
      state.listIdx = idx;
      dr.classList.remove("show");
      playItem(state.filtered[idx]);
    });
  });
  const f = dr.querySelector(".focused");
  if (f) f.scrollIntoView({ block: "nearest" });
}

function esc(s) {
  return String(s || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/"/g, "&quot;");
}

document.addEventListener("keydown", (e) => {
  const activeTag = (document.activeElement && document.activeElement.tagName || "").toLowerCase();
  if (activeTag === "input" || activeTag === "textarea") {
    return;
  }

  const code = e.keyCode;
  const isBack = code === 10009 || code === 461 || code === 27 || code === 8;
  const isUp = code === 38 || code === 427 || code === 33;
  const isDown = code === 40 || code === 428 || code === 34;
  const isLeft = code === 37;
  const isRight = code === 39;
  const isOk = code === 13;

  if (state.zone === "episodes") {
    if (isBack) {
      closeEpisodeModal();
    } else if (isUp) {
      state.epIdx = Math.max(0, state.epIdx - 1);
      renderEpisodeModal();
    } else if (isDown) {
      state.epIdx = Math.min(state.episodes.length - 1, state.epIdx + 1);
      renderEpisodeModal();
    } else if (isOk && state.episodes[state.epIdx]) {
      const picked = state.episodes[state.epIdx];
      closeEpisodeModal();
      playItem(picked);
    }
    e.preventDefault();
    return;
  }

  if (state.zone === "drawer") {
    if (isBack || isRight) {
      document.getElementById("quickDrawer").classList.remove("show");
      state.zone = "player";
    } else if (isUp) {
      state.drawerIdx = Math.max(0, state.drawerIdx - 1);
      renderDrawer();
    } else if (isDown) {
      state.drawerIdx = Math.min(Math.max(0, state.filtered.length - 1), state.drawerIdx + 1);
      renderDrawer();
    } else if (isOk && state.filtered[state.drawerIdx]) {
      state.listIdx = state.drawerIdx;
      document.getElementById("quickDrawer").classList.remove("show");
      playItem(state.filtered[state.listIdx]);
    }
    e.preventDefault();
    return;
  }

  if (state.zone === "player") {
    if (isBack) {
      closePlayer();
    } else if (isLeft && state.filtered.length > 1) {
      state.drawerIdx = state.listIdx;
      state.zone = "drawer";
      document.getElementById("quickDrawer").classList.add("show");
      renderDrawer();
    } else if (isUp && state.filtered.length > 1) {
      state.listIdx = (state.listIdx - 1 + state.filtered.length) % state.filtered.length;
      playItem(state.filtered[state.listIdx]);
    } else if (isDown && state.filtered.length > 1) {
      state.listIdx = (state.listIdx + 1) % state.filtered.length;
      playItem(state.filtered[state.listIdx]);
    } else if (isOk) {
      bumpHud();
    }
    e.preventDefault();
    return;
  }

  if (state.zone === "nav") {
    const tabs = ["live", "movie", "series", "mac"];
    if (isUp) state.navIdx = Math.max(0, state.navIdx - 1);
    else if (isDown) state.navIdx = Math.min(tabs.length - 1, state.navIdx + 1);
    else if (isOk) {
      state.tab = tabs[state.navIdx];
      state.catIdx = 0;
      state.listIdx = 0;
    } else if (isRight && state.tab !== "mac") {
      state.zone = "cat";
    }
  } else if (state.zone === "cat") {
    if (isUp) state.catIdx = Math.max(0, state.catIdx - 1);
    else if (isDown) state.catIdx = Math.min(state.categories.length - 1, state.catIdx + 1);
    else if (isLeft || isBack) state.zone = "nav";
    else if ((isRight || isOk) && state.filtered.length > 0) {
      state.listIdx = 0;
      state.zone = "list";
    }
  } else if (state.zone === "list") {
    const step = state.tab === "live" ? 1 : 5;
    if (isUp) state.listIdx = Math.max(0, state.listIdx - step);
    else if (isDown) {
      if (state.listIdx + step >= state.filtered.length && state.filtered.length < state.filteredTotal) {
        state.pageLimit += 200;
      }
      state.listIdx = Math.min(Math.max(0, state.filteredTotal - 1), state.listIdx + step);
    } else if (isLeft) {
      if (state.tab === "live" || state.listIdx % 5 === 0) state.zone = "cat";
      else state.listIdx = Math.max(0, state.listIdx - 1);
    } else if (isRight && state.tab !== "live") {
      state.listIdx = Math.min(Math.max(0, state.filtered.length - 1), state.listIdx + 1);
    } else if (isBack) {
      state.zone = "cat";
    } else if (isOk && state.filtered[state.listIdx]) {
      const picked = state.filtered[state.listIdx];
      if (picked.isSeries) {
        openSeriesItem(picked);
      } else {
        playItem(picked);
      }
      e.preventDefault();
      return;
    }
  }
  refreshView();
  e.preventDefault();
});

// Fare / LG Magic Remote tıklama bağlama
document.querySelectorAll(".nav-item").forEach((el) => {
  el.addEventListener("click", () => selectTab(el.dataset.tab));
});
const macFoot = document.getElementById("macFootBtn");
if (macFoot) macFoot.addEventListener("click", () => selectTab("mac"));
const epCloseBtn = document.getElementById("epCloseBtn");
if (epCloseBtn) epCloseBtn.addEventListener("click", closeEpisodeModal);

// Başlat
state.platform = detectPlatform();
state.mac = genMac();
state.deviceToken = genDeviceToken();
document.getElementById("sideMac").textContent = state.mac;
try {
  if (window.tizen && tizen.tvinputdevice) {
    ["MediaPlayPause", "ChannelUp", "ChannelDown"].forEach((k) => {
      try { tizen.tvinputdevice.registerKey(k); } catch (_) {}
    });
  }
} catch (_) {}
try {
  const cachedSrc = localStorage.getItem("zidlas_tv_source");
  if (cachedSrc) {
    state.activeSource = JSON.parse(cachedSrc);
    state.lastUpdatedAt = Number(localStorage.getItem("zidlas_tv_updated_at") || "0");
    loadSource(state.activeSource);
  }
} catch (_) {}
refreshView();
trackTvEvent("app_open", true);
syncMacPanel();
