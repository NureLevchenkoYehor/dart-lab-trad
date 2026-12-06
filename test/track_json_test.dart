import 'dart:convert';

import 'package:test/test.dart';
import 'package:trad/trad.dart';

/// Expects [json] to be rejected by [Track.fromJson] with a message that
/// contains [message].
void _expectRejected(Map<String, Object?> json, String message) {
  expect(
    () => Track.fromJson(json),
    throwsA(
      isA<FormatException>().having((e) => e.message, 'message', message),
    ),
  );
}

void main() {
  final track = Track.create(
    id: 'Forgotten Arcade:Bitrate',
    trackName: 'Bitrate',
    albumName: 'Forgotten Arcade',
    artists: const ['Frizk'],
    releaseDate: DateTime.utc(2023, 10, 27),
    duration: const Duration(milliseconds: 88285),
    genre: MusicGenre.electronic,
  );

  group('Track.toJson', () {
    test('writes every field as a JSON value', () {
      expect(track.toJson(), {
        'id': 'Forgotten Arcade:Bitrate',
        'trackName': 'Bitrate',
        'albumName': 'Forgotten Arcade',
        'artists': ['Frizk'],
        'releaseDate': '2023-10-27T00:00:00.000Z',
        'durationMs': 88285,
        'genre': 'electronic',
      });
    });
  });

  group('Track.fromJson', () {
    test('restores equal tracks after a round trip through JSON text', () {
      final tracks = [track, ...validSampleTracks()];
      final text = jsonEncode([for (final t in tracks) t.toJson()]);

      final decoded = jsonDecode(text) as List<Object?>;
      final restored = [
        for (final json in decoded.cast<Map<String, Object?>>())
          Track.fromJson(json),
      ];

      expect(restored, tracks);
    });

    test('reports a missing field', () {
      _expectRejected(
        track.toJson()..remove('trackName'),
        'Field "trackName" is missing',
      );
    });

    test('reports a field of the wrong type', () {
      _expectRejected({
        ...track.toJson(),
        'durationMs': '88285',
      }, 'Field "durationMs" must be of type int, found a string');
      _expectRejected({
        ...track.toJson(),
        'artists': ['Frizk', 7],
      }, 'Field "artists" must be an array of strings, found an array');
    });

    test('reports values that cannot be converted', () {
      _expectRejected({
        ...track.toJson(),
        'releaseDate': '27.10.2023',
      }, 'Field "releaseDate" must be an ISO 8601 date, found "27.10.2023"');
      _expectRejected(
        {...track.toJson(), 'genre': 'jazz'},
        'Field "genre" must be one of rock, pop, electronic, soundtrack, '
        'classical, found "jazz"',
      );
    });
  });
}
