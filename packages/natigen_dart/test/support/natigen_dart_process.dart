// Test-only process entry for the natigen-dart command layer. natigen-dart ships
// no command line (bin/natigen_dart.dart is the worker); the few CLI tests that
// need a separate process (jnigen resolves package:jni from the process's
// package config) run this file instead. It is not an executable of the package.
import 'dart:io';

import 'package:natigen_dart/natigen_dart.dart';

Future<void> main(List<String> args) async {
  exitCode = await runNatigenDart(args, out: stdout, err: stderr);
}
