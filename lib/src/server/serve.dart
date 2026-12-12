import 'dart:io';

import 'package:args/args.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:trad/src/cli/cli.dart';
import 'package:trad/src/cli/commands.dart';
import 'package:trad/src/cli/exit_codes.dart';
import 'package:trad/src/cli/output_guard.dart';
import 'package:trad/src/models/repository.dart';
import 'package:trad/src/models/track.dart';
import 'package:trad/src/server/track_api.dart';
import 'package:trad/src/storage/json_track_store.dart';

/// The port the server listens on when `--port` is not given.
const defaultServerPort = 8080;

/// Starts serving the catalog kept in [dataDirectory] on [port] of
/// [address].
///
/// Tracks added through the API are saved back to the catalog file. Each
/// request is reported to [log]. Close the returned server to stop it.
Future<HttpServer> serveTrackApi({
  required String dataDirectory,
  int port = defaultServerPort,
  Object? address,
  required void Function(String message) log,
}) async {
  final store = JsonTrackStore(dataDirectory);
  final catalog = Repository<Track>()..addAll(await store.load());
  final api = TrackApi(catalog, save: store.save);

  final server = await shelf_io.serve(
    api.handler(log: log),
    address ?? InternetAddress.loopbackIPv4,
    port,
  );
  log(
    'Serving ${catalog.count} tracks from ${store.path} '
    'at http://${server.address.host}:${server.port}',
  );
  return server;
}

/// Parses the [arguments] of `bin/server.dart` and starts the server.
///
/// Returns [exitSuccess] once the server is listening; it then runs until
/// the process is stopped. Messages go to [out] and errors to [err]. The
/// exit codes are those of [runCli].
///
/// A failed write to [out] does not crash the server: a running server
/// loses its log but goes on serving requests. The failure is reported on
/// [err] unless the output went to a pipe whose reader has exited. If the
/// usage printed for `--help` cannot be written, the exit code is that of
/// [runCli] for the same failure.
Future<int> runServerCli(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final output = out ?? stdout;
  final errors = err ?? stderr;
  final guard = OutputGuard(output, errors);
  final parser = ArgParser()
    ..addOption(
      'data',
      abbr: 'd',
      help: 'The directory that holds the catalog file, $trackStoreFileName.',
      valueHelp: 'directory',
      defaultsTo: defaultDataDirectory,
    )
    ..addOption(
      'port',
      abbr: 'p',
      help: 'The port to listen on.',
      valueHelp: 'number',
      defaultsTo: '$defaultServerPort',
    )
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Print this usage information.',
    );

  void writeUsage(StringSink sink) => sink
    ..writeln('Serves the track catalog over HTTP.')
    ..writeln()
    ..writeln('Usage: server [options]')
    ..writeln(parser.usage);

  final ArgResults options;
  try {
    options = parser.parse(arguments);
  } on ArgParserException catch (e) {
    errors
      ..writeln(e.message)
      ..writeln();
    writeUsage(errors);
    return exitUsage;
  }
  if (options.flag('help')) {
    writeUsage(output);
    return guard.close(exitSuccess);
  }

  final portText = options.option('port') ?? '$defaultServerPort';
  final port = int.tryParse(portText);
  if (port == null || port < 0 || port > 65535) {
    errors.writeln('--port must be a number from 0 to 65535, got "$portText".');
    return exitUsage;
  }

  try {
    await serveTrackApi(
      dataDirectory: options.option('data') ?? defaultDataDirectory,
      port: port,
      log: output.writeln,
    );
    return exitSuccess;
  } on FormatException catch (e) {
    errors.writeln('Error: ${e.message}');
    return exitDataError;
  } on SocketException catch (e) {
    errors.writeln('Error: cannot listen on port $port: ${e.message}');
    return exitUnavailable;
  } on FileSystemException catch (e) {
    errors.writeln('Error: ${e.message}: ${e.path}');
    return exitIoError;
  }
}
