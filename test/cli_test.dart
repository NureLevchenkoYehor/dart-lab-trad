import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:trad/trad.dart';

import 'support/failing_output.dart';

/// The outcome of one run of the application.
typedef _Run = ({int exitCode, String out, String err});

/// Creates an empty temporary directory that is deleted after the test.
Future<String> _temporaryDirectory() async {
  final directory = await Directory.systemTemp.createTemp('trad_cli_test_');
  addTearDown(() => directory.delete(recursive: true));
  return directory.path;
}

/// A client that passes requests to [_inner] and records whether it was
/// closed.
class _SpyClient extends http.BaseClient {
  _SpyClient(this._inner);

  final http.Client _inner;

  /// Whether [close] was called.
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _inner.send(request);

  @override
  void close() {
    closed = true;
    _inner.close();
  }
}

/// Runs the application with [arguments] and captures its output.
///
/// Network requests go to [client], which fails the test if none is given.
Future<_Run> _run(List<String> arguments, {http.Client? client}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runCli(
    arguments,
    out: out,
    err: err,
    createHttpClient: () =>
        client ??
        MockClient((request) async => fail('Unexpected request to $request')),
  );
  return (exitCode: exitCode, out: out.toString(), err: err.toString());
}

/// A client that answers every request with [body] and [statusCode].
http.Client _answering(String body, {int statusCode = 200}) => MockClient(
  (request) async => http.Response.bytes(utf8.encode(body), statusCode),
);

/// The recorded iTunes response with two songs by Frizk.
final _recordedSearch = File('test/fixtures/itunes_search_frizk.json')
    .readAsStringSync();

/// Creates a catalog directory with the sample tracks imported into it.
Future<String> _catalogWithSamples() async {
  final data = await _temporaryDirectory();
  final csv = p.join(data, 'tracks.csv');
  await File(csv).writeAsString(sampleTrackCsvRows.join('\n'));
  await _run(['--data', data, 'import', csv]);
  return data;
}

