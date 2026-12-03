import 'dart:async';
import 'dart:isolate';

import 'package:trad/trad.dart';

/// The simulated latency of each operation in the timing comparison.
const _slowOperationLatency = Duration(milliseconds: 500);

/// An identifier that no track in the sample data has.
const _missingTrackId = 'missing:track';

/// How long the lazy stream demo waits between creating a stream and
/// listening to it.
const _lazinessCheckDelay = Duration(milliseconds: 200);

/// How many sample rows the stream error demo parses; rows 5 and 7 among
/// them are corrupted.
const _rowsWithErrorsCount = 8;

/// The shortest track the pipeline demo keeps.
const _longTrackThreshold = Duration(minutes: 3);

/// How many tracks the pipeline demo takes.
const _pipelineLimit = 3;

/// How many plays the isolate demo simulates.
const _simulatedPlayCount = 40000000;

/// How many isolates the parallel run splits the simulation between.
const _parallelIsolateCount = 4;

/// How often the timer that checks the main isolate's responsiveness ticks.
const _responsivenessTick = Duration(milliseconds: 100);

/// The value the main isolate gives [_globalCounter] in the isolate demo.
const _mainIsolateCounterValue = 10;

/// A global variable that the isolate demo changes inside another isolate.
var _globalCounter = 0;

/// Shows what changes when an asynchronous call is made without `await`.
Future<void> _demoForgottenAwait(List<Track> tracks) async {
  print('\n--- 12. Forgotten await ---');
  final repository = AsyncRepository<Track>();
  final first = tracks[0];
  final second = tracks[1];
  final stopwatch = Stopwatch()..start();

  print('[with await] before save: ${stopwatch.elapsedMilliseconds} ms');
  await repository.save(first);
  print('[with await] after save: ${stopwatch.elapsedMilliseconds} ms');
  final loaded = await repository.load(first.id);
  print('[with await] load result: ${loaded?.trackName}');

  stopwatch.reset();
  print('[no await] before save: ${stopwatch.elapsedMilliseconds} ms');
  // The await is left out on purpose. `unawaited` marks this for the
  // `unawaited_futures` lint, which would otherwise flag the call.
  unawaited(
    repository.save(second).then((_) {
      print(
        '[no await] save actually finished: '
        '${stopwatch.elapsedMilliseconds} ms',
      );
    }),
  );
  print('[no await] after save: ${stopwatch.elapsedMilliseconds} ms');
  final pending = repository.load(second.id);
  print('[no await] load result: ${pending.toString()}');
  await pending;
}

/// Compares three 500 ms operations run one after another and concurrently.
Future<void> _demoSequentialVsConcurrent(List<Track> tracks) async {
  print('\n--- 13. Sequential vs concurrent execution ---');
  final repository = AsyncRepository<Track>(latency: _slowOperationLatency);
  final ids = [for (final track in tracks.take(3)) track.id];
  for (final track in tracks.take(3)) {
    await repository.save(track);
  }

  final stopwatch = Stopwatch()..start();
  for (final id in ids) {
    await repository.load(id);
  }
  print('Sequential awaits: ${stopwatch.elapsedMilliseconds} ms');

  stopwatch.reset();
  await Future.wait([for (final id in ids) repository.load(id)]);
  print('Future.wait: ${stopwatch.elapsedMilliseconds} ms');
}

/// Makes one of three concurrent operations fail and handles the failure
/// with [Future.wait] and with the `.wait` extension.
Future<void> _demoGroupErrors(List<Track> tracks) async {
  print('\n--- 14. Errors in a group of operations ---');
  final repository = AsyncRepository<Track>();
  await repository.save(tracks[0]);
  await repository.save(tracks[1]);
  final ids = [tracks[0].id, _missingTrackId, tracks[1].id];

  try {
    await Future.wait([for (final id in ids) repository.loadOrThrow(id)]);
  } on EntityNotFoundException catch (e) {
    print('Future.wait threw: $e');
    print('Results of the operations that succeeded are not available.');
  }

  try {
    await [for (final id in ids) repository.loadOrThrow(id)].wait;
  } on ParallelWaitError<List<Track?>, List<AsyncError?>> catch (e) {
    print('.wait threw ParallelWaitError');
    for (var i = 0; i < ids.length; i++) {
      final value = e.values[i]?.trackName;
      final error = e.errors[i]?.error;
      print('  [$i] id="${ids[i]}" value: $value, error: $error');
    }
  }
}

