import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:trad/trad.dart';

/// A real response of the iTunes Search API to
/// `/search?term=frizk&media=music&entity=song&limit=2`, saved on
/// 2026-12-09.
final _recordedBody = File('test/fixtures/itunes_search_frizk.json')
    .readAsStringSync();

/// Creates a search whose client answers every request with [body] and
/// [statusCode], recording the requests in [requests] if given.
ItunesSearch _searchAnswering(
  String body, {
  int statusCode = 200,
  List<http.Request>? requests,
}) => ItunesSearch(
  MockClient((request) async {
    requests?.add(request);
    return http.Response.bytes(utf8.encode(body), statusCode);
  }),
);

void main() {
  group('ItunesSearch.searchSongs', () {
    test('converts the songs of a recorded response into tracks', () async {
      final songs = await _searchAnswering(_recordedBody)
          .searchSongs('frizk', limit: 2);

      expect(songs, [
        Track(
          'itunes:1707979081',
          'All My Fellas',
          'All My Fellas - Single',
          const ['Frizk'],
          DateTime.utc(2023, 9, 19, 12),
          const Duration(milliseconds: 141335),
          genre: MusicGenre.electronic,
        ),
        Track(
          'itunes:1743981110',
          'not askin 4 much',
          'not askin 4 much - Single',
          const ['Frizk'],
          DateTime.utc(2024, 5, 6, 12),
          const Duration(milliseconds: 133009),
          genre: MusicGenre.electronic,
        ),
      ]);
    });

    test('puts the term and the limit into the query', () async {
      final requests = <http.Request>[];

      await _searchAnswering(
        '{"resultCount": 0, "results": []}',
        requests: requests,
      ).searchSongs('ok go', limit: 3);

      expect(requests.single.method, 'GET');
      expect(requests.single.url.host, 'itunes.apple.com');
      expect(requests.single.url.queryParameters, {
        'term': 'ok go',
        'media': 'music',
        'entity': 'song',
        'limit': '3',
      });
    });

    test('lets a connection failure through as ClientException', () async {
      final search = ItunesSearch(
        MockClient((request) async {
          throw http.ClientException('Connection failed', request.url);
        }),
      );

      await expectLater(
        search.searchSongs('frizk'),
        throwsA(isA<http.ClientException>()),
      );
    });

    test('gives up with a TimeoutException after the timeout', () async {
      final search = ItunesSearch(
        MockClient((request) async {
          await Future<void>.delayed(const Duration(seconds: 1));
          return http.Response('{}', 200);
        }),
        timeout: const Duration(milliseconds: 10),
      );

      await expectLater(
        search.searchSongs('frizk'),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('reports a status outside 2xx as HttpStatusException', () async {
      await expectLater(
        _searchAnswering('', statusCode: 503).searchSongs('frizk'),
        throwsA(
          isA<HttpStatusException>().having(
            (e) => e.statusCode,
            'statusCode',
            503,
          ),
        ),
      );
    });

    test('reports a body that is not JSON as FormatException', () async {
      await expectLater(
        _searchAnswering('<html>Maintenance</html>').searchSongs('frizk'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            startsWith('iTunes sent an invalid response: '),
          ),
        ),
      );
    });

    test('reports a song without a needed field as FormatException', () async {
      final json = jsonDecode(_recordedBody) as Map<String, Object?>;
      final results = json['results'] as List<Object?>;
      (results.first as Map<String, Object?>).remove('trackTimeMillis');

      await expectLater(
        _searchAnswering(jsonEncode(json)).searchSongs('frizk'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'iTunes sent an invalid response: '
                'iTunes result 1: Field "trackTimeMillis" is missing',
          ),
        ),
      );
    });
  });

  group('genreFromItunes', () {
    test('maps iTunes genres to the closest MusicGenre', () {
      expect(genreFromItunes('Dance'), MusicGenre.electronic);
      expect(genreFromItunes('Hard Rock'), MusicGenre.rock);
      expect(genreFromItunes('K-Pop'), MusicGenre.pop);
      expect(genreFromItunes('Video Game'), MusicGenre.soundtrack);
      expect(genreFromItunes('Jazz'), MusicGenre.soundtrack);
      expect(genreFromItunes(null), MusicGenre.soundtrack);
    });
  });
}
