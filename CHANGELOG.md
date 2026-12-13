# Changelog

## 0.4.0

- **Breaking:** rename the facade library from `lib/core.dart` to `lib/trad.dart`, 
  so the import is now `package:trad/trad.dart`. The facade only exports; the 
  report functions moved to `lib/src/catalog_reports.dart` and the sample CSV rows 
  to `lib/src/sample_data.dart`.
- **Breaking:** move the demonstrations of labs 2 and 3 from `bin/trad.dart` to 
  `example/lab2_demo.dart` and `example/lab3_demo.dart`.
- Add `Track.toJson` and `Track.fromJson`; a field of the wrong type or a missing 
  field throws a `FormatException` that names the field.
- `Track` keeps an unmodifiable copy of `artists`, and `Track.cached` reuses an 
  instance only for an equal track, not just one with the same `id`.
- Add `JsonTrackStore`, which saves the catalog to `tracks.json` and loads it back; 
  the path is built with `p.join`.
- Add `readTextLines`, which reads a text file line by line through `openRead`, and 
  `importTrackCsv`, which imports a CSV file into a repository and reports the 
  rejected lines.
- Replace the demonstrations in `bin/trad.dart` with the `trad` command-line app 
  built on `package:args`: the `list`, `import` and `search` commands, the 
  `--data`, `--verbose`, `--artist`, `--limit` and `--save` options and `--help`. 
  Errors go to standard error, and the exit code follows `sysexits.h`.
- Add `ItunesSearch`, a client of the iTunes Search API, and `HttpStatusException`, 
  thrown for a response status other than 2xx.
- Add an HTTP service built on `package:shelf`: `TrackApi` with the `GET /`, 
  `GET /items`, `GET /items/<id>` and `POST /items` routes, the `requestLogger` 
  middleware, `serveTrackApi`, `runServerCli` and the `bin/server.dart` entry point.
- Add the `args`, `http`, `shelf` and `shelf_router` dependencies; `path` is now 
  used.
- A failed write to the output no longer crashes `trad` or the server. When the 
  reader of a pipe has exited, as in `trad list | head -1`, `trad` ends quietly 
  with the new exit code `exitBrokenPipe` (141); any other failed write, such as to 
  a full disk, is reported on standard error with code 74. A running server goes on 
  serving requests.
- Add `example/large_file_demo.dart`, which compares the memory used by `openRead` 
  and `readAsLines`.

## 0.3.0

- Add `AsyncRepository`, an asynchronous repository whose operations return 
  `Future` and are delayed to simulate a slow data source.
- Add `EntityNotFoundException`, thrown by `AsyncRepository.loadOrThrow`.
- Add the `changes` stream of `RepositoryEvent` (`EntityAdded`, `EntityUpdated`, 
  `EntityRemoved`) and the lazy `async*` generator `watchAll`.
- Add the stream helpers `parseTrackRows` and `addedTrackSummaries`.
- Add `simulateListening` and `mergeListening`, a heavy computation used with 
  `Isolate.run`.
- Enable the `unawaited_futures` and `discarded_futures` lints.
- Add demonstrations of futures, streams and isolates to `bin/trad.dart`.

## 0.2.0

- Replace the `Track` record with an immutable `Track` class, written with a Dart 
  3.13 primary constructor, with `==`, `hashCode` and `Track.cached`.
- Add the `Identifiable` base class, the `Auditable` mixin, the `MusicGenre` enum, 
  the `Album` class and the sealed `AudioItem` hierarchy (`StudioTrack`, 
  `LiveRecording`, `RemixTrack`, `PodcastEpisode`).
- Add the generic in-memory `Repository<T extends Identifiable>`.
- Add extension methods on `Duration`, `DateTime` and `Iterable<Track>`.
- Add `computeCatalogMetrics` and `categorizeTrackPlayback`.
- Move the implementation libraries to `lib/src/`; `lib/core.dart` exports them.
- Add unit tests.

## 0.1.0

- Add `parseCsvRow`, which splits a CSV row into fields, and `tryParseTrackCsvRow`, 
  which turns a row into a `Track` record.
- Add the `validateTrack` rules for names, artists, duration and release date.
- Add collection operations: filtering by artist, grouping by album, total and 
  average durations, sorting, the `releasedWithin` predicate factory and 
  `censorDate`.
- Add `formatArtistReport`.