/// Shows that `try`/`catch` around a call without `await` does not catch
/// the error the call produces.
Future<void> _demoUncaughtAsyncError() async {
  print('\n--- 15. Uncaught asynchronous error ---');
  final repository = AsyncRepository<Track>();

  try {
    await repository.loadOrThrow(_missingTrackId);
  } on EntityNotFoundException catch (e) {
    print('[with await] caught by try/catch: $e');
  }

  final errorReported = Completer<void>();
  runZonedGuarded(
    () {
      try {
        // The await is left out on purpose; see the comment in
        // `_demoForgottenAwait`.
        unawaited(repository.loadOrThrow(_missingTrackId));
      } on EntityNotFoundException catch (e) {
        print('[no await] caught by try/catch: $e');
      }
      print('[no await] try/catch finished without catching anything');
    },
    (error, stackTrace) {
      print('[no await] error reached the zone handler: $error');
      errorReported.complete();
    },
  );
  await errorReported.future;
}

/// Consumes the lazy `async*` generator [AsyncRepository.watchAll] with
/// `await for`.
Future<void> _demoLazyGenerator(List<Track> tracks) async {
  print('\n--- 16. async* generator and await for ---');
  final repository = AsyncRepository<Track>(
    latency: Duration.zero,
    log: (message) => print('[log] $message'),
  );
  for (final track in tracks.take(3)) {
    await repository.save(track);
  }

  final stream = repository.watchAll();
  print('Stream created, not listened to yet');
  await Future<void>.delayed(_lazinessCheckDelay);
  print('Listening with await for');
  await for (final track in stream) {
    print('- ${track.trackName}');
  }
  print('Stream closed');
}

/// Shows that a single-subscription [StreamController] buffers events added
/// before anyone listens, and cancels the subscription explicitly.
Future<void> _demoChangeEvents(List<Track> tracks) async {
  print('\n--- 17. StreamController events and StreamSubscription ---');
  final repository = AsyncRepository<Track>(latency: Duration.zero);
  await repository.save(tracks[0]);
  await repository.save(tracks[0]);
  await repository.delete(tracks[0].id);
  print('Three changes made before anyone listened');

  final subscription = repository.changes.listen(
    (event) => print('- received $event'),
  );
  await repository.save(tracks[1]);
  await Future<void>.delayed(Duration.zero);

  await subscription.cancel();
  print('Subscription cancelled');
  await repository.save(tracks[2]);
  print('The change made after cancel was not received');
}

/// Returns a short description of a stream [error] for the demo output.
String _describeError(Object error) =>
    error is FormatException ? error.message : '$error';

/// Compares how `await for` and `listen` with `cancelOnError: false` react
/// to an error in the middle of a stream.
Future<void> _demoStreamErrors() async {
  print('\n--- 18. Error in the middle of a stream ---');
  final rows = sampleTrackCsvRows.take(_rowsWithErrorsCount);

  print('[await for]');
  try {
    await for (final track in parseTrackRows(Stream.fromIterable(rows))) {
      print('- ${track.trackName}');
    }
  } on FormatException catch (e) {
    print('loop stopped by error: ${e.message}');
  }

  print('[listen, cancelOnError: false]');
  final done = Completer<void>();
  final subscription = parseTrackRows(Stream.fromIterable(rows)).listen(
    (track) => print('- ${track.trackName}'),
    onError: (Object error) => print('error: ${_describeError(error)}'),
    onDone: done.complete,
    cancelOnError: false,
  );
  await done.future;
  await subscription.cancel();
}

/// Subscribes twice to a single-subscription stream and to a broadcast one.
Future<void> _demoBroadcast(List<Track> tracks) async {
  print('\n--- 19. Single-subscription vs broadcast stream ---');
  final single = AsyncRepository<Track>(latency: Duration.zero);
  final first = single.changes.listen((_) {});
  try {
    final second = single.changes.listen((_) {});
    await second.cancel();
  } on StateError catch (e) {
    print('[single] second listen failed: $e');
  }
  await first.cancel();

  final shared = AsyncRepository<Track>(latency: Duration.zero);
  final broadcast = shared.changes.asBroadcastStream(
    onCancel: (subscription) => subscription.cancel(),
  );
  final listenerA = broadcast.listen((event) => print('[broadcast A] $event'));
  final listenerB = broadcast.listen((event) => print('[broadcast B] $event'));
  await shared.save(tracks[0]);
  await Future<void>.delayed(Duration.zero);
  await listenerA.cancel();
  await listenerB.cancel();
}

