/// The natigen worker: natigen-dart has no command line of its own.
/// natigen-cli starts it as `natigen-dart --worker`, writes one JSON request to
/// stdin and reads one JSON response from stdout. The contract is natigen-cli's
/// docs/contract.md; the schemas are vendored in `contract/`.
library;

import 'dart:convert';
import 'dart:io';

import '../cli/runner.dart' show generateForWorker;
import '../config/config.dart';
import '../deps/maven.dart';
import '../deps/npm.dart';
import '../deps/nuget.dart';

/// The worker contract version this module speaks.
const contractVersion = 1;

/// The only argument natigen-dart accepts.
const workerFlag = '--worker';

/// Exit codes from the contract table.
abstract final class WorkerExit {
  static const ok = 0;
  static const badRequest = 2;
  static const unsupported = 3;
  static const parseError = 4;
  static const libclang = 5;
  static const io = 6;
  static const environment = 7;
  static const internal = 70;
}

/// Generates every file for [config], keyed by its path relative to [root].
typedef Generate = Future<Map<String, String>> Function(
  NatigenDartConfig config,
  String root,
);

/// The process exit code and the response document (one LF-terminated line).
final class WorkerResult {
  WorkerResult(this.exitCode, this.response);

  final int exitCode;
  final String response;
}

/// Runs one request given as raw stdin bytes. Never throws.
Future<WorkerResult> runWorkerBytes(
  List<String> args,
  List<int> input, {
  Generate generate = generateForWorker,
}) async {
  // utf8.decode strips a leading BOM, so validate it on the wire first.
  if (input.length >= 3 &&
      input[0] == 0xef &&
      input[1] == 0xbb &&
      input[2] == 0xbf) {
    return _fail(
      WorkerExit.badRequest,
      'the request starts with a byte order mark',
    );
  }
  final String text;
  try {
    text = utf8.decode(input);
  } on FormatException {
    return _fail(WorkerExit.badRequest, 'the request is not valid UTF-8');
  }
  return runWorker(args, text, generate: generate);
}

/// Runs one request. Never throws: every failure is an exit code from the
/// contract table plus an error diagnostic.
Future<WorkerResult> runWorker(
  List<String> args,
  String input, {
  Generate generate = generateForWorker,
}) async {
  if (args.length != 1 || args.single != workerFlag) {
    return _fail(
      WorkerExit.badRequest,
      'natigen-dart has no command line; natigen-cli starts it with $workerFlag',
    );
  }
  if (input.startsWith('\uFEFF')) {
    return _fail(
      WorkerExit.badRequest,
      'the request starts with a byte order mark',
    );
  }
  final Object? doc;
  try {
    doc = jsonDecode(input);
  } on FormatException catch (e) {
    return _fail(
      WorkerExit.badRequest,
      'the request is not JSON: ${e.message}',
    );
  }
  if (doc is! Map<String, Object?>) {
    return _fail(WorkerExit.badRequest, 'the request is not a JSON object');
  }
  final version = doc['contract_version'];
  if (version != contractVersion) {
    return _fail(
      WorkerExit.badRequest,
      version == null
          ? 'missing required field contract_version'
          : 'contract_version $version is not supported; natigen-dart speaks $contractVersion',
    );
  }
  final baseDir = doc['base_dir'];
  if (baseDir is! String || !_isAbsolute(baseDir) || baseDir.contains(r'\')) {
    return _fail(
      WorkerExit.badRequest,
      'base_dir must be an absolute path with forward slashes',
    );
  }
  final config = Map.of(doc)
    ..remove('contract_version')
    ..remove('base_dir');
  final NatigenDartConfig parsed;
  try {
    // JSON is YAML, so the request goes through the same schema checks as natigen_dart.yaml.
    parsed = loadNatigenDartConfig(jsonEncode(config));
  } on ConfigException catch (e) {
    return _fail(WorkerExit.badRequest, e.toString());
  }
  final Map<String, String> files;
  try {
    files = await generate(parsed, baseDir);
  } on ProcessException catch (e) {
    return _fail(
      WorkerExit.environment,
      'cannot run ${e.executable}: ${e.message}',
    );
  } on MavenException catch (e) {
    return _fail(WorkerExit.environment, e.message);
  } on NpmException catch (e) {
    return _fail(WorkerExit.environment, e.message);
  } on NugetException catch (e) {
    return _fail(WorkerExit.environment, e.message);
  } on FileSystemException catch (e) {
    return _fail(WorkerExit.io, '${e.message}: ${e.path}');
  } on ConfigException catch (e) {
    return _fail(WorkerExit.unsupported, e.toString());
  } catch (e) {
    return _fail(WorkerExit.internal, 'internal error: $e');
  }
  final out = <Map<String, Object?>>[];
  for (final MapEntry(key: path, value: content) in files.entries) {
    final slashed = path.replaceAll(r'\', '/');
    if (slashed.isEmpty ||
        _isAbsolute(slashed) ||
        slashed.split('/').any((s) => s.isEmpty || s == '.' || s == '..')) {
      return _fail(
        WorkerExit.internal,
        'generated path $path escapes base_dir',
      );
    }
    out.add({'path': slashed, 'content': content.replaceAll('\r\n', '\n')});
  }
  out.sort((a, b) => (a['path'] as String).compareTo(b['path'] as String));
  return _respond(WorkerExit.ok, out, const []);
}

bool _isAbsolute(String p) =>
    p.startsWith('/') || RegExp(r'^[A-Za-z]:/').hasMatch(p);

WorkerResult _fail(int code, String message) => _respond(code, const [], [
  {'severity': 'error', 'message': message},
]);

WorkerResult _respond(
  int code,
  List<Map<String, Object?>> files,
  List<Map<String, Object?>> diagnostics,
) => WorkerResult(
  code,
  '${jsonEncode({'contract_version': contractVersion, 'files': files, 'diagnostics': diagnostics})}\n',
);
