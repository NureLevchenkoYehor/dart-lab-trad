import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:trad/trad.dart';

/// Writes [content] to a file in a temporary directory that is deleted after
/// the test, and returns the path of the file.
Future<String> _temporaryFile(String content) async {
  final directory = await Directory.systemTemp.createTemp('trad_import_test_');
  addTearDown(() => directory.delete(recursive: true));
  final path = p.join(directory.path, 'tracks.csv');
  await File(path).writeAsString(content);
  return path;
}

void main() {
  group('readTextLines', () {
    test('decodes characters split between chunks of a large file', () async {
      // Each line takes 40 bytes in UTF-8, so the file takes 800 000 bytes.
      // openRead reads it in 64 KiB chunks, and 4 of the 12 boundaries
      // between chunks fall inside a 2- or 3-byte character.
      const line = '乙女の祈り;Я кусаю щоки';
      const lineCount = 20000;
      final path = await _temporaryFile('$line\r\n' * lineCount);

      final lines = await readTextLines(path).toList();

      expect(lines, hasLength(lineCount));
      expect(lines.every((read) => read == line), isTrue);
    });
  });

  group('importTrackCsv', () {
    test('adds valid lines and reports the rejected ones', () async {
      final path = await _temporaryFile('\n${sampleTrackCsvRows.join('\n')}');
      final catalog = Repository<Track>();

      final report = await importTrackCsv(path, catalog);

      expect(report.added, 11);
      expect(report.updated, 0);
      expect(report.rejected.map((rejected) => rejected.line), [6, 8, 11, 12]);
      expect(
        report.rejected.first.reason,
        'Invalid duration milliseconds: "sechs-sieben"',
      );
      expect(catalog.getAll(), validSampleTracks());
    });

    test('replaces a stored track with the same id', () async {
      final path = await _temporaryFile(sampleTrackCsvRows.first);
      final imported = Track.fromCsv(sampleTrackCsvRows.first);
      final catalog = Repository<Track>()
        ..add(Track.withDefault(id: imported.id));

      final report = await importTrackCsv(path, catalog);

      expect((report.added, report.updated), (0, 1));
      expect(catalog.findById(imported.id), imported);
    });

    test('fails when the file does not exist', () async {
      final directory = p.dirname(await _temporaryFile(''));

      await expectLater(
        importTrackCsv(p.join(directory, 'missing.csv'), Repository<Track>()),
        throwsA(isA<FileSystemException>()),
      );
    });
  });
}
