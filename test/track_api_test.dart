import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:trad/trad.dart';

import 'support/failing_output.dart';

/// A track in the format of the API that is not among the sample tracks.
Map<String, Object?> _newTrackJson({String id = 'itunes:1707979081'}) => {
  'id': id,
  'trackName': 'All My Fellas',
  'albumName': 'All My Fellas - Single',
  'artists': ['Frizk'],
  'releaseDate': '2023-09-19T12:00:00.000Z',
  'durationMs': 141335,
  'genre': 'electronic',
};

/// Sends a request with [method] and [path] to [handler].
Future<Response> _send(
  Handler handler,
  String method,
  String path, {
  String? body,
}) async =>
    handler(Request(method, Uri.parse('http://localhost$path'), body: body));

/// Reads the JSON body of [response].
Future<Object?> _jsonBody(Response response) async =>
    jsonDecode(await response.readAsString());

/// Reads the error message of an error [response].
Future<Object?> _errorOf(Response response) async =>
    (await _jsonBody(response) as Map<String, Object?>)['error'];

void main() {
  late Repository<Track> catalog;
  late List<String> log;
  late Handler handler;

  setUp(() {
    catalog = Repository<Track>()..addAll(validSampleTracks());
    log = [];
    handler = TrackApi(catalog).handler(log: log.add);
  });

  group('GET /items', () {
    test('returns every track as JSON in UTF-8', () async {
      final response = await _send(handler, 'GET', '/items');

      expect(response.statusCode, 200);
      expect(response.headers['content-type'], jsonContentType);
      expect(await _jsonBody(response), [
        for (final track in validSampleTracks()) track.toJson(),
      ]);
    });

    test('filters by artist and genre and applies the limit', () async {
      catalog.add(Track.fromJson(_newTrackJson()));

      final byArtist = await _send(handler, 'GET', '/items?artist=FRIZK');
      final byGenre = await _send(
        handler,
        'GET',
        '/items?artist=frizk&genre=electronic',
      );
      final limited = await _send(handler, 'GET', '/items?limit=2');

      expect(await _jsonBody(byArtist), hasLength(4));
      expect(await _jsonBody(byGenre), [_newTrackJson()]);
      expect(await _jsonBody(limited), hasLength(2));
    });

    test('answers 400 to an invalid limit or genre', () async {
      final badLimit = await _send(handler, 'GET', '/items?limit=0');
      final badGenre = await _send(handler, 'GET', '/items?genre=jazz');

      expect(badLimit.statusCode, 400);
      expect(
        await _errorOf(badLimit),
        'Query parameter "limit" must be a positive integer, found "0"',
      );
      expect(badGenre.statusCode, 400);
      expect(await _errorOf(badGenre), 'Unknown genre "jazz"');
    });
  });

  group('GET /items/<id>', () {
    test('decodes the id from the path', () async {
      final response = await _send(
        handler,
        'GET',
        '/items/${Uri.encodeComponent('Forgotten Arcade:Bitrate')}',
      );

      expect(response.statusCode, 200);
      expect(
        await _jsonBody(response),
        catalog.findById('Forgotten Arcade:Bitrate')?.toJson(),
      );
    });

    test('answers 404 to an unknown id', () async {
      final response = await _send(handler, 'GET', '/items/missing');

      expect(response.statusCode, 404);
      expect(response.headers['content-type'], jsonContentType);
      expect(await _errorOf(response), 'No track with id "missing"');
    });
  });

  group('POST /items', () {
    test('adds the track and answers 201 with its location', () async {
      final response = await _send(
        handler,
        'POST',
        '/items',
        body: jsonEncode(_newTrackJson()),
      );

      expect(response.statusCode, 201);
      expect(response.headers['location'], '/items/itunes%3A1707979081');
      expect(await _jsonBody(response), _newTrackJson());
      expect(catalog.findById('itunes:1707979081'), isNotNull);
    });

    test('answers 400 to a body that is not a valid track', () async {
      Future<Object?> errorFor(String body) async {
        final response = await _send(handler, 'POST', '/items', body: body);
        expect(response.statusCode, 400);
        return _errorOf(response);
      }

      expect(
        await errorFor('{"id": '),
        'Invalid track: Unexpected end of input at character 8',
      );
      expect(
        await errorFor('[]'),
        'The body must be a JSON object, found an array',
      );
      expect(
        await errorFor(jsonEncode({..._newTrackJson(), 'durationMs': 'long'})),
        'Invalid track: Field "durationMs" must be of type int, '
        'found a string',
      );
      expect(
        await errorFor(jsonEncode({..._newTrackJson(), 'albumName': ' '})),
        'Invalid track: Album title cannot be empty or contain only '
        'whitespace.',
      );
      expect(catalog.count, validSampleTracks().length);
    });

    test('answers 409 to an id that is already taken', () async {
      final response = await _send(
        handler,
        'POST',
        '/items',
        body: jsonEncode(_newTrackJson(id: 'Forgotten Arcade:Bitrate')),
      );

      expect(response.statusCode, 409);
    });

    test('saves after each change without overlapping saves', () async {
      final events = <String>[];
      var saves = 0;
      final api = TrackApi(
        catalog,
        save: (tracks) async {
          final number = ++saves;
          events.add('start $number (${tracks.length} tracks)');
          await Future<void>.delayed(const Duration(milliseconds: 20));
          events.add('end $number');
        },
      );
      final handler = api.handler(log: (_) {});

      await Future.wait([
        _send(handler, 'POST', '/items', body: jsonEncode(_newTrackJson())),
        _send(
          handler,
          'POST',
          '/items',
          body: jsonEncode(_newTrackJson(id: 'itunes:2')),
        ),
      ]);

      expect(events, [
        'start 1 (12 tracks)',
        'end 1',
        'start 2 (13 tracks)',
        'end 2',
      ]);
    });
  });

  test('lists the routes at the root', () async {
    final response = await _send(handler, 'GET', '/');

    expect(response.statusCode, 200);
    expect(response.headers['content-type'], jsonContentType);
    expect(await _jsonBody(response), {'routes': TrackApi.routes});
  });

  test('answers 404 in JSON to an unknown route', () async {
    final response = await _send(handler, 'DELETE', '/items');

    expect(response.statusCode, 404);
    expect(await _errorOf(response), 'No route for DELETE /items');
  });

  test('logs the method, path and status of each request', () async {
    await _send(handler, 'GET', '/items?limit=1');
    await _send(handler, 'GET', '/items/missing');

    expect(log, [
      matches(RegExp(r'^GET /items\?limit=1 -> 200 \(\d+ ms\)$')),
      matches(RegExp(r'^GET /items/missing -> 404 \(\d+ ms\)$')),
    ]);
  });

  group('serveTrackApi', () {
    test('serves the catalog file over real HTTP', () async {
      final directory = await Directory.systemTemp.createTemp(
        'trad_server_test_',
      );
      addTearDown(() => directory.delete(recursive: true));
      await JsonTrackStore(directory.path).save(validSampleTracks());

      final server = await serveTrackApi(
        dataDirectory: directory.path,
        port: 0,
        log: (_) {},
      );
      addTearDown(() => server.close(force: true));
      final client = http.Client();
      addTearDown(client.close);

      final base = 'http://${server.address.host}:${server.port}';
      final created = await client.post(
        Uri.parse('$base/items'),
        body: jsonEncode(_newTrackJson()),
      );
      final listed = await client.get(Uri.parse('$base/items?artist=frizk'));

      expect(created.statusCode, 201);
      expect(listed.headers['content-type'], jsonContentType);
      expect(jsonDecode(listed.body), hasLength(4));
      expect(await JsonTrackStore(directory.path).load(), hasLength(12));
    });
  });

  group('runServerCli', () {
    test('rejects a port that is not a number', () async {
      final err = StringBuffer();

      final exitCode = await runServerCli(['--port', 'http'], err: err);

      expect(exitCode, exitUsage);
      expect(err.toString(), startsWith('--port must be a number'));
    });

    test('ends quietly when the reader of the usage has gone away', () async {
      final err = StringBuffer();

      final exitCode = await runServerCli(
        ['--help'],
        out: IOSink(FailingOutput(brokenPipe)),
        err: err,
      );

      expect(exitCode, exitBrokenPipe);
      expect(err.toString(), isEmpty);
    });

    test('reports usage that cannot be written', () async {
      final err = StringBuffer();

      final exitCode = await runServerCli(
        ['--help'],
        out: IOSink(FailingOutput(noSpaceLeft)),
        err: err,
      );

      expect(exitCode, exitIoError);
      expect(err.toString(), startsWith('Error: cannot write the output:'));
    });
  });
}
