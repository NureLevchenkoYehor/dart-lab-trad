import 'package:trad/trad.dart';

/// The artist whose report the entry point prints.
const _reportArtist = 'Frizk';

/// Prints a report on the sample catalog.
///
/// The demonstrations of Laboratory Works 2 and 3 are in `example/`.
void main() {
  print(formatArtistReport(validSampleTracks(), _reportArtist));
}
