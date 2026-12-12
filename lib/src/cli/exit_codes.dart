/// The exit codes of `trad` and `bin/server.dart`.
///
/// The codes for errors follow BSD `sysexits.h`, except [exitBrokenPipe].
library;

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

/// The exit code for a file or output that cannot be read or written
/// (`EX_IOERR`).
const exitIoError = 74;

/// The exit code when the reader of the output has gone away: 128 plus the
/// number of `SIGPIPE` (13), the status of a program killed by that signal.
///
/// The Dart VM does not die from `SIGPIPE`; a write to such a pipe fails
/// instead, so the program has to exit with this status itself. Scripts
/// that use `set -o pipefail` then still see that the output was cut short.
const exitBrokenPipe = 141;
