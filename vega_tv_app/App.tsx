import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  ActivityIndicator,
  BackHandler,
  FlatList,
  Image,
  Pressable,
  SafeAreaView,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import {
  KeplerVideoSurfaceView,
  VideoPlayer,
} from '@amazon-devices/react-native-w3cmedia';

const PANEL_URL = 'https://open-iptv-mac.nurettinsaldiz.workers.dev';
const APP_VERSION = '1.6.12';

type TabKey = 'live' | 'movie' | 'series' | 'mac';

interface MediaItem {
  id: string;
  name: string;
  group: string;
  logo: string;
  url: string;
  kind: 'live' | 'movie' | 'series';
  seriesId?: string;
}

interface SourceConfig {
  name?: string;
  type: 'xtream' | 'm3u' | 'stalker';
  url: string;
  user?: string;
  pass?: string;
}

function randomHex(bytes: number): string {
  const chars = '0123456789abcdef';
  let out = '';
  for (let i = 0; i < bytes * 2; i++) {
    out += chars[Math.floor(Math.random() * 16)];
  }
  return out;
}

function makeDeviceMac(): string {
  const h = () => Math.floor(Math.random() * 256).toString(16).padStart(2, '0').toUpperCase();
  return `00:1A:79:${h()}:${h()}:${h()}`;
}

function parseM3u(text: string): MediaItem[] {
  const lines = text.split(/\r?\n/);
  const items: MediaItem[] = [];
  let curName = 'Kanal';
  let curGroup = 'Genel';
  let curLogo = '';

  for (const raw of lines) {
    const line = raw.trim();
    if (!line) continue;
    if (line.startsWith('#EXTINF:')) {
      const logoM = line.match(/tvg-logo="([^"]*)"/i);
      const grpM = line.match(/group-title="([^"]*)"/i);
      const comma = line.lastIndexOf(',');
      curLogo = logoM ? logoM[1] : '';
      curGroup = grpM && grpM[1] ? grpM[1] : 'Genel';
      curName = comma >= 0 ? line.slice(comma + 1).trim() || 'Kanal' : 'Kanal';
    } else if (!line.startsWith('#') && /^https?:\/\//i.test(line)) {
      items.push({
        id: `m3u_${items.length}`,
        name: curName,
        group: curGroup,
        logo: curLogo,
        url: line,
        kind: 'live',
      });
      curName = 'Kanal';
      curGroup = 'Genel';
      curLogo = '';
    }
  }
  return items;
}

