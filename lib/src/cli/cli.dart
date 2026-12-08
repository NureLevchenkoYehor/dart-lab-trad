import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:trad/src/cli/commands.dart';

/// The exit code of a successful run.
const exitSuccess = 0;

/// The exit code for invalid command-line arguments (`EX_USAGE` in BSD
/// `sysexits.h`).
const exitUsage = 64;

/// The exit code for input data in the wrong format (`EX_DATAERR`).
const exitDataError = 65;

/// The exit code for a file that cannot be read or written (`EX_IOERR`).
const exitIoError = 74;

/// Runs the `trad` command-line application with [arguments] and returns
/// its exit code.
///
/// Results are written to [out] and errors and diagnostics to [err], which
/// default to [stdout] and [stderr]. Errors are reported as a message with
/// an exit code rather than a stack trace: [exitUsage] for invalid
/// arguments, [exitDataError] for a malformed file and [exitIoError] for a
/// file that cannot be read or written.
Future<int> runCli(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
}) async {
  final output = out ?? stdout;
  final errors = err ?? stderr;
  final runner = TradCommandRunner(output, errors);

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
