import 'dart:math';

import 'package:trad/src/models/genre.dart';

/// The listening statistics of one genre.
typedef GenreListening = ({int plays, Duration listeningTime});

/// The shortest simulated play, in seconds.
const _minPlaySeconds = 30;

/// The upper bound (exclusive) of the extra time added to a simulated play,
/// in seconds.
const _extraPlaySecondsBound = 300;

/// Simulates [playCount] plays of random genres and totals them per genre.
///
/// This is a deliberately heavy synchronous computation: it is used to show
/// the effect of moving work to another isolate. The same [seed] always
/// gives the same result.
Map<MusicGenre, GenreListening> simulateListening(
  int playCount, {
  int seed = 0,
}) {
  final random = Random(seed);
  const genres = MusicGenre.values;
  final plays = List<int>.filled(genres.length, 0);
  final seconds = List<int>.filled(genres.length, 0);

  for (var i = 0; i < playCount; i++) {
    final genreIndex = random.nextInt(genres.length);
    plays[genreIndex]++;
    seconds[genreIndex] +=
        _minPlaySeconds + random.nextInt(_extraPlaySecondsBound);
  }

  return {
    for (final genre in genres)
      genre: (
        plays: plays[genre.index],
        listeningTime: Duration(seconds: seconds[genre.index]),
      ),
  };
}

/// Statistics of a genre that has not been played.
const GenreListening _noListening = (plays: 0, listeningTime: Duration.zero);

/// Adds up per-genre statistics from several [parts], such as the results
/// of [simulateListening] computed in separate isolates.
Map<MusicGenre, GenreListening> mergeListening(
  Iterable<Map<MusicGenre, GenreListening>> parts,
) {
  final totals = {for (final genre in MusicGenre.values) genre: _noListening};
  for (final part in parts) {
    for (final MapEntry(key: genre, value: stats) in part.entries) {
      final total = totals[genre] ?? _noListening;
      totals[genre] = (
        plays: total.plays + stats.plays,
        listeningTime: total.listeningTime + stats.listeningTime,
      );
    }
  }
  return totals;
}
