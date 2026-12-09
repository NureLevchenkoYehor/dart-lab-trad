import 'dart:async';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:http/http.dart' as http;
import 'package:trad/src/cli/commands.dart';
import 'package:trad/src/net/itunes_search.dart';

/// The exit code of a successful run.
const exitSuccess = 0;

/// The exit code for invalid command-line arguments (`EX_USAGE` in BSD
/// `sysexits.h`).
const exitUsage = 64;

/// The exit code for input data in the wrong format (`EX_DATAERR`).
const exitDataError = 65;

/// The exit code for a remote service that cannot be reached or refuses a
/// request (`EX_UNAVAILABLE`).
const exitUnavailable = 69;

/// The exit code for a file that cannot be read or written (`EX_IOERR`).
const exitIoError = 74;

/// Runs the `trad` command-line application with [arguments] and returns
/// its exit code.
///
/// Results are written to [out] and errors and diagnostics to [err], which
/// default to [stdout] and [stderr]. Errors are reported as a message with
/// an exit code rather than a stack trace: [exitUsage] for invalid
/// arguments, [exitDataError] for a malformed file or response,
/// [exitUnavailable] for a remote service that cannot be reached or answers
/// with an error status, and [exitIoError] for a file that cannot be read or
/// written.
///
/// Network requests use clients made by [createHttpClient]; tests pass a
/// fake client so that no real request is sent.
Future<int> runCli(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
  http.Client Function() createHttpClient = http.Client.new,
}) async {
  final output = out ?? stdout;
  final errors = err ?? stderr;
  final runner = TradCommandRunner(
    output,
    errors,
    createHttpClient: createHttpClient,
  );

  try {
    return await runner.run(arguments) ?? exitSuccess;
  } on UsageException catch (e) {
    errors
      ..writeln(e.message)
      ..writeln()
      ..writeln(e.usage);
    return exitUsage;
  } on FormatException catch (e) {
    errors.writeln('Error: ${e.message}');
    return exitDataError;
  } on http.ClientException catch (e) {
    // When the network itself fails, the exception is also a
    // SocketException that carries the reason given by the system.
    final reason = switch (e) {
      SocketException(osError: final osError?) => ' (${osError.message})',
      _ => '',
    };
    errors.writeln('Error: cannot reach ${_host(e.uri)}: ${e.message}$reason');
    return exitUnavailable;
  } on TimeoutException catch (e) {
    errors.writeln('Error: no response within ${e.duration?.inSeconds} s');
    return exitUnavailable;
  } on HttpStatusException catch (e) {
    final reason = e.reasonPhrase == null ? '' : ' ${e.reasonPhrase}';
    errors.writeln(
      'Error: ${e.uri.host} answered with status ${e.statusCode}$reason',
    );
    return exitUnavailable;
  } on FileSystemException catch (e) {
    errors.writeln('Error: ${_describeFileError(e)}');
    return exitIoError;
  }
}

/// Describes [error] as its message, the path and the reason given by the
/// operating system.
String _describeFileError(FileSystemException error) {
  final description = StringBuffer(error.message);
  if (error.path case final path?) {
    description.write(': $path');
  }
  if (error.osError case final osError?) {
    description.write(' (${osError.message})');
  }
  return description.toString();
}

/// Names the server at [uri] for an error message.
String _host(Uri? uri) => uri?.host ?? 'the server';
