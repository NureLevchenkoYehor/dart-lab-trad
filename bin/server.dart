import 'dart:io';

import 'package:trad/trad.dart';

/// Starts the HTTP service of the track catalog and sets the exit code.
///
/// The routes are implemented in `lib/src/server/`, so they can be tested.
Future<void> main(List<String> arguments) async {
  exitCode = await runServerCli(arguments);
}
