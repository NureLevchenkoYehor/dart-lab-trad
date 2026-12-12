import 'dart:async';
import 'dart:io';

/// The error number of a write to a pipe without a reader: `EPIPE` on Linux
/// and macOS, `ERROR_NO_DATA` on Windows.
final _brokenPipeErrorCode = Platform.isWindows ? 232 : 32;

/// The error number of a write to a full disk (`ENOSPC` on Linux); no system
/// uses it for a broken pipe.
const _noSpaceErrorCode = 28;

/// The error that standard output reports when the reader of its pipe has
/// gone away, as in `trad list | head -1`.
final brokenPipe = FileSystemException(
  'writeFrom failed',
  '',
  OSError('Broken pipe', _brokenPipeErrorCode),
);

/// The error that standard output reports when it goes to a full disk.
final noSpaceLeft = FileSystemException(
  'writeFrom failed',
  '',
  const OSError('No space left on device', _noSpaceErrorCode),
);

/// A consumer that fails like standard output that can no longer be
/// written: every write fails, and the first failure is reported as
/// [error].
///
/// Like the consumer behind `stdout`, it reports the failure only through
/// the future returned by [addStream], never to the code that writes.
class FailingOutput implements StreamConsumer<List<int>> {
  /// Creates a consumer whose writes fail with [error].
  FailingOutput(this.error);

  /// The error of the first failed write.
  final FileSystemException error;

  @override
  Future<void> addStream(Stream<List<int>> stream) {
    final failed = Completer<void>();
    stream.listen((_) {
      if (!failed.isCompleted) failed.completeError(error);
    });
    return failed.future;
  }

  @override
  Future<void> close() async {}
}
