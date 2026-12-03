import 'dart:async';
import 'dart:isolate';

import 'package:trad/trad.dart';

/// The number of days used for filtering recently released tracks.
const _recentReleaseDaysThreshold = 1200;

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

/// Default sample artist for report generation and filtering.
const _targetArtist = 'Frizk';

/// Sample CSV data containing music tracks for demonstration and testing.
///
/// Columns (in order):
/// 1. Track title
/// 2. Album title
/// 3. Artist name(s) (separated by `;`)
/// 4. Release date (ISO-8601 string or year)
/// 5. Duration (milliseconds)
///
/// Intentionally corrupted rows:
/// - row 5, field `Duration`: `110125` → `sechs-sieben` (non-integer number)
/// - row 7, field `Release date`: `1962` → `00-1962-00` (invalid date format)
/// - row 10, field `Album title`: `"Припустим"` → (empty field)
/// - row 11, field `Artist name(s)`: `,"The Unsleeping"` → (missing field, 4 columns instead of 5)
const sampleTrackCsvRows = [
  '"ALL MY FELLAS","ALL MY FELLAS","Frizk",2023-09-19,141334',
  '"Bitrate","Forgotten Arcade","Frizk",2023-10-27,88285',
  '"I Feel Alive","Forgotten Arcade","Frizk",2023-10-27,156253',
  '"Her Name Is Yubin Lady","Her Name Is Yubin Lady","Oliver Hoss",2021-01-20,179355',
  '"supїdo","supїdo","фрози",2023-08-11,sechs-sieben',
  '"It\'s Been a Long, Long Time","Texas Chatter","Harry James",2008-10-29,205773',
  '"Oh, Pretty Woman","Oh, Pretty Woman","Roy Orbison",00-1962-00,178929',
  '"Upside Down & Inside Out","Hungry Ghosts","OK Go",2014-10-14,187866',
  '"The Writing\'s On the Wall","Hungry Ghosts","OK Go",2014-10-14,213030',
  '"Припустим",,"The Unsleeping",2020-05-26,171587',
  '"Я кусаю щоки","Справжній бедрум панк",2024-11-15,229587',
  '"It’s TV Time!","DELTARUNE Chapters 3+4 (Original Game Soundtrack)","Toby Fox",2025-06-05,165405',
  '"Attack of the Killer Queen","DELTARUNE Chapter 2 (Original Game Soundtrack)","Toby Fox;Lena Raine;Marcy Nabors",2021-09-17,120000',
  '"Don\'t Forget","DELTARUNE Chapter 1 (Original Game Soundtrack)","Toby Fox;Laura Shigihara",2018-11-01,51424',
  '"乙女の祈り","ユートピア","Chihiro Yamanaka",2018-06-20,256360',
];

