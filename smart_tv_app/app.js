/**
 * Zıdlas IPTV — Samsung Tizen & LG webOS Smart TV Sürümü
 * 7/24 Global Cloudflare MAC Paneli ile otomatik uzaktan yayın senkronizasyonu.
 */
const MAC_PANEL_URL = "https://open-iptv-mac.nurettinsaldiz.workers.dev";

const state = {
  mac: "",
  lastUpdatedAt: 0,
  tab: "live", // live | movie | series | mac
  zone: "nav", // nav | cat | list | player | drawer
  navIdx: 0,
  catIdx: 0,
  listIdx: 0,
  drawerIdx: 0,
  categories: ["Tümü"],
  channels: [],
  movies: [],
  series: [],
  filtered: [],
  activeSource: null,
  hls: null,
  hudTimer: null,
};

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

function setStatus(txt) {
  document.getElementById("statusText").textContent = txt;
}

async function syncMacPanel() {
  try {
    const r = await fetch(`${MAC_PANEL_URL}/api/device/${encodeURIComponent(state.mac)}`);
    if (!r.ok) {
      if (!state.activeSource) setStatus("Bu MAC için yayın bekleniyor…");
      return;
    }
    const j = await r.json();
    const upd = j.updated_at || 0;
    if (upd && upd === state.lastUpdatedAt && state.activeSource) return;
    const srcs = Array.isArray(j.sources) ? j.sources : [];
    if (!srcs.length) return;
    state.lastUpdatedAt = upd;
    state.activeSource = srcs[0];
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
      // VOD filmler (arka planda)
      fetch(`${api}&action=get_vod_streams`)
        .then((r) => r.json())
        .then((list) => {
          state.movies = (Array.isArray(list) ? list : []).slice(0, 600).map((m) => ({
            name: m.name || "",
            group: "Filmler",
            logo: m.stream_icon || "",
            url: `${base}/movie/${encodeURIComponent(src.user)}/${encodeURIComponent(src.pass)}/${m.stream_id}.${m.container_extension || "mp4"}`,
          }));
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
    title.textContent = "Cihaz MAC Bilgisi";
    area.innerHTML = `<div class="mac-screen">
      <div style="color:var(--cyan);font-weight:700">ZIDLAS IPTV SMART TV</div>
      <div class="mac-big">${state.mac}</div>
      <p style="color:#C6CCDA">Bu MAC adresini yöneticinize iletin. Yayınız tanımlandığında <strong>15 saniye içinde</strong> bu ekrana otomatik olarak yüklenecektir. Herhangi bir şifre veya link girmenize gerek yoktur.</p>
    </div>`;
    return;
  }

  catCol.style.display = "block";
  const pool = currentPool();
  const set = new Set(["Tümü"]);
  pool.forEach((x) => { if (x.group) set.add(x.group); });
  state.categories = [...set];
  if (state.catIdx >= state.categories.length) state.catIdx = 0;

  catCol.innerHTML = state.categories
    .map((c, i) => `<div class="cat-item ${i === state.catIdx ? "active" : ""} ${state.zone === "cat" && i === state.catIdx ? "focused" : ""}">${esc(c)}</div>`)
    .join("");
  const activeCat = state.categories[state.catIdx] || "Tümü";
  state.filtered = activeCat === "Tümü" ? pool.slice(0, 200) : pool.filter((x) => x.group === activeCat).slice(0, 200);
  if (state.listIdx >= state.filtered.length) state.listIdx = 0;

  title.textContent = `${state.tab === "movie" ? "Filmler" : state.tab === "series" ? "Diziler" : "Canlı TV"} · ${activeCat}`;
  if (!state.filtered.length) {
    area.innerHTML = `<div style="padding:40px;color:var(--muted)">İçerik bulunamadı. MAC adresiniz: <strong style="color:var(--gold)">${state.mac}</strong></div>`;
    return;
  }

  if (state.tab === "movie" || state.tab === "series") {
    area.innerHTML = `<div class="vod-grid">${state.filtered
      .map(
        (m, i) => `<div class="vod-card ${state.zone === "list" && i === state.listIdx ? "focused" : ""}">
          <img src="${esc(m.logo)}" onerror="this.style.opacity=0.1">
          <div class="vod-title">${esc(m.name)}</div>
        </div>`
      )
      .join("")}</div>`;
  } else {
    area.innerHTML = state.filtered
      .map(
        (c, i) => `<div class="chan-row ${state.zone === "list" && i === state.listIdx ? "focused" : ""}">
          <img class="logo" src="${esc(c.logo)}" onerror="this.style.visibility='hidden'">
          <div style="flex:1;overflow:hidden">
            <div style="font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(c.name)}</div>
            <div style="font-size:15px;color:var(--muted)">${esc(c.group)}</div>
          </div>
        </div>`
      )
      .join("");
  }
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
  // Samsung Tizen AVPlay desteği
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
  // LG webOS & HTML5 / HLS.js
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
  state.zone = "list";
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
  dr.innerHTML = `<div style="font-weight:800;color:var(--cyan);margin-bottom:12px">Hızlı Kanal Listesi</div>` +
    state.filtered
      .map((c, i) => `<div class="chan-row ${i === state.drawerIdx ? "focused" : ""}" style="padding:10px 14px">${esc(c.name)}</div>`)
      .join("");
  const f = dr.querySelector(".focused");
  if (f) f.scrollIntoView({ block: "nearest" });
}

function esc(s) {
  return String(s || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/"/g, "&quot;");
}

document.addEventListener("keydown", (e) => {
  const code = e.keyCode;
  const isBack = code === 10009 || code === 461 || code === 27 || code === 8;
  const isUp = code === 38 || code === 427 || code === 33;
  const isDown = code === 40 || code === 428 || code === 34;
  const isLeft = code === 37;
  const isRight = code === 39;
  const isOk = code === 13;

  if (state.zone === "drawer") {
    if (isBack || isRight) {
      document.getElementById("quickDrawer").classList.remove("show");
      state.zone = "player";
    } else if (isUp) {
      state.drawerIdx = Math.max(0, state.drawerIdx - 1);
      renderDrawer();
    } else if (isDown) {
      state.drawerIdx = Math.min(state.filtered.length - 1, state.drawerIdx + 1);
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
    else if (isRight || isOk) {
      state.listIdx = 0;
      state.zone = "list";
    }
  } else if (state.zone === "list") {
    const step = state.tab === "live" ? 1 : 5;
    if (isUp) state.listIdx = Math.max(0, state.listIdx - step);
    else if (isDown) state.listIdx = Math.min(state.filtered.length - 1, state.listIdx + step);
    else if (isLeft) {
      if (state.tab === "live" || state.listIdx % 5 === 0) state.zone = "cat";
      else state.listIdx = Math.max(0, state.listIdx - 1);
    } else if (isRight && state.tab !== "live") {
      state.listIdx = Math.min(state.filtered.length - 1, state.listIdx + 1);
    } else if (isBack) {
      state.zone = "cat";
    } else if (isOk && state.filtered[state.listIdx]) {
      playItem(state.filtered[state.listIdx]);
      e.preventDefault();
      return;
    }
  }
  refreshView();
  e.preventDefault();
});

// Başlat
state.mac = genMac();
document.getElementById("sideMac").textContent = state.mac;
try {
  if (window.tizen && tizen.tvinputdevice) {
    ["MediaPlayPause", "ChannelUp", "ChannelDown"].forEach((k) => {
      try { tizen.tvinputdevice.registerKey(k); } catch (_) {}
    });
  }
} catch (_) {}
refreshView();
syncMacPanel();
setInterval(syncMacPanel, 15000);