/// Runs the `where`/`map`/`take` pipeline over repository change events.
Future<void> _demoPipeline(List<Track> tracks) async {
  print('\n--- 20. Stream transformation pipeline ---');
  final repository = AsyncRepository<Track>(latency: Duration.zero);
  final summaries = addedTrackSummaries(
    repository.changes,
    minDuration: _longTrackThreshold,
    limit: _pipelineLimit,
  ).toList();

  for (final track in tracks) {
    await repository.save(track);
  }
  await repository.save(tracks[0]);
  await repository.delete(tracks[1].id);
  print(
    'Changes made: ${tracks.length} additions, 1 update, 1 removal; '
    'keeping additions of at least ${_longTrackThreshold.inMinutes} min, '
    'first $_pipelineLimit',
  );
  for (final summary in await summaries) {
    print('- $summary');
  }
}

/// Runs [compute], printing how long it took and how many times a periodic
/// timer fired meanwhile, which shows whether the main isolate stayed
/// responsive.
Future<T> _measure<T>(String label, FutureOr<T> Function() compute) async {
  var ticks = 0;
  final timer = Timer.periodic(_responsivenessTick, (_) => ticks++);
  final stopwatch = Stopwatch()..start();
  final result = await compute();
  stopwatch.stop();
  timer.cancel();
  print(
    '$label: ${stopwatch.elapsedMilliseconds} ms, '
    'timer ticks meanwhile: $ticks',
  );
  return result;
}

/// Returns the total number of plays in [listening].
int _totalPlays(Map<MusicGenre, GenreListening> listening) =>
    listening.values.fold(0, (sum, stats) => sum + stats.plays);

/// Times the heavy simulation in the main isolate, in one isolate and split
/// between several isolates.
Future<void> _demoIsolate() async {
  print('\n--- 21. Heavy computation in an isolate ---');
  print('Simulating $_simulatedPlayCount plays');

  final inMain = await _measure(
    'Main isolate',
    () => simulateListening(_simulatedPlayCount),
  );
  final inIsolate = await _measure(
    'Isolate.run',
    () => Isolate.run(() => simulateListening(_simulatedPlayCount)),
  );
  final sameResult = MusicGenre.values.every(
    (genre) => inMain[genre] == inIsolate[genre],
  );
  print('Both runs give the same result: $sameResult');

  const playsPerIsolate = _simulatedPlayCount ~/ _parallelIsolateCount;
  final inParallel = await _measure(
    '$_parallelIsolateCount isolates in parallel',
    () async => mergeListening(
      await Future.wait([
        for (var seed = 0; seed < _parallelIsolateCount; seed++)
          Isolate.run(() => simulateListening(playsPerIsolate, seed: seed)),
      ]),
    ),
  );
  print('Plays counted by the parallel run: ${_totalPlays(inParallel)}');
}

/// Changes a global variable inside [Isolate.run] and shows that the main
/// isolate does not see the change.
Future<void> _demoIsolateMemory() async {
  print('\n--- 22. Global variable inside Isolate.run ---');
  _globalCounter = _mainIsolateCounterValue;
  print('Main isolate sets the counter to $_globalCounter');

  final inIsolate = await Isolate.run(() {
    final before = _globalCounter;
    _globalCounter++;
    return (before: before, after: _globalCounter);
  });
  print(
    'Inside Isolate.run the counter was ${inIsolate.before} '
    'and became ${inIsolate.after}',
  );
  print('Main isolate after Isolate.run: $_globalCounter');
}

/// Runs the Laboratory Work 3 demonstrations of futures, streams and
/// isolates.
Future<void> main() async {
  final validTracks = validSampleTracks();
  await _demoForgottenAwait(validTracks);
  await _demoSequentialVsConcurrent(validTracks);
  await _demoGroupErrors(validTracks);
  await _demoUncaughtAsyncError();
  await _demoLazyGenerator(validTracks);
  await _demoChangeEvents(validTracks);
  await _demoStreamErrors();
  await _demoBroadcast(validTracks);
  await _demoPipeline(validTracks);
  await _demoIsolate();
  await _demoIsolateMemory();
}
