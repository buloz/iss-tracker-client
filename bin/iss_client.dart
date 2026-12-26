import 'dart:io';

import 'package:iss_tracker_client/iss_tracker_client.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await runCli(
    arguments,
    environment: Platform.environment,
    err: stderr.writeln,
  );
}
