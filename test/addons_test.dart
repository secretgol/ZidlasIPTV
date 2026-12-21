import 'package:flutter_test/flutter_test.dart';
import 'package:open_iptv/addons.dart';

void main() {
  test('normalizeManifestUrl handles stremio://, bare domains, and manifest.json', () {
    expect(
      StremioClient.normalizeManifestUrl('stremio://example.com/addon'),
      'https://example.com/addon/manifest.json',
    );
    expect(
      StremioClient.normalizeManifestUrl('example.com/'),
      'https://example.com/manifest.json',
    );
    expect(
      StremioClient.normalizeManifestUrl('https://cdn.example.org/v1/manifest.json'),
      'https://cdn.example.org/v1/manifest.json',
    );
  });

  test('parseRepoPayload supports direct manifest, repo object, list, and IPTV sources', () {
    final direct = StremioClient.parseRepoPayload(
      {
        'id': 'org.demo.addon',
        'name': 'Demo Addon',
        'resources': ['catalog', 'stream'],
      },
      sourceUrl: 'https://demo.example/manifest.json',
    );
    expect(direct.addonManifestUrls, ['https://demo.example/manifest.json']);
    expect(direct.name, 'Demo Addon');

    final repoObj = StremioClient.parseRepoPayload(
      {
        'name': 'Community Repo',
        'addons': [
          'https://a.example/manifest.json',
          {'manifestUrl': 'stremio://b.example/v2'},
        ],
        'sources': [
          {'id': 's1', 'name': 'Open TV', 'type': 'm3u', 'url': 'https://tv.example/list.m3u'},
        ],
      },
      sourceUrl: 'https://repo.example/repo.json',
    );
    expect(repoObj.name, 'Community Repo');
    expect(repoObj.addonManifestUrls, [
      'https://a.example/manifest.json',
      'https://b.example/v2/manifest.json',
    ]);
    expect(repoObj.directSources.length, 1);
    expect(repoObj.directSources.first.name, 'Open TV');

    final repoList = StremioClient.parseRepoPayload(
      ['https://c.example/manifest.json'],
      sourceUrl: 'https://repo.example/list.json',
    );
    expect(repoList.addonManifestUrls, ['https://c.example/manifest.json']);
  });

  test('StremioAddon resource & prefix matching works accurately', () {
    final addon = StremioAddon.fromManifestJson(
      {
        'id': 'org.test.cinemeta',
        'name': 'TestMeta',
        'version': '2.0.1',
        'types': ['movie', 'series'],
        'resources': [
          'catalog',
          {'name': 'stream', 'idPrefixes': ['tt']},
        ],
        'catalogs': [
          {
            'type': 'movie',
            'id': 'top',
            'name': 'Popular',
            'extra': [
              {'name': 'search', 'isRequired': false}
            ],
          }
        ],
      },
      manifestUrl: 'https://meta.example/manifest.json',
    );

    expect(addon.baseUrl, 'https://meta.example');
    expect(addon.catalogs.first.supportsSearch, isTrue);
    expect(addon.supportsStreamFor('movie', 'tt123456'), isTrue);
    expect(addon.supportsStreamFor('movie', 'kitsu:123'), isFalse);
    expect(addon.supportsStreamFor('tv', 'tt123456'), isFalse);
  });

  test('AddonStream parses proxyHeaders and AddonMetaDetail sorts episodes', () {
    final stream = AddonStream.fromJson(
      {
        'name': '1080p',
        'title': 'Direct HLS',
        'url': 'https://cdn.example/video.m3u8',
        'behaviorHints': {
          'proxyHeaders': {
            'request': {'User-Agent': 'CustomUA/1.0'}
          }
        }
      },
      addonName: 'Demo',
    );
    expect(stream.isPlayable, isTrue);
    expect(stream.headers['User-Agent'], 'CustomUA/1.0');
    expect(stream.displayLabel, '1080p — Direct HLS');

    final meta = AddonMetaDetail.fromJson({
      'id': 'tt999',
      'type': 'series',
      'name': 'Sample Series',
      'videos': [
        {'id': 'tt999:2:1', 'title': 'S2E1', 'season': 2, 'episode': 1},
        {'id': 'tt999:1:2', 'title': 'S1E2', 'season': 1, 'episode': 2},
        {'id': 'tt999:1:1', 'title': 'S1E1', 'season': 1, 'episode': 1},
      ],
    });
    expect(meta.videos.map((v) => v.id).toList(), ['tt999:1:1', 'tt999:1:2', 'tt999:2:1']);
  });
}
