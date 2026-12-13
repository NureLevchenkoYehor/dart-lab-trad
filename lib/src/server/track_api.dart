import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:trad/src/json_fields.dart';
import 'package:trad/src/models/genre.dart';
import 'package:trad/src/models/repository.dart';
import 'package:trad/src/models/track.dart';
import 'package:trad/src/validation.dart';

/// The content type of every response of the API.
const jsonContentType = 'application/json; charset=utf-8';

/// Logs each request with its method, path, response status and duration.
///
/// [log] receives one line per request, such as
/// `GET /items?artist=frizk -> 200 (3 ms)`. A request whose handler throws
/// is logged with `failed` and the error is passed on.
Middleware requestLogger(void Function(String message) log) =>
    (innerHandler) => (request) async {
      final stopwatch = Stopwatch()..start();
      final target = '${request.method} /${request.url}';
      try {
        final response = await innerHandler(request);
        log(
          '$target -> ${response.statusCode} '
          '(${stopwatch.elapsedMilliseconds} ms)',
        );
        return response;
      } on Object {
        log('$target -> failed (${stopwatch.elapsedMilliseconds} ms)');
        rethrow;
      }
    };

/// The HTTP API of a track catalog.
///
/// Routes:
/// - `GET /` lists the routes, so that opening the server in a browser
///   shows what it offers;
/// - `GET /items` lists the tracks; the query parameters `artist`, `genre`
///   and `limit` filter the list;
/// - `GET /items/<id>` returns one track, or 404 if there is none;
/// - `POST /items` adds the track in the body, in the format of
///   [Track.toJson], and answers 201; a body that is not such a track gets
///   400, and an id that is already taken gets 409.
///
/// Every response, errors included, is JSON in UTF-8. Errors have the form
/// `{"error": "<message>"}`.
class TrackApi {
  /// Creates an API over [catalog].
  ///
  /// If [save] is given, it is called with all tracks after each change, so
  /// the catalog can be persisted. Calls to [save] never overlap.
  TrackApi(this.catalog, {this.save});

  /// The tracks served by the API.
  final Repository<Track> catalog;

  /// Persists the catalog after a change, if given.
  final Future<void> Function(List<Track> tracks)? save;

  /// Completes when the last call to [save] has finished, successfully or
  /// not.
  Future<void> _lastSave = Future.value();

  /// The routes listed by `GET /`, with the query parameters of
  /// `GET /items`.
  static const routes = [
    'GET /',
    'GET /items?artist=<name>&genre=<genre>&limit=<count>',
    'GET /items/<id>',
    'POST /items',
  ];

  /// The routes of the API.
  Router get router => Router(notFoundHandler: _routeNotFound)
    ..get('/', _listRoutes)
    ..get('/items', _listTracks)
    ..get('/items/<id>', _getTrack)
    ..post('/items', _addTrack);

  /// The routes wrapped in [requestLogger], which reports to [log].
  Handler handler({required void Function(String message) log}) =>
      const Pipeline()
          .addMiddleware(requestLogger(log))
          .addHandler(router.call);

  Response _listRoutes(Request request) => _json(200, {'routes': routes});

  Response _listTracks(Request request) {
    final query = request.url.queryParameters;

    final limitText = query['limit'];
    final limit = limitText == null ? null : int.tryParse(limitText);
    if (limitText != null && (limit == null || limit < 1)) {
      return _error(
        400,
        'Query parameter "limit" must be a positive integer, '
        'found "$limitText"',
      );
    }

    final genreName = query['genre'];
    final genre = genreName == null
        ? null
        : MusicGenre.values.asNameMap()[genreName];
    if (genreName != null && genre == null) {
      return _error(400, 'Unknown genre "$genreName"');
    }

    final artist = query['artist']?.toLowerCase();
    final tracks = catalog
        .where(
          (track) =>
              (artist == null ||
                  track.artists.any((name) => name.toLowerCase() == artist)) &&
              (genre == null || track.genre == genre),
        )
        .take(limit ?? catalog.count);

    return _json(200, [for (final track in tracks) track.toJson()]);
  }

  Response _getTrack(Request request, String id) {
    // The router matches against the percent-encoded path, so an id with
    // spaces arrives as `Forgotten%20Arcade:Bitrate` and is decoded here.
    final decodedId = Uri.decodeComponent(id);
    final track = catalog.findById(decodedId);
    if (track == null) {
      return _error(404, 'No track with id "$decodedId"');
    }
    return _json(200, track.toJson());
  }

  Future<Response> _addTrack(Request request) async {
    final Track track;
    try {
      final Object? body = jsonDecode(await request.readAsString(utf8));
      if (body is! Map<String, Object?>) {
        return _error(
          400,
          'The body must be a JSON object, found ${describeJsonValue(body)}',
        );
      }
      track = Track.fromJson(body);
    } on FormatException catch (e) {
      final position = switch (e.offset) {
        final offset? => ' at character ${offset + 1}',
        null => '',
      };
      return _error(400, 'Invalid track: ${e.message}$position');
    }

    final violations = validateTrack(track);
    if (violations.isNotEmpty) {
      return _error(400, 'Invalid track: ${violations.join(' ')}');
    }
    if (catalog.findById(track.id) != null) {
      return _error(409, 'A track with id "${track.id}" already exists');
    }

    catalog.add(track);
    await _persist();
    return _json(
      201,
      track.toJson(),
      headers: {'location': '/items/${Uri.encodeComponent(track.id)}'},
    );
  }

  Response _routeNotFound(Request request) =>
      _error(404, 'No route for ${request.method} /${request.url.path}');

  /// Calls [save] with the current tracks after the previous call finishes.
  ///
  /// Two requests can change the catalog at the same time; waiting for the
  /// previous save keeps their writes to the file from overlapping.
  Future<void> _persist() {
    final save = this.save;
    if (save == null) return Future.value();
    final tracks = catalog.getAll();
    final saved = _lastSave.then((_) => save(tracks));
    // A failed save is reported to its own request; the next save still
    // has to wait for it, but must not fail because of it.
    _lastSave = saved.then((_) {}, onError: (Object _) {});
    return saved;
  }
}

/// Creates a JSON response with [statusCode] and [body].
Response _json(
  int statusCode,
  Object? body, {
  Map<String, String> headers = const {},
}) => Response(
  statusCode,
  body: jsonEncode(body),
  encoding: utf8,
  headers: {...headers, 'content-type': jsonContentType},
);

/// Creates an error response with [statusCode] and [message].
Response _error(int statusCode, String message) =>
    _json(statusCode, {'error': message});
