import 'dart:io';

import 'package:trad/trad.dart';

/// Runs the `trad` command-line application and sets the exit code.
///
/// The commands are implemented in `lib/src/cli/`, so they can be tested.
Future<void> main(List<String> arguments) async {
  exitCode = await runCli(arguments);
}