export const App: React.FC = () => {
  const [mac] = useState<string>(() => makeDeviceMac());
  const [deviceToken] = useState<string>(() => randomHex(32));
  const [anonId] = useState<string>(() => randomHex(16));
  const [deviceKey, setDeviceKey] = useState<string>('');
  const [pairPin, setPairPin] = useState<string>('');
  const [status, setStatus] = useState<string>('MAC Paneli kontrol ediliyor…');
  const [tab, setTab] = useState<TabKey>('live');
  const [selectedGroup, setSelectedGroup] = useState<string>('Tümü');
  const [channels, setChannels] = useState<MediaItem[]>([]);
  const [movies, setMovies] = useState<MediaItem[]>([]);
  const [series, setSeries] = useState<MediaItem[]>([]);
  const [activeSource, setActiveSource] = useState<SourceConfig | null>(null);
  const [playingItem, setPlayingItem] = useState<MediaItem | null>(null);
  const [buffering, setBuffering] = useState<boolean>(false);
  const [playerError, setPlayerError] = useState<string>('');

  const playerRef = useRef<VideoPlayer | null>(null);
  const pairTimerRef = useRef<ReturnType<typeof setInterval> | null>(null);
  const lastUpdatedRef = useRef<number>(0);

  const trackTelemetry = useCallback(
    (event: string, hasSrc?: boolean) => {
      fetch(`${PANEL_URL}/api/telemetry/batch`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          anon_id: anonId,
          platform: 'vega_os',
          app_version: APP_VERSION,
          has_source: hasSrc ?? !!activeSource,
          events: { [event]: 1 },
        }),
      }).catch(() => {});
    },
    [anonId, activeSource],
  );

  const loadSource = useCallback(async (src: SourceConfig) => {
    setStatus(`Yayın yükleniyor (${src.name || 'Liste'})…`);
    try {
      if (src.type === 'xtream' && src.user && src.pass) {
        const base = src.url.replace(/\/+$/, '');
        const api = `${base}/player_api.php?username=${encodeURIComponent(src.user)}&password=${encodeURIComponent(src.pass)}`;
        const [lcRes, lsRes] = await Promise.all([
          fetch(`${api}&action=get_live_categories`).then((r) => r.json()).catch(() => []),
          fetch(`${api}&action=get_live_streams`).then((r) => r.json()).catch(() => []),
        ]);
        const catMap: Record<string, string> = {};
        if (Array.isArray(lcRes)) {
          for (const c of lcRes) catMap[String(c.category_id)] = c.category_name || 'Genel';
        }
        const liveList: MediaItem[] = (Array.isArray(lsRes) ? lsRes : []).map((x: any, idx: number) => ({
          id: `live_${x.stream_id ?? idx}`,
          name: x.name || 'Kanal',
          group: catMap[String(x.category_id)] || 'Genel',
          logo: x.stream_icon || '',
          url: `${base}/live/${encodeURIComponent(src.user!)}/${encodeURIComponent(src.pass!)}/${x.stream_id}.m3u8`,
          kind: 'live',
        }));
        setChannels(liveList);
        setSelectedGroup('Tümü');
        setStatus(`${liveList.length} canlı kanal yüklendi`);

        // Filmler & Diziler arka planda yüklenir
        Promise.all([
          fetch(`${api}&action=get_vod_streams`).then((r) => r.json()).catch(() => []),
          fetch(`${api}&action=get_series`).then((r) => r.json()).catch(() => []),
        ]).then(([vods, sers]) => {
          if (Array.isArray(vods)) {
            setMovies(
              vods.slice(0, 1500).map((m: any, idx: number) => ({
                id: `vod_${m.stream_id ?? idx}`,
                name: m.name || 'Film',
                group: 'Filmler',
                logo: m.stream_icon || '',
                url: `${base}/movie/${encodeURIComponent(src.user!)}/${encodeURIComponent(src.pass!)}/${m.stream_id}.${m.container_extension || 'mp4'}`,
                kind: 'movie',
              })),
            );
          }
          if (Array.isArray(sers)) {
            setSeries(
              sers.slice(0, 1000).map((s: any, idx: number) => ({
                id: `ser_${s.series_id ?? idx}`,
                name: s.name || 'Dizi',
                group: 'Diziler',
                logo: s.cover || '',
                url: '',
                kind: 'series',
                seriesId: String(s.series_id || ''),
              })),
            );
          }
        });
      } else {
        const res = await fetch(src.url);
        const text = await res.text();
        const parsed = parseM3u(text);
        setChannels(parsed);
        setSelectedGroup('Tümü');
        setStatus(`${parsed.length} kanal yüklendi`);
      }
    } catch {
      setStatus('Yayın listesi yüklenemedi.');
    }
  }, []);

  const syncPanel = useCallback(async () => {
    try {
      const r = await fetch(`${PANEL_URL}/api/device/${encodeURIComponent(mac)}`, {
        headers: { 'X-Device-Token': deviceToken },
      });
      if (!r.ok) {
        if (!activeSource) setStatus('Bu MAC için yayın bekleniyor — MAC & Eşleştir sekmesinden bağlayın.');
        return;
      }
      const j: any = await r.json();
      if (j.device_key) setDeviceKey(String(j.device_key));
      const upd = Number(j.updated_at || 0);
      if (upd > 0 && upd === lastUpdatedRef.current && activeSource) return;
      const srcs = Array.isArray(j.sources) ? j.sources : [];
      if (!srcs.length) {
        setStatus('Bu MAC adresine henüz yayın atanmamış.');
        return;
      }
      lastUpdatedRef.current = upd;
      setActiveSource(srcs[0]);
      if (pairTimerRef.current) {
        clearInterval(pairTimerRef.current);
        pairTimerRef.current = null;
      }
      await loadSource(srcs[0]);
    } catch {
      if (!activeSource) setStatus('Panel bağlantısı bekleniyor…');
    }
  }, [mac, deviceToken, activeSource, loadSource]);

  const startPairing = useCallback(async () => {
    setStatus('6 haneli eşleştirme kodu alınıyor…');
    try {
      const r = await fetch(`${PANEL_URL}/api/pair/start`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'X-Device-Token': deviceToken,
        },
        body: JSON.stringify({ mac, device_token: deviceToken }),
      });
      const j: any = await r.json().catch(() => ({}));
      if (r.ok && j.pin) {
        setPairPin(String(j.pin));
        setStatus(`Eşleştirme kodu hazır: ${j.pin} (5 dk geçerli)`);
        trackTelemetry('qr_pair');
        if (pairTimerRef.current) clearInterval(pairTimerRef.current);
        const deadline = Date.now() + 300000;
        pairTimerRef.current = setInterval(() => {
          if (Date.now() > deadline) {
            if (pairTimerRef.current) clearInterval(pairTimerRef.current);
            pairTimerRef.current = null;
            return;
          }
          syncPanel();
        }, 10000);
      } else {
        setStatus(j.error || `Kod alınamadı (HTTP ${r.status})`);
      }
    } catch {
      setStatus('Eşleştirme sunucusuna ulaşılamadı.');
    }
  }, [mac, deviceToken, syncPanel, trackTelemetry]);

  useEffect(() => {
    trackTelemetry('app_open', false);
    syncPanel();
    return () => {
      if (pairTimerRef.current) clearInterval(pairTimerRef.current);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    const sub = BackHandler.addEventListener('hardwareBackPress', () => {
      if (playingItem) {
        setPlayingItem(null);
        return true;
      }
      return false;
    });
    return () => sub.remove();
  }, [playingItem]);

  // W3C Media VideoPlayer yaşam döngüsü
  useEffect(() => {
    if (!playingItem || !playingItem.url) return;
    let cancelled = false;
    const player = new VideoPlayer();
    playerRef.current = player;
    setBuffering(true);
    setPlayerError('');

    (async () => {
      try {
        await player.initialize();
        if (cancelled) return;
        player.autoplay = true;
        player.src = playingItem.url;
        player.addEventListener('playing', () => !cancelled && setBuffering(false));
        player.addEventListener('waiting', () => !cancelled && setBuffering(true));
        player.addEventListener('error', () => !cancelled && setPlayerError('Yayın açılamadı.'));
        await player.load();
      } catch {
        if (!cancelled) setPlayerError('Oynatıcı başlatılamadı.');
      }
    })();

    return () => {
      cancelled = true;
      try {
        player.pause();
        player.clearSurfaceHandle('');
      } catch {}
      playerRef.current = null;
    };
  }, [playingItem]);

  const handleSurfaceCreated = useCallback(async (handle: string) => {
    const p = playerRef.current;
    if (!p) return;
    try {
      p.setSurfaceHandle(handle);
      await p.play();
    } catch {}
  }, []);

  const handleSurfaceDestroyed = useCallback((handle: string) => {
    try {
      playerRef.current?.clearSurfaceHandle(handle);
    } catch {}
  }, []);

  const currentList = useMemo(() => {
    const base = tab === 'live' ? channels : tab === 'movie' ? movies : series;
    if (selectedGroup === 'Tümü') return base;
    return base.filter((x) => x.group === selectedGroup);
  }, [tab, channels, movies, series, selectedGroup]);

  const groups = useMemo(() => {
    const base = tab === 'live' ? channels : tab === 'movie' ? movies : series;
    const set = new Set<string>(['Tümü']);
    for (const x of base) if (x.group) set.add(x.group);
    return Array.from(set).slice(0, 60);
  }, [tab, channels, movies, series]);

  const openItem = useCallback(
    (item: MediaItem) => {
      if (!item.url) return;
      setPlayingItem(item);
      trackTelemetry(
        item.kind === 'live' ? 'play_live' : item.kind === 'series' ? 'play_series' : 'play_movie',
        true,
      );
    },
    [trackTelemetry],
  );

  if (playingItem) {
    return (
      <View style={styles.playerWrap}>
        <KeplerVideoSurfaceView
          style={styles.surface}
          onSurfaceViewCreated={handleSurfaceCreated}
          onSurfaceViewDestroyed={handleSurfaceDestroyed}
        />
        <View style={styles.playerTop}>
          <Pressable
            onPress={() => setPlayingItem(null)}
            style={({ focused }) => [styles.btn, focused && styles.btnFocused]}
          >
            <Text style={styles.btnText}>← Geri</Text>
          </Pressable>
          <Text style={styles.playerTitle} numberOfLines={1}>
            {playingItem.name}
          </Text>
        </View>
        {buffering && (
          <View style={styles.centerOverlay}>
            <ActivityIndicator size="large" color="#22D3EE" />
            <Text style={styles.mutedText}>Yükleniyor…</Text>
          </View>
        )}
        {!!playerError && (
          <View style={styles.centerOverlay}>
            <Text style={styles.errText}>{playerError}</Text>
          </View>
        )}
      </View>
    );
  }

  return (
    <SafeAreaView style={styles.root}>
      <View style={styles.header}>
        <Text style={styles.brand}>Zıdlas IPTV · Vega OS</Text>
        <Text style={styles.statusText} numberOfLines={1}>
          {status}
        </Text>
      </View>

      <View style={styles.tabs}>
        {(
          [
            ['live', `Canlı TV (${channels.length})`],
            ['movie', `Filmler (${movies.length})`],
            ['series', `Diziler (${series.length})`],
            ['mac', 'MAC & Eşleştir'],
          ] as [TabKey, string][]
        ).map(([k, label]) => (
          <Pressable
            key={k}
            onPress={() => {
              setTab(k);
              setSelectedGroup('Tümü');
            }}
            style={({ focused }) => [
              styles.tabBtn,
              tab === k && styles.tabBtnActive,
              focused && styles.btnFocused,
            ]}
          >
            <Text style={[styles.tabText, tab === k && styles.tabTextActive]}>{label}</Text>
          </Pressable>
        ))}
      </View>

      {tab === 'mac' ? (
        <View style={styles.macBox}>
          <Text style={styles.macTitle}>Uzaktan Yayın Gönder (MAC / PIN)</Text>
          <Text style={styles.macInfo}>Cihaz MAC Adresi: {mac}</Text>
          {!!deviceKey && <Text style={styles.macInfo}>Cihaz Anahtarı: {deviceKey}</Text>}
          {!!pairPin && <Text style={styles.pinText}>6 Haneli Kod: {pairPin}</Text>}
          <Text style={styles.mutedText}>
            Telefonunuzdan {PANEL_URL}/pair?mac={mac} adresini açıp 6 haneli kodu girerek yayın gönderebilirsiniz.
          </Text>
          <View style={styles.macActions}>
            <Pressable
              onPress={startPairing}
              style={({ focused }) => [styles.primaryBtn, focused && styles.btnFocused]}
            >
              <Text style={styles.primaryBtnText}>6 Haneli Eşleştirme Kodu Üret</Text>
            </Pressable>
            <Pressable
              onPress={syncPanel}
              style={({ focused }) => [styles.btn, focused && styles.btnFocused]}
            >
              <Text style={styles.btnText}>Panelden Yenile</Text>
            </Pressable>
          </View>
        </View>
      ) : (
        <View style={styles.body}>
          <View style={styles.catCol}>
            <FlatList
              data={groups}
              keyExtractor={(item) => item}
              renderItem={({ item }) => (
                <Pressable
                  onPress={() => setSelectedGroup(item)}
                  style={({ focused }) => [
                    styles.catItem,
                    selectedGroup === item && styles.catItemActive,
                    focused && styles.btnFocused,
                  ]}
                >
                  <Text style={styles.catText} numberOfLines={1}>
                    {item}
                  </Text>
                </Pressable>
              )}
            />
          </View>
          <View style={styles.listCol}>
            {currentList.length === 0 ? (
              <View style={styles.emptyBox}>
                <Text style={styles.mutedText}>
                  Henüz yayın yok. "MAC & Eşleştir" sekmesinden yayın listesi gönderin.
                </Text>
              </View>
            ) : (
              <FlatList
                data={currentList}
                keyExtractor={(item) => item.id}
                numColumns={3}
                renderItem={({ item }) => (
                  <Pressable
                    onPress={() => openItem(item)}
                    style={({ focused }) => [styles.card, focused && styles.btnFocused]}
                  >
                    {item.logo ? (
                      <Image source={{ uri: item.logo }} style={styles.logo} resizeMode="contain" />
                    ) : (
                      <View style={styles.logoPlaceholder}>
                        <Text style={styles.logoInit}>{item.name.slice(0, 2).toUpperCase()}</Text>
                      </View>
                    )}
                    <Text style={styles.cardTitle} numberOfLines={2}>
                      {item.name}
                    </Text>
                  </Pressable>
                )}
              />
            )}
          </View>
        </View>
      )}
    </SafeAreaView>
  );
};

