import 'dart:isolate';

import 'package:test/test.dart';
import 'package:trad/trad.dart';

/// A play count small enough to keep the tests fast.
const _playCount = 10000;

int _totalPlays(Map<MusicGenre, GenreListening> listening) =>
    listening.values.fold(0, (sum, stats) => sum + stats.plays);

void main() {
  group('simulateListening', () {
    test('gives the same result for the same seed', () {
      final first = simulateListening(_playCount, seed: 7);
      final second = simulateListening(_playCount, seed: 7);

      for (final genre in MusicGenre.values) {
        expect(second[genre], first[genre]);
      }
    });

    test('counts every play exactly once', () {
      final listening = simulateListening(_playCount);

      expect(listening.keys, unorderedEquals(MusicGenre.values));
      expect(_totalPlays(listening), _playCount);
    });

    test('gives the same result inside Isolate.run', () async {
      final inMain = simulateListening(_playCount, seed: 3);
      final inIsolate = await Isolate.run(
        () => simulateListening(_playCount, seed: 3),
      );

      for (final genre in MusicGenre.values) {
        expect(inIsolate[genre], inMain[genre]);
      }
    });
  });

  group('mergeListening', () {
    test('adds up plays and listening time per genre', () {
      final part = {
        MusicGenre.rock: (plays: 2, listeningTime: const Duration(minutes: 5)),
      };

      final merged = mergeListening([part, part]);

      expect(merged[MusicGenre.rock], (
        plays: 4,
        listeningTime: const Duration(minutes: 10),
      ));
      expect(merged[MusicGenre.pop], (plays: 0, listeningTime: Duration.zero));
    });
  });
}
