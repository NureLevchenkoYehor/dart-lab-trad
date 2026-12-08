import 'package:args/command_runner.dart';
import 'package:trad/src/models/repository.dart';
import 'package:trad/src/models/track.dart';
import 'package:trad/src/storage/csv_import.dart';
import 'package:trad/src/storage/json_track_store.dart';

/// The directory of the catalog when `--data` is not given.
const defaultDataDirectory = 'data';

/// Runs the commands of the `trad` application.
///
/// Defines the options shared by all commands, `--data` and `--verbose`,
/// and writes usage to [out] instead of printing it.
class TradCommandRunner extends CommandRunner<int> {
  /// Creates a runner whose commands write results to [out] and errors and
  /// diagnostics to [err].
  TradCommandRunner(this.out, this.err)
    : super('trad', 'Keeps a catalog of music tracks in a JSON file.') {
    argParser
      ..addOption(
        'data',
        abbr: 'd',
        help: 'The directory that holds the catalog file, $trackStoreFileName.',
        valueHelp: 'directory',
        defaultsTo: defaultDataDirectory,
      )
      ..addFlag(
        'verbose',
        abbr: 'v',
        negatable: false,
        help: 'Print diagnostic messages to standard error.',
      );
    addCommand(ListCommand(out, err));
    addCommand(ImportCommand(out, err));
  }

  /// Where results are written.
  final StringSink out;

  /// Where errors and diagnostics are written.
  final StringSink err;

  @override
  void printUsage() => out.writeln(usage);
}

/// A command of the `trad` application with access to its shared options.
abstract class TradCommand extends Command<int> {
  /// Creates a command that writes results to [out] and errors and
  /// diagnostics to [err].
  TradCommand(this.out, this.err);

  /// Where results are written.
  final StringSink out;

  /// Where errors and diagnostics are written.
  final StringSink err;

  /// The store of the catalog in the directory given by `--data`.
  JsonTrackStore get store =>
      JsonTrackStore(globalResults?.option('data') ?? defaultDataDirectory);

  /// Whether `--verbose` was given.
  bool get verbose => globalResults?.flag('verbose') ?? false;

  /// Writes [message] to [err] if `--verbose` was given.
  void log(String message) {
    if (verbose) err.writeln(message);
  }

  @override
  void printUsage() => out.writeln(usage);
}

/// Lists the tracks of the catalog, optionally filtered by artist.
class ListCommand extends TradCommand {
  /// Creates the `list` command.
  ListCommand(super.out, super.err) {
    argParser
      ..addOption(
        'artist',
        abbr: 'a',
        help: 'Only list tracks credited to this artist (any letter case).',
        valueHelp: 'name',
      )
      ..addOption(
        'limit',
        abbr: 'l',
        help: 'List at most this many tracks.',
        valueHelp: 'count',
      );
  }

  @override
  String get name => 'list';

  @override
  String get description => 'List the tracks in the catalog.';

  @override
  String get invocation => '${runner?.executableName} $name [options]';

  @override
  bool get takesArguments => false;

  @override
  Future<int> run() async {
    final limit = _parseLimit(argResults?.option('limit'));
    final artist = argResults?.option('artist')?.toLowerCase();

    final store = this.store;
    final tracks = await store.load();
    log('Loaded ${tracks.length} tracks from ${store.path}');

    final shown = tracks
        .where(
          (track) =>
              artist == null ||
              track.artists.any((name) => name.toLowerCase() == artist),
        )
        .take(limit ?? tracks.length)
        .toList();

    if (shown.isEmpty) {
      out.writeln('No tracks found.');
    }
    for (final track in shown) {
      out.writeln(_describe(track));
    }
    return 0;
  }

  /// Parses the value of `--limit`, which must be a positive integer.
  int? _parseLimit(String? value) {
    if (value == null) return null;
    final limit = int.tryParse(value);
    if (limit == null || limit < 1) {
      usageException('--limit must be a positive integer, got "$value".');
    }
    return limit;
  }

  /// Describes [track] on one line.
  String _describe(Track track) =>
      '${track.trackName} — ${track.artists.join(', ')} '
      '(${track.albumName}, ${track.releaseYear}) ${track.formattedDuration}';
}

/// Imports the tracks of a CSV file into the catalog.
class ImportCommand extends TradCommand {
  /// Creates the `import` command.
  ImportCommand(super.out, super.err);

  @override
  String get name => 'import';

  @override
  String get description =>
      'Import tracks from a CSV file, replacing tracks with the same id.';

  @override
  String get invocation => '${runner?.executableName} $name <file.csv>';

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.length != 1) {
      usageException('Expected exactly one CSV file, got ${rest.length}.');
    }

    final store = this.store;
    final catalog = Repository<Track>()..addAll(await store.load());
    log('Loaded ${catalog.count} tracks from ${store.path}');

    final report = await importTrackCsv(rest.single, catalog);
    for (final rejected in report.rejected) {
      log('Line ${rejected.line} rejected: ${rejected.reason}');
    }

    await store.save(catalog.getAll());
    out.writeln(
      'Added ${report.added}, updated ${report.updated}, '
      'rejected ${report.rejected.length} lines. '
      'The catalog in ${store.path} has ${catalog.count} tracks.',
    );
    if (report.rejected.isNotEmpty && !verbose) {
      out.writeln('Run with --verbose to see why lines were rejected.');
    }
    return 0;
  }
}
