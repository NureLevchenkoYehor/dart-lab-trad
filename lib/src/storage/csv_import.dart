import 'dart:convert';
import 'dart:io';

import 'package:trad/src/models/repository.dart';
import 'package:trad/src/models/track.dart';
import 'package:trad/src/validation.dart';

/// A CSV line that was not imported: its number, counted from 1, and the
/// reason it was rejected.
typedef RejectedLine = ({int line, String reason});

/// The outcome of [importTrackCsv]: how many tracks were [added] to the
/// catalog, how many [updated] a track with the same id, and which lines
/// were [rejected].
typedef CsvImportReport = ({
  int added,
  int updated,
  List<RejectedLine> rejected,
});

/// Reads the text file at [path] line by line.
///
/// [File.openRead] reads the file in chunks, the UTF-8 decoder turns the
/// bytes into text, even when a character is split between two chunks, and
/// [LineSplitter] cuts the text into lines. At any moment about one chunk
/// of the file is in memory, never the whole file. Both `\n` and `\r\n`
/// end a line.
///
/// The stream fails with a [FileSystemException] if the file cannot be read
/// and with a [FormatException] if it is not valid UTF-8.
Stream<String> readTextLines(String path) =>
    File(path)
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter());

/// Imports the tracks of the CSV file at [path] into [catalog].
///
/// Each line holds one track in the format read by [Track.fromCsv]; blank
/// lines are skipped. A line that cannot be parsed or that breaks the rules
/// of [validateTrack] is not imported, but reported with its number. A
/// track whose id is already in [catalog] replaces the stored one.
///
/// The file is read with [readTextLines], so it does not have to fit in
/// memory. Throws a [FileSystemException] if the file cannot be read and a
/// [FormatException] if it is not valid UTF-8.
Future<CsvImportReport> importTrackCsv(
  String path,
  Repository<Track> catalog,
) async {
  var added = 0;
  var updated = 0;
  final rejected = <RejectedLine>[];
  var lineNumber = 0;

  await for (final line in readTextLines(path)) {
    lineNumber++;
    if (line.trim().isEmpty) continue;

    final Track track;
    try {
      track = Track.fromCsv(line);
    } on FormatException catch (e) {
      rejected.add((line: lineNumber, reason: e.message));
      continue;
    }

    final violations = validateTrack(track);
    if (violations.isNotEmpty) {
      rejected.add((line: lineNumber, reason: violations.join(' ')));
      continue;
    }

    if (catalog.findById(track.id) == null) {
      added++;
    } else {
      updated++;
    }
    catalog.add(track);
  }

  return (added: added, updated: updated, rejected: rejected);
}
