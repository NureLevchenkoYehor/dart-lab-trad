import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:trad/trad.dart';

/// The outcome of one run of the application.
typedef _Run = ({int exitCode, String out, String err});

/// Creates an empty temporary directory that is deleted after the test.
Future<String> _temporaryDirectory() async {
  final directory = await Directory.systemTemp.createTemp('trad_cli_test_');
  addTearDown(() => directory.delete(recursive: true));
  return directory.path;
}

/// Runs the application with [arguments] and captures its output.
Future<_Run> _run(List<String> arguments) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runCli(arguments, out: out, err: err);
  return (exitCode: exitCode, out: out.toString(), err: err.toString());
}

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
  });
}
