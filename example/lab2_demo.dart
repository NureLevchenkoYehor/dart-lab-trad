import 'package:trad/trad.dart';

/// The number of days used for filtering recently released tracks.
const _recentReleaseDaysThreshold = 1200;

/// Default sample artist for report generation and filtering.
const _targetArtist = 'Frizk';

/// Runs the Laboratory Work 2 demonstrations of the domain model.
void main() {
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
}
