import 'dart:async';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:http/http.dart' as http;
import 'package:trad/src/cli/commands.dart';
import 'package:trad/src/cli/exit_codes.dart';
import 'package:trad/src/cli/output_guard.dart';
import 'package:trad/src/net/itunes_search.dart';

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
/// A failed write to [out] does not crash the program. If the output goes
/// to a pipe whose reader has exited, as in `trad list | head -1`, the run
/// ends with [exitBrokenPipe] and no message; any other failed write, such
/// as to a full disk, is reported on [err] and gives [exitIoError]. To learn
/// whether every write succeeded, [out] is closed at the end of the run
/// when it is an [IOSink], such as [stdout].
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

  final guard = OutputGuard(output, errors);
  return guard.close(await _runCommand(runner, arguments, errors));
}

/// Runs the command chosen by [arguments] and returns its exit code,
/// reporting failures on [errors].
Future<int> _runCommand(
  TradCommandRunner runner,
  List<String> arguments,
  StringSink errors,
) async {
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
    errors.writeln('Error: ${describeFileError(e)}');
    return exitIoError;
  }
}

/// Names the server at [uri] for an error message.
String _host(Uri? uri) => uri?.host ?? 'the server';
