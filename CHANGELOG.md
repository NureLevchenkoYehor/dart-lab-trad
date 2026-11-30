# Changelog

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
