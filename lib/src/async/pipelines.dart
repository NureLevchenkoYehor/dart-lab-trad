import 'package:trad/src/async/repository_events.dart';
import 'package:trad/src/models/track.dart';

/// Parses each CSV row from [rows] into a [Track].
///
/// A row that cannot be parsed becomes an error event holding the
/// [FormatException], and the stream carries on with the next row.
Stream<Track> parseTrackRows(Stream<String> rows) => rows.map(Track.fromCsv);

/// Describes the first [limit] tracks added through [events] that last at
/// least [minDuration].
///
/// Updates and removals are skipped. The stream closes, and stops listening
/// to [events], as soon as [limit] descriptions have been emitted.
Stream<String> addedTrackSummaries(
  Stream<RepositoryEvent<Track>> events, {
  required Duration minDuration,
  required int limit,
}) {
  return events
      .where((event) => event is EntityAdded<Track>)
      .cast<EntityAdded<Track>>()
      .map((event) => event.entity)
      .where((track) => track.duration >= minDuration)
      .map((track) => '${track.trackName} (${track.formattedDuration})')
      .take(limit);
}
