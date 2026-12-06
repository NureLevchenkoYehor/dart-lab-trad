import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:trad/src/json_fields.dart';
import 'package:trad/src/models/track.dart';

/// The name of the file in which a [JsonTrackStore] keeps its tracks.
const trackStoreFileName = 'tracks.json';

/// Keeps a catalog of tracks in a JSON file.
///
/// The file holds a JSON array with one object per track in the format of
/// [Track.toJson]. It is indented, so it can be read and edited by hand.
class JsonTrackStore {
  /// Creates a store that keeps its file, named [trackStoreFileName], in
  /// [directory].
  JsonTrackStore(String directory)
    : path = p.join(directory, trackStoreFileName);

  /// The encoder that writes the file with two-space indentation.
  static const _encoder = JsonEncoder.withIndent('  ');

  /// The path of the JSON file.
  final String path;

  /// Reads the stored tracks in the order they were saved.
  ///
  /// Returns an empty list if the file does not exist yet. Throws a
  /// [FormatException] if the file is not valid JSON or is not an array of
  /// tracks, and a [FileSystemException] if it cannot be read.
  Future<List<Track>> load() async {
    final file = File(path);
    if (!await file.exists()) {
      return [];
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(await file.readAsString());
    } on FormatException catch (e) {
      throw FormatException(
        '$path is not valid JSON: ${e.message}',
        e.source,
        e.offset,
      );
    }

    if (decoded is! List<Object?>) {
      throw FormatException(
        '$path must hold an array of tracks, '
        'found ${describeJsonValue(decoded)}',
      );
    }
    return [
      for (final (index, entry) in decoded.indexed) _trackAt(index, entry),
    ];
  }

  /// Writes [tracks] to the file, replacing what it held before.
  ///
  /// Creates the directory if it does not exist. Throws a
  /// [FileSystemException] if the file cannot be written.
  Future<void> save(Iterable<Track> tracks) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    final json = [for (final track in tracks) track.toJson()];
    await file.writeAsString('${_encoder.convert(json)}\n', flush: true);
  }

  /// Converts the array element at [index] of the file into a [Track].
  Track _trackAt(int index, Object? entry) {
    final position = 'Track ${index + 1} in $path';
    if (entry is! Map<String, Object?>) {
      throw FormatException(
        '$position must be an object, found ${describeJsonValue(entry)}',
      );
    }
    try {
      return Track.fromJson(entry);
    } on FormatException catch (e) {
      throw FormatException('$position: ${e.message}', entry);
    }
  }
}
