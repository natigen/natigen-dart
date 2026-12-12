// The process boundary of the natigen-dart worker: stdin, stdout, exit code.
// Everything else lives in lib/src/worker/worker.dart so tests drive it in-process.
import 'dart:io';

import 'package:natigen_dart/natigen_dart.dart';

Future<void> main(List<String> args) async {
  final input = <int>[];
  await for (final chunk in stdin) {
    input.addAll(chunk);
  }
  final result = await runWorkerBytes(args, input);
  stdout.write(result.response);
  await stdout.flush();
  exitCode = result.exitCode;
}
