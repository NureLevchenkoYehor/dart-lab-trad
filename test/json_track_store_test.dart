import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:trad/trad.dart';

/// Creates an empty temporary directory that is deleted after the test.
Future<String> _temporaryDirectory() async {
  final directory = await Directory.systemTemp.createTemp('trad_store_test_');
  addTearDown(() => directory.delete(recursive: true));
  return directory.path;
}

void main() {
  group('JsonTrackStore', () {
    test('keeps its file in the given directory', () {
      final store = JsonTrackStore(p.join('data', 'catalog'));

      expect(store.path, p.join('data', 'catalog', 'tracks.json'));
    });

    test('loads an empty list when the file does not exist', () async {
      final store = JsonTrackStore(await _temporaryDirectory());

      expect(await store.load(), isEmpty);
    });

    test('loads the saved tracks in order', () async {
      final store = JsonTrackStore(await _temporaryDirectory());
      final tracks = validSampleTracks();

      await store.save(tracks);

      expect(await store.load(), tracks);
    });

    test('creates a missing directory when saving', () async {
      final directory = p.join(await _temporaryDirectory(), 'nested', 'data');
      final store = JsonTrackStore(directory);

      await store.save(validSampleTracks().take(1));

      expect(File(store.path).existsSync(), isTrue);
    });

    test('reports a file that is not a catalog of tracks', () async {
      final store = JsonTrackStore(await _temporaryDirectory());
      final file = File(store.path);

      Future<void> expectRejected(String content, String message) async {
        await file.writeAsString(content);
        await expectLater(
          store.load(),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(contains(store.path), contains(message)),
            ),
          ),
        );
      }

      await expectRejected('[{"id": ', 'is not valid JSON');
      await expectRejected(
        '{}',
        'must hold an array of tracks, found an object',
      );
      await expectRejected(
        '[{"id": 1}]',
        ': Field "id" must be of type String, found an integer',
      );
    });
  });
}
