import 'package:test/test.dart';
import 'package:trad/trad.dart';

Track _track(String id, {String name = 'Bitrate'}) => Track.create(
  id: id,
  trackName: name,
  albumName: 'Forgotten Arcade',
  artists: const ['Frizk'],
  releaseDate: DateTime.utc(2023, 10, 27),
  duration: const Duration(seconds: 88),
);

void main() {
  group('AsyncRepository', () {
    late AsyncRepository<Track> repository;

    setUp(() {
      repository = AsyncRepository<Track>(latency: Duration.zero);
    });

    test('load returns a previously saved entity', () async {
      final track = _track('frizk:bitrate');
      await repository.save(track);

      await expectLater(repository.load('frizk:bitrate'), completion(track));
    });

    test('load completes with null for an unknown id', () async {
      await expectLater(repository.load('missing'), completion(isNull));
    });

    test('loadOrThrow fails with EntityNotFoundException', () async {
      await expectLater(
        repository.loadOrThrow('missing'),
        throwsA(
          isA<EntityNotFoundException>().having((e) => e.id, 'id', 'missing'),
        ),
      );
    });

    test('save replaces an entity with the same id', () async {
      await repository.save(_track('frizk:bitrate'));
      await repository.save(_track('frizk:bitrate', name: 'Bitrate (Remix)'));

      final all = await repository.loadAll();
      expect(all, hasLength(1));
      expect(all.single.trackName, 'Bitrate (Remix)');
    });

    test('loadAll returns entities in insertion order', () async {
      await repository.save(_track('a'));
      await repository.save(_track('b'));
      await repository.save(_track('c'));

      final ids = (await repository.loadAll()).map((t) => t.id);
      expect(ids, ['a', 'b', 'c']);
    });

    test('delete reports whether an entity was removed', () async {
      await repository.save(_track('frizk:bitrate'));

      await expectLater(repository.delete('frizk:bitrate'), completion(isTrue));
      await expectLater(
        repository.delete('frizk:bitrate'),
        completion(isFalse),
      );
      await expectLater(repository.load('frizk:bitrate'), completion(isNull));
    });
  });
}
