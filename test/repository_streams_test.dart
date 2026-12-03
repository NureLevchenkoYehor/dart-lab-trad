import 'package:test/test.dart';
import 'package:trad/trad.dart';

Track _track(String id, {Duration duration = const Duration(minutes: 3)}) =>
    Track.create(
      id: id,
      trackName: 'Track $id',
      albumName: 'Forgotten Arcade',
      artists: const ['Frizk'],
      releaseDate: DateTime.utc(2023, 10, 27),
      duration: duration,
    );

void main() {
  group('AsyncRepository.changes', () {
    late AsyncRepository<Track> repository;

    setUp(() {
      repository = AsyncRepository<Track>(latency: Duration.zero);
    });

    test('emits added, updated and removed events in order', () async {
      final events = expectLater(
        repository.changes,
        emitsInOrder([
          isA<EntityAdded<Track>>().having((e) => e.id, 'id', 'a'),
          isA<EntityAdded<Track>>().having((e) => e.id, 'id', 'b'),
          isA<EntityUpdated<Track>>().having((e) => e.id, 'id', 'a'),
          isA<EntityRemoved<Track>>().having((e) => e.id, 'id', 'b'),
          emitsDone,
        ]),
      );

      await repository.save(_track('a'));
      await repository.save(_track('b'));
      await repository.save(_track('a'));
      await repository.delete('b');
      await repository.close();
      await events;
    });

    test('keeps events made before the first listener', () async {
      await repository.save(_track('a'));
      await repository.delete('a');
      final closed = repository.close();

      await expectLater(
        repository.changes,
        emitsInOrder([
          isA<EntityAdded<Track>>(),
          isA<EntityRemoved<Track>>(),
          emitsDone,
        ]),
      );
      await closed;
    });

    test('does not emit an event when deleting a missing entity', () async {
      await repository.delete('missing');
      final closed = repository.close();

      await expectLater(repository.changes, emitsDone);
      await closed;
    });

    test('rejects a second listener', () async {
      final first = repository.changes.listen((_) {});
      addTearDown(first.cancel);

      expect(() => repository.changes.listen((_) {}), throwsStateError);
    });
  });

  group('AsyncRepository.watchAll', () {
    late List<String> log;
    late AsyncRepository<Track> repository;

    setUp(() async {
      log = [];
      repository = AsyncRepository<Track>(
        latency: Duration.zero,
        watchInterval: Duration.zero,
        log: log.add,
      );
      await repository.save(_track('a'));
      await repository.save(_track('b'));
    });

    test('emits stored entities in insertion order and closes', () async {
      await expectLater(
        repository.watchAll().map((track) => track.id),
        emitsInOrder(['a', 'b', emitsDone]),
      );
    });

    test('does not run its body until listened to', () async {
      final stream = repository.watchAll();
      await Future<void>.delayed(Duration.zero);
      expect(log, isEmpty);

      await expectLater(stream, emitsThrough(emitsDone));
      expect(log, ['watchAll: generator body started']);
    });
  });

  group('Stream pipelines', () {
    test('parseTrackRows reports a bad row and continues', () async {
      final rows = Stream.fromIterable([
        '"One","Album","Frizk",2023-09-19,141334',
        '"Two","Album","Frizk",2023-09-19,not-a-number',
        '"Three","Album","Frizk",2023-09-19,88285',
      ]);

      await expectLater(
        parseTrackRows(rows).map((track) => track.trackName),
        emitsInOrder([
          'One',
          emitsError(isA<FormatException>()),
          'Three',
          emitsDone,
        ]),
      );
    });

    test('addedTrackSummaries keeps long additions up to the limit', () async {
      final events = Stream<RepositoryEvent<Track>>.fromIterable([
        EntityAdded(_track('short', duration: const Duration(minutes: 1))),
        EntityAdded(_track('long1', duration: const Duration(minutes: 4))),
        EntityUpdated(_track('long2', duration: const Duration(minutes: 5))),
        const EntityRemoved('long1'),
        EntityAdded(_track('long3', duration: const Duration(minutes: 6))),
        EntityAdded(_track('long4', duration: const Duration(minutes: 7))),
      ]);

      await expectLater(
        addedTrackSummaries(
          events,
          minDuration: const Duration(minutes: 3),
          limit: 2,
        ),
        emitsInOrder(['Track long1 (4:00)', 'Track long3 (6:00)', emitsDone]),
      );
    });
  });
}