void main() {
  group('runCli', () {
    test('prints usage for --help', () async {
      final run = await _run(['--help']);

      expect(run.exitCode, exitSuccess);
      expect(run.out, contains('Usage: trad <command> [arguments]'));
      expect(run.out, contains('import'));
      expect(run.out, contains('--data=<directory>'));
      expect(run.err, isEmpty);
    });

    test('reports an unknown command on stderr', () async {
      final run = await _run(['lsit']);

      expect(run.exitCode, exitUsage);
      expect(run.err, startsWith('Could not find a command named "lsit".'));
      expect(run.out, isEmpty);
    });

    test('imports a CSV file and summarizes the result', () async {
      final data = await _temporaryDirectory();
      final csv = p.join(data, 'tracks.csv');
      await File(csv).writeAsString(sampleTrackCsvRows.join('\n'));

      final run = await _run(['--data', data, 'import', csv]);

      expect(run.exitCode, exitSuccess);
      expect(run.out, startsWith('Added 11, updated 0, rejected 4 lines.'));
      expect(await JsonTrackStore(data).load(), validSampleTracks());
    });

    test('explains rejected lines on stderr with --verbose', () async {
      final data = await _temporaryDirectory();
      final csv = p.join(data, 'tracks.csv');
      await File(csv).writeAsString(sampleTrackCsvRows.join('\n'));

      final run = await _run(['--data', data, '--verbose', 'import', csv]);

      expect(
        run.err,
        contains('Line 5 rejected: Invalid duration milliseconds'),
      );
      expect(run.out, isNot(contains('--verbose')));
    });

    test('lists tracks filtered by artist up to the limit', () async {
      final data = await _catalogWithSamples();

      final run = await _run([
        '--data',
        data,
        'list',
        '--artist',
        'FRIZK',
        '--limit',
        '2',
      ]);

      expect(run.exitCode, exitSuccess);
      expect(run.out.trim().split('\n'), [
        'ALL MY FELLAS — Frizk (ALL MY FELLAS, 2023) 2:21',
        'Bitrate — Frizk (Forgotten Arcade, 2023) 1:28',
      ]);
    });

    test('rejects a limit that is not a positive integer', () async {
      final run = await _run(['list', '--limit', 'ten']);

      expect(run.exitCode, exitUsage);
      expect(run.err, startsWith('--limit must be a positive integer'));
    });

    test('requires exactly one file for import', () async {
      final run = await _run(['import']);

      expect(run.exitCode, exitUsage);
      expect(run.err, startsWith('Expected exactly one CSV file, got 0.'));
    });

    test('reports a file that cannot be read', () async {
      final data = await _temporaryDirectory();
      final missing = p.join(data, 'missing.csv');

      final run = await _run(['--data', data, 'import', missing]);

      expect(run.exitCode, exitIoError);
      expect(run.err, startsWith('Error: Cannot open file: $missing'));
    });

    test('reports a corrupt catalog file', () async {
      final data = await _temporaryDirectory();
      await File(JsonTrackStore(data).path).writeAsString('[1, 2');

      final run = await _run(['--data', data, 'list']);

      expect(run.exitCode, exitDataError);
      expect(run.err, contains('is not valid JSON'));
    });

    test('ends quietly when the reader of the output has gone away', () async {
      final data = await _catalogWithSamples();
      final err = StringBuffer();

      final exitCode = await runCli(
        ['--data', data, 'list'],
        out: IOSink(FailingOutput(brokenPipe)),
        err: err,
      );

      expect(exitCode, exitBrokenPipe);
      expect(err.toString(), isEmpty);
    });

    test('survives an error output that cannot be written', () async {
      final data = await _temporaryDirectory();

      final exitCode = await runCli(
        ['--data', data, 'import', p.join(data, 'missing.csv')],
        out: StringBuffer(),
        err: IOSink(FailingOutput(brokenPipe)),
      );

      expect(exitCode, exitIoError);
    });

    test('reports output that cannot be written', () async {
      final data = await _catalogWithSamples();
      final err = StringBuffer();

      final exitCode = await runCli(
        ['--data', data, 'list'],
        out: IOSink(FailingOutput(noSpaceLeft)),
        err: err,
      );

      expect(exitCode, exitIoError);
      expect(
        err.toString(),
        'Error: cannot write the output: '
        'writeFrom failed (No space left on device)\n',
      );
    });

    test('closes an output sink after writing all of the output', () async {
      final data = await _catalogWithSamples();
      final file = File(p.join(data, 'list.txt'));

      final exitCode = await runCli([
        '--data',
        data,
        'list',
      ], out: file.openWrite());

      expect(exitCode, exitSuccess);
      expect(
        await file.readAsString(),
        (await _run(['--data', data, 'list'])).out,
      );
    });
  });

  group('runCli search', () {
    test('prints the songs found', () async {
      final run = await _run([
        'search',
        'frizk',
      ], client: _answering(_recordedSearch));

      expect(run.exitCode, exitSuccess);
      expect(run.out.trim().split('\n'), [
        'All My Fellas — Frizk (All My Fellas - Single, 2023) 2:21',
        'not askin 4 much — Frizk (not askin 4 much - Single, 2024) 2:13',
      ]);
    });

    test('adds the songs found to the catalog with --save', () async {
      final data = await _catalogWithSamples();

      final run = await _run([
        '--data',
        data,
        'search',
        '--save',
        'frizk',
      ], client: _answering(_recordedSearch));

      expect(run.out, contains('Saved 2 songs.'));
      final ids = (await JsonTrackStore(data).load()).map((track) => track.id);
      expect(ids, hasLength(13));
      expect(ids, containsAll(['itunes:1707979081', 'itunes:1743981110']));
    });

    test('saves the songs found even if the output is cut short', () async {
      final data = await _catalogWithSamples();
      final err = StringBuffer();

      final exitCode = await runCli(
        ['--data', data, 'search', '--save', 'frizk'],
        out: IOSink(FailingOutput(brokenPipe)),
        err: err,
        createHttpClient: () => _answering(_recordedSearch),
      );

      expect(exitCode, exitBrokenPipe);
      expect(err.toString(), isEmpty);
      final ids = (await JsonTrackStore(data).load()).map((track) => track.id);
      expect(ids, hasLength(13));
    });

    test('reports a connection failure and closes the client', () async {
      final client = _SpyClient(
        MockClient(
          (request) async =>
              throw http.ClientException('Connection failed', request.url),
        ),
      );

      final run = await _run(['search', 'frizk'], client: client);

      expect(run.exitCode, exitUnavailable);
      expect(
        run.err,
        'Error: cannot reach itunes.apple.com: Connection failed\n',
      );
      expect(client.closed, isTrue);
    });

    test('reports an error status', () async {
      final run = await _run([
        'search',
        'frizk',
      ], client: _answering('', statusCode: 503));

      expect(run.exitCode, exitUnavailable);
      expect(run.err, 'Error: itunes.apple.com answered with status 503\n');
    });

    test('reports an invalid response body', () async {
      final run = await _run([
        'search',
        'frizk',
      ], client: _answering('<html>Maintenance</html>'));

      expect(run.exitCode, exitDataError);
      expect(run.err, startsWith('Error: iTunes sent an invalid response: '));
    });
  });
}