/// Runs the Laboratory Work 2 demonstrations and returns the valid tracks.
List<Track> _runModelDemo() {
  print('\n--- 1. CSV Parsing & Domain Validation ---');
  final entries = sampleTrackCsvRows.map(Track.tryFromCsv).toList();

  for (var i = 0; i < entries.length; i++) {
    final track = entries[i];
    final number = i + 1;

    if (track == null) {
      print('$number. [Parse Error] Failed to parse row.');
      continue;
    }

    final violations = validateTrack(track);
    if (violations.isNotEmpty) {
      print(
        '$number. [Invalid] ${track.trackName}:\n> ${violations.join('\n> ')}',
      );
    } else {
      print(
        '$number. [Valid] ${track.trackName} (${track.artists.join(', ')}) '
        '[${track.formattedDuration}] [Single: ${track.isSingle}]',
      );
    }
  }

  final validTracks = entries
      .whereType<Track>()
      .where((t) => validateTrack(t).isEmpty)
      .toList();

  print('\n--- 2. Generic Repository<Track extends Identifiable> ---');
  final repository = Repository<Track>();
  repository.addAll(validTracks);
  print('Total items loaded in repository: ${repository.count}');

  final lookupId = validTracks.first.id;
  final foundTrack = repository.findById(lookupId);
  print('Lookup by id "$lookupId": ${foundTrack?.trackName}');

  final shortTracks = repository
      .where((t) => t.duration.inMinutes < 2)
      .toList();
  print('Tracks under 2 minutes in repository: ${shortTracks.length}');

  print('\n--- 3. Factory Constructors: Cached & WithDefault ---');
  final cachedA = Track.cached(
    id: 'frizk:all_my_fellas',
    trackName: 'ALL MY FELLAS',
    albumName: 'ALL MY FELLAS',
    artists: const ['Frizk'],
    releaseDate: DateTime.utc(2023, 9, 19),
    duration: const Duration(seconds: 141),
  );
  final cachedB = Track.cached(
    id: 'frizk:all_my_fellas',
    trackName: 'ALL MY FELLAS',
    albumName: 'ALL MY FELLAS',
    artists: const ['Frizk'],
    releaseDate: DateTime.utc(2023, 9, 19),
    duration: const Duration(seconds: 141),
  );
  print('Identical cached instances: ${identical(cachedA, cachedB)}');

  final fallbackTrack = Track.withDefault();
  print('Fallback default track: $fallbackTrack');

  print('\n--- 4. Operator == & hashCode (Set Deduplication) ---');
  final trackCopy1 = Track.create(
    id: 'frizk:bitrate',
    trackName: 'Bitrate',
    albumName: 'Forgotten Arcade',
    artists: const ['Frizk'],
    releaseDate: DateTime.utc(2023, 10, 27),
    duration: const Duration(milliseconds: 88285),
  );
  final trackCopy2 = Track.create(
    id: 'frizk:bitrate',
    trackName: 'Bitrate',
    albumName: 'Forgotten Arcade',
    artists: const ['Frizk'],
    releaseDate: DateTime.utc(2023, 10, 27),
    duration: const Duration(milliseconds: 88285),
  );
  final trackSet = <Track>{trackCopy1, trackCopy2};
  print('trackCopy1 == trackCopy2: ${trackCopy1 == trackCopy2}');
  print('Set size with two equal elements: ${trackSet.length} (expected: 1)');

  print('\n--- 5. Mixin Auditable on Identifiable (Track & Album) ---');
  final sampleAlbum = Album(
    id: 'alb-forgotten-arcade',
    title: 'Forgotten Arcade',
    artist: 'Frizk',
    releaseYear: 2023,
  );
  print(validTracks.first.formatAuditEntry(action: 'STREAM'));
  print('Track URN: ${validTracks.first.urn}');
  print(sampleAlbum.formatAuditEntry(action: 'PURCHASE_ALBUM'));
  print('Album URN: ${sampleAlbum.urn}');

  print('\n--- 6. Sealed Hierarchy (AudioItem) & Polymorphic Methods ---');
  final audioItems = <AudioItem>[
    StudioTrack(
      id: 'studio-1',
      title: 'Echoes of Silence',
      duration: const Duration(minutes: 11, seconds: 20),
      studioName: 'Abbey Road Studios',
    ),
    LiveRecording(
      id: 'live-1',
      title: 'Rockin in the Free World',
      duration: const Duration(minutes: 6, seconds: 45),
      venue: 'Glastonbury Festival',
      concertDate: DateTime.utc(2023, 6, 24),
    ),
    RemixTrack(
      id: 'remix-1',
      title: 'Bitrate Club Edit',
      duration: const Duration(minutes: 4, seconds: 15),
      remixer: 'Club Edit',
      originalTrackTitle: 'Bitrate',
    ),
    PodcastEpisode(
      id: 'podcast-1',
      title: 'History of Synthesizers',
      duration: const Duration(minutes: 45),
      episodeNumber: 1,
    ),
  ];

  for (final item in audioItems) {
    print('- Polymorphic summary: ${item.formatSummary()}');
    print('  Pattern match (with when guard): ${describeAudioItem(item)}');
  }

  print('\n--- 7. Enhanced Enum MusicGenre ---');
  for (final genre in MusicGenre.values) {
    print(
      '${genre.formatBadge()} (Explicit: ${genre.allowsExplicitLyrics}, Code: ${genre.code})',
    );
  }

  print('\n--- 8. Extension Methods (Duration, DateTime, Iterable<Track>) ---');
  final totalDurationExtension = validTracks.totalDuration;
  final avgDurationExtension = validTracks.averageDuration;
  print(
    'Total duration (toMinutesSecondsUk): ${totalDurationExtension.toMinutesSecondsUk()}',
  );
  print('Total duration (toMmSs): ${totalDurationExtension.toMmSs()}');
  print('Average duration: ${avgDurationExtension.toMmSs()}');

  final firstTrack = validTracks.first;
  print('Track release date: ${firstTrack.releaseDate.toIsoDateOnly()}');
  print('Track age in days: ${firstTrack.releaseDate.ageInDays()} days');

  print('\n--- 9. Records & Destructuring (computeCatalogMetrics) ---');
  final (:totalDuration, :averageDuration, :trackCount, :longestTrack) =
      computeCatalogMetrics(validTracks);
  print(
    'Metrics: count=$trackCount, total=${totalDuration.toMmSs()}, avg=${averageDuration.toMmSs()}',
  );
  if (longestTrack != null) {
    print(
      'Longest track: "${longestTrack.trackName}" (${longestTrack.formattedDuration})',
    );
  }

  print('\n--- 10. Pattern Matching on Tracks (when guards) ---');
  for (final track in validTracks.take(4)) {
    print('- "${track.trackName}": ${categorizeTrackPlayback(track)}');
  }

  print('\n--- 11. Collection Processing Pipelines ---');
  final frizkTracks = filterTracksByArtist(validTracks, _targetArtist);
  print('Frizk tracks count: ${frizkTracks.length}');

  final uniqueArtists = extractUniqueArtists(validTracks);
  print('Unique artists: ${uniqueArtists.join(', ')}');

  final sortedAsc = sortTracksByAlbumThenTitle(validTracks, asc: true);
  print(
    'First alphabetically: [${sortedAsc.first.albumName}] ${sortedAsc.first.trackName}',
  );

  final sortedDesc = sortTracksByAlbumThenTitle(validTracks, asc: false);
  print(
    'First reverse: [${sortedDesc.first.albumName}] ${sortedDesc.first.trackName}',
  );

  final report = formatArtistReport(validTracks, _targetArtist);
  print('\n$report');

  print('--- Recent Tracks (within $_recentReleaseDaysThreshold days) ---');
  final recentTracks = validTracks
      .where(releasedWithin(days: _recentReleaseDaysThreshold))
      .toList();
  for (final t in recentTracks) {
    print(
      '- "${t.trackName}" (${t.releaseYear}, ${t.releaseDate.ageInDays()} days old)',
    );
  }

  print('\n--- Tracks With Date Censored ---');
  for (final t in validTracks.take(3)) {
    final releaseDate = t.releaseDate.toIsoDateOnly();
    print('- [${t.albumName}] ${t.trackName} | ${censorDate(releaseDate)}');
  }

  return validTracks;
}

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

Future<void> main() async {
  final validTracks = _runModelDemo();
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
