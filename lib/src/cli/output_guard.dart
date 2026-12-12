import 'dart:io';

import 'package:trad/src/cli/exit_codes.dart';

/// The `errno` of a write to a pipe without a reader (`EPIPE`) on Linux and
/// macOS.
const _posixBrokenPipe = 32;

/// The Windows error for a write to a pipe whose other end was closed
/// (`ERROR_BROKEN_PIPE`).
const _windowsBrokenPipe = 109;

/// The Windows error for a write to a pipe that is being closed
/// (`ERROR_NO_DATA`).
const _windowsPipeClosing = 232;

/// Keeps failed writes to the output and error sinks from crashing the
/// program.
///
/// An [IOSink] such as [stdout] does not throw when a write fails: the
/// error completes [IOSink.done] instead, for example when the output goes
/// to a pipe whose reader has exited, as in `trad list | head -1`, or to a
/// full disk. If nothing listens to that future, the error is unhandled and
/// stops the program with a stack trace. The guard listens to it from the
/// start, for both sinks.
///
/// A pipe whose reader has gone away is the reader's way of saying that it
/// has read enough, so it is not reported. Any other failed write to the
/// output is reported on the error sink. A failed write to the error sink
/// cannot be reported anywhere and is ignored.
final class OutputGuard {
  /// Starts watching [output] and [errors].
  ///
  /// A [StringSink] that is not an [IOSink], such as a [StringBuffer] in
  /// tests, cannot fail this way and is not watched.
  OutputGuard(this._output, StringSink errors) {
    if (errors is IOSink) {
      errors.done.ignore();
    }
    if (_output case final IOSink output) {
      output.done
          .then<void>(
            (_) {},
            onError: (Object error) {
              if (!isBrokenPipe(error)) {
                errors.writeln(
                  'Error: cannot write the output: ${_describe(error)}',
                );
              }
            },
          )
          .ignore();
    }
  }

  final StringSink _output;

  /// Closes the output and returns [code], or the exit code for a
  /// failed write if one happened: [exitBrokenPipe] or [exitIoError].
  ///
  /// Closing an [IOSink] completes once every write has reached the
  /// operating system and fails with the error of a write that failed, so
  /// the result does not depend on when that error was reported.
  Future<int> close(int code) async {
    if (_output case final IOSink output) {
      try {
        await output.close();
      } on FileSystemException catch (e) {
        return isBrokenPipe(e) ? exitBrokenPipe : exitIoError;
      }
    }
    return code;
  }

  static String _describe(Object error) =>
      error is FileSystemException ? describeFileError(error) : '$error';
}

/// Whether [error] is a write to a pipe whose reader has gone away.
///
/// The error numbers differ between systems: on Windows, 32 means a
/// sharing violation, not a broken pipe.
bool isBrokenPipe(Object error) {
  if (error is! FileSystemException) return false;
  final code = error.osError?.errorCode;
  return Platform.isWindows
      ? code == _windowsBrokenPipe || code == _windowsPipeClosing
      : code == _posixBrokenPipe;
}

/// Describes [error] as its message, the path, if there is one, and the
/// reason given by the operating system.
String describeFileError(FileSystemException error) {
  final description = StringBuffer(error.message);
  if (error.path case final path? when path.isNotEmpty) {
    description.write(': $path');
  }
  if (error.osError case final osError?) {
    description.write(' (${osError.message})');
  }
  return description.toString();
}
