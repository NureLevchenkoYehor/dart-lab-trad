import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:trad/src/json_fields.dart';
import 'package:trad/src/models/genre.dart';
import 'package:trad/src/models/track.dart';

/// The endpoint of the iTunes Search API, which needs no key.
final itunesSearchUri = Uri.https('itunes.apple.com', '/search');

/// How long a search waits for the response before giving up.
const defaultSearchTimeout = Duration(seconds: 10);

/// Thrown when a server answers with a status code outside 200–299.
class HttpStatusException implements Exception {
  /// Creates an exception for the response with [statusCode] to a request
  /// for [uri].
  const HttpStatusException(this.uri, this.statusCode, [this.reasonPhrase]);

  /// The requested address.
  final Uri uri;

  /// The status code of the response.
  final int statusCode;

  /// The reason phrase that came with [statusCode], if any.
  final String? reasonPhrase;

  @override
  String toString() {
    final reason = reasonPhrase == null ? '' : ' $reasonPhrase';
    return 'HttpStatusException: $uri answered $statusCode$reason';
  }
}

/// Searches for songs in the iTunes Search API.
///
/// The [http.Client] is passed in, so tests can replace the network with a
/// fake client. Whoever creates the client must close it.
class ItunesSearch {
  /// Creates a search that sends requests through [client] and waits at
  /// most [timeout] for each response.
  ItunesSearch(this.client, {this.timeout = defaultSearchTimeout});

  /// The client that sends the requests.
  final http.Client client;

  /// How long a request may take.
  final Duration timeout;

  /// Returns up to [limit] songs that match [term].
  ///
  /// Each of the three ways a request can fail is reported with its own
  /// exception:
  /// - no connection: an [http.ClientException] (it also implements
  ///   `SocketException` when the network is unreachable) or a
  ///   [TimeoutException] after [timeout];
  /// - a status code outside 200–299: an [HttpStatusException];
  /// - a body that is not the expected JSON: a [FormatException].
  Future<List<Track>> searchSongs(String term, {int limit = 10}) async {
    final uri = itunesSearchUri.replace(
      queryParameters: {
        'term': term,
        'media': 'music',
        'entity': 'song',
        'limit': '$limit',
      },
    );

    final response = await client.get(uri).timeout(timeout);
    if (response.statusCode < 200 || response.statusCode > 299) {
      throw HttpStatusException(
        uri,
        response.statusCode,
        response.reasonPhrase,
      );
    }
    // The API declares its JSON as `text/javascript`, so the body is
    // decoded as UTF-8 explicitly instead of trusting the content type.
    try {
      return parseItunesSongs(utf8.decode(response.bodyBytes));
    } on FormatException catch (e) {
      throw FormatException('iTunes sent an invalid response: ${e.message}');
    }
  }
}

/// Converts the [body] of an iTunes Search API response into tracks.
///
/// Results that are not songs are skipped. Throws a [FormatException] if
/// [body] is not JSON or a song lacks a field that a [Track] needs.
List<Track> parseItunesSongs(String body) {
  final Object? decoded = jsonDecode(body);
  if (decoded is! Map<String, Object?>) {
    throw FormatException(
      'Expected a JSON object from iTunes, found ${describeJsonValue(decoded)}',
    );
  }
  final results = readJsonField<List<Object?>>(decoded, 'results');

  return [
    for (final (index, result) in results.indexed)
      if (result case final Map<String, Object?> song
          when song['kind'] == 'song')
        _songToTrack(index, song),
  ];
}

/// Converts the iTunes [song] at [index] of the results into a [Track].
Track _songToTrack(int index, Map<String, Object?> song) {
  try {
    final releaseDateText = readJsonField<String>(song, 'releaseDate');
    final releaseDate =
        DateTime.tryParse(releaseDateText) ??
        (throw FormatException(
          'Field "releaseDate" must be an ISO 8601 date, '
          'found "$releaseDateText"',
        ));
    return Track(
      'itunes:${readJsonField<int>(song, 'trackId')}',
      readJsonField<String>(song, 'trackName'),
      readJsonField<String>(song, 'collectionName'),
      [readJsonField<String>(song, 'artistName')],
      releaseDate,
      Duration(milliseconds: readJsonField<int>(song, 'trackTimeMillis')),
      genre: genreFromItunes(readJsonField<String?>(song, 'primaryGenreName')),
    );
  } on FormatException catch (e) {
    throw FormatException('iTunes result ${index + 1}: ${e.message}');
  }
}

/// Maps an iTunes genre name to the closest [MusicGenre].
///
/// iTunes has far more genres than [MusicGenre]; names that match none of
/// them fall back to [MusicGenre.soundtrack], the default of [Track].
MusicGenre genreFromItunes(String? name) {
  final lower = name?.toLowerCase() ?? '';
  return switch (lower) {
    _ when lower.contains('soundtrack') || lower.contains('video game') =>
      MusicGenre.soundtrack,
    _ when lower.contains('classical') => MusicGenre.classical,
    _ when lower.contains('rock') => MusicGenre.rock,
    _
        when lower.contains('electronic') ||
            lower.contains('dance') ||
            lower.contains('house') ||
            lower.contains('techno') =>
      MusicGenre.electronic,
    _ when lower.contains('pop') => MusicGenre.pop,
    _ => MusicGenre.soundtrack,
  };
}