const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: '#05060B' },
  header: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingHorizontal: 28,
    paddingVertical: 16,
    backgroundColor: '#0C0E16',
    borderBottomWidth: 1,
    borderBottomColor: 'rgba(255,255,255,0.1)',
  },
  brand: { color: '#22D3EE', fontSize: 22, fontWeight: '800' },
  statusText: { color: '#8B93A7', fontSize: 14, maxWidth: '60%' },
  tabs: { flexDirection: 'row', gap: 12, paddingHorizontal: 28, paddingVertical: 12 },
  tabBtn: {
    paddingHorizontal: 18,
    paddingVertical: 10,
    borderRadius: 999,
    backgroundColor: '#141826',
    borderWidth: 2,
    borderColor: 'transparent',
  },
  tabBtnActive: { backgroundColor: '#22D3EE' },
  tabText: { color: '#EDEFF7', fontSize: 15, fontWeight: '700' },
  tabTextActive: { color: '#041418' },
  body: { flex: 1, flexDirection: 'row', paddingHorizontal: 20, gap: 14 },
  catCol: { width: 240, backgroundColor: '#0C0E16', borderRadius: 14, padding: 8 },
  catItem: {
    paddingHorizontal: 12,
    paddingVertical: 10,
    borderRadius: 10,
    marginBottom: 4,
    borderWidth: 2,
    borderColor: 'transparent',
  },
  catItemActive: { backgroundColor: '#1B2236' },
  catText: { color: '#EDEFF7', fontSize: 14, fontWeight: '600' },
  listCol: { flex: 1 },
  card: {
    flex: 1,
    margin: 6,
    padding: 12,
    borderRadius: 12,
    backgroundColor: '#141826',
    alignItems: 'center',
    borderWidth: 2,
    borderColor: 'rgba(255,255,255,0.08)',
  },
  logo: { width: 64, height: 48, marginBottom: 8 },
  logoPlaceholder: {
    width: 64,
    height: 48,
    marginBottom: 8,
    borderRadius: 8,
    backgroundColor: '#1B2236',
    alignItems: 'center',
    justifyContent: 'center',
  },
  logoInit: { color: '#D9BC84', fontSize: 18, fontWeight: '800' },
  cardTitle: { color: '#EDEFF7', fontSize: 13, fontWeight: '600', textAlign: 'center' },
  emptyBox: { flex: 1, alignItems: 'center', justifyContent: 'center', padding: 24 },
  macBox: {
    margin: 28,
    padding: 28,
    borderRadius: 18,
    backgroundColor: '#0C0E16',
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.1)',
    gap: 12,
  },
  macTitle: { color: '#EDEFF7', fontSize: 22, fontWeight: '800' },
  macInfo: { color: '#D9BC84', fontSize: 18, fontWeight: '700' },
  pinText: { color: '#22D3EE', fontSize: 32, fontWeight: '900', letterSpacing: 4 },
  macActions: { flexDirection: 'row', gap: 14, marginTop: 10 },
  primaryBtn: {
    paddingHorizontal: 20,
    paddingVertical: 12,
    borderRadius: 999,
    backgroundColor: '#22D3EE',
    borderWidth: 2,
    borderColor: 'transparent',
  },
  primaryBtnText: { color: '#041418', fontSize: 15, fontWeight: '800' },
  btn: {
    paddingHorizontal: 18,
    paddingVertical: 12,
    borderRadius: 999,
    backgroundColor: '#141826',
    borderWidth: 2,
    borderColor: 'rgba(255,255,255,0.12)',
  },
  btnFocused: { borderColor: '#FFFFFF', transform: [{ scale: 1.03 }] },
  btnText: { color: '#EDEFF7', fontSize: 15, fontWeight: '700' },
  mutedText: { color: '#8B93A7', fontSize: 14 },
  errText: { color: '#EF4444', fontSize: 16, fontWeight: '700' },
  playerWrap: { flex: 1, backgroundColor: '#000000' },
  surface: { flex: 1, width: '100%', height: '100%' },
  playerTop: {
    position: 'absolute',
    top: 20,
    left: 24,
    right: 24,
    flexDirection: 'row',
    alignItems: 'center',
    gap: 16,
  },
  playerTitle: { color: '#FFFFFF', fontSize: 20, fontWeight: '800', flex: 1 },
  centerOverlay: {
    ...StyleSheet.absoluteFillObject,
    alignItems: 'center',
    justifyContent: 'center',
    backgroundColor: 'rgba(0,0,0,0.45)',
    gap: 10,
  },
});

export default App;
