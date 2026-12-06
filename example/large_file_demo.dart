import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:trad/trad.dart';

/// The number of lines in the generated CSV file.
const _lineCount = 1000000;

/// The number of lines written to the file at once while generating it.
const _linesPerBatch = 10000;

/// The number of bytes in a mebibyte.
const _bytesPerMebibyte = 1024 * 1024;

/// Formats a number of [bytes] in mebibytes.
String _mebibytes(int bytes) =>
    '${(bytes / _bytesPerMebibyte).toStringAsFixed(1)} MiB';

/// Writes [_lineCount] lines of CSV to the file at [path], repeating the
/// sample rows.
///
/// The lines are written in batches, so the whole file is never built in
/// memory and does not distort the measurements that follow.
Future<void> _writeLargeCsv(String path) async {
  final file = await File(path).open(mode: FileMode.write);
  try {
    final batch = StringBuffer();
    for (var i = 0; i < _lineCount; i++) {
      batch.writeln(sampleTrackCsvRows[i % sampleTrackCsvRows.length]);
      if ((i + 1) % _linesPerBatch == 0) {
        await file.writeString(batch.toString());
        batch.clear();
      }
    }
    await file.writeString(batch.toString());
  } finally {
    await file.close();
  }
}

/// Counts the [lines] that [Track.tryFromCsv] can parse.
int _countParsed(Iterable<String> lines) =>
    lines.where((line) => Track.tryFromCsv(line) != null).length;

/// Prints how long a way of reading took and the peak memory of the process
/// so far.
void _report(String label, int parsed, Stopwatch stopwatch) {
  print(
    '$label: $parsed tracks parsed in ${stopwatch.elapsedMilliseconds} ms, '
    'peak memory ${_mebibytes(ProcessInfo.maxRss)}',
  );
}

/// Shows that reading a file through [readTextLines] does not load it into
/// memory, unlike [File.readAsLines].
///
/// The peak memory ([ProcessInfo.maxRss]) never goes down, so the file is
/// read line by line first and whole second.
///
/// Run it as a compiled executable:
///
/// ```sh
/// dart compile exe example/large_file_demo.dart -o build/large_file_demo
/// build/large_file_demo
/// ```
///
/// Under `dart run` the program is compiled in the same process, and the
/// memory of the compiler alone hides the difference.
Future<void> main() async {
  print('Peak memory at start: ${_mebibytes(ProcessInfo.maxRss)}');
  final directory = await Directory.systemTemp.createTemp('trad_large_file_');
  try {
    final path = p.join(directory.path, 'tracks.csv');
    await _writeLargeCsv(path);
    print(
      'Generated $_lineCount lines, ${_mebibytes(File(path).lengthSync())}',
    );
    print('Peak memory before reading: ${_mebibytes(ProcessInfo.maxRss)}');

    final streamed = Stopwatch()..start();
    var parsed = 0;
    await for (final line in readTextLines(path)) {
      if (Track.tryFromCsv(line) != null) parsed++;
    }
    _report('openRead pipeline', parsed, streamed);

    final whole = Stopwatch()..start();
    final lines = await File(path).readAsLines();
    _report('readAsLines', _countParsed(lines), whole);
  } finally {
    await directory.delete(recursive: true);
  }
}
