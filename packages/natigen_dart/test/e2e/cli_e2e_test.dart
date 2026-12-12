/// The command line as a user runs it: the executable `release.yml` ships
/// (`dart build cli`, renamed to `natigen-dart`), spawned in a throwaway
/// package, with nothing injected.
///
/// `test/cli/cli_test.dart` drives `runNatigenDart` in-process and checks each
/// command on its own. This suite is the other half: one project taken from
/// `init` to a generated package that analyzes clean and whose binding is
/// called against a real library, plus the ways a user's input fails, read
/// from the process's exit code and stderr. Generation needs libclang (ffigen);
/// the call needs a C compiler and skips without one.
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io' as io;

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final _root = p.dirname(p.dirname(io.Directory.current.path));

const _header = '''
#ifndef EXAMPLE_H
#define EXAMPLE_H
#include <stdint.h>

/// Adds two numbers.
int32_t example_add(int32_t a, int32_t b);

typedef struct example_point { double x; double y; } example_point;

/// Distance of [p] from the origin.
double example_norm(example_point p);

#endif
''';

const _source = '''
#include <math.h>
#include "example.h"

int32_t example_add(int32_t a, int32_t b) { return a + b; }
double example_norm(example_point p) { return sqrt(p.x * p.x + p.y * p.y); }
''';

/// Constructs ffigen 22 cannot express in dart:ffi. None of them may vanish
/// without a marker (rule 3).
const _unsupported = '''
#include <stdint.h>
long double example_ld(long double x);
int32_t example_sum(int32_t n, ...);
struct example_bits { unsigned a : 3; unsigned b : 5; };
void example_bits_use(struct example_bits b);
''';

/// The executable, built once for the whole suite.
late final String _cli;

typedef _Run = ({int code, String out, String err});

Future<_Run> _run(
  String directory,
  List<String> args, {
  Map<String, String>? environment,
}) async {
  final result = await io.Process.run(
    _cli,
    args,
    workingDirectory: directory,
    environment: environment,
  );
  return (
    code: result.exitCode,
    out: '${result.stdout}',
    err: '${result.stderr}',
  );
}

/// A package that depends on the runtime from this checkout, so `dart pub get
/// --offline` resolves it from the workspace's cache.
String _package() {
  final dir = io.Directory.systemTemp.createTempSync('natigen_dart_e2e_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final runtime = p.join(_root, 'packages', 'natigen_dart_runtime');
  io.File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('''
name: demo
publish_to: none
environment:
  sdk: ^3.13.0
dependencies:
  natigen_dart_runtime:
    path: ${runtime.replaceAll(r'\', '/')}
''');
  return dir.path;
}

void _write(String dir, String path, String content) =>
    io.File(p.join(dir, path))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);

/// [path] with `/` separators on every host, so expectations written with
/// forward slashes hold on Windows too.
String _posix(String path) => p.posix.joinAll(p.split(path));

/// Every file under `lib/`, so two runs can be compared byte for byte.
Map<String, List<int>> _generated(String dir) => {
  for (final file
      in io.Directory(p.join(dir, 'lib')).listSync(recursive: true).toList()
        ..sort((a, b) => a.path.compareTo(b.path)))
    if (file is io.File)
      _posix(p.relative(file.path, from: dir)): file.readAsBytesSync(),
};

Future<String?> _compiler() async {
  for (final candidate in ['cc', 'clang', 'gcc']) {
    final ok = await io.Process.run(candidate, [
      '--version',
    ]).then((r) => r.exitCode == 0, onError: (_) => false);
    if (ok) return candidate;
  }
  return null;
}

void main() {
  setUpAll(() async {
    final out = io.Directory.systemTemp.createTempSync('natigen_dart_bundle_');
    addTearDown(() => out.deleteSync(recursive: true));
    final built = await io.Process.run(io.Platform.resolvedExecutable, [
      'build',
      'cli',
      '--target',
      p.join('bin', 'natigen_dart.dart'),
      '--output',
      out.path,
    ], workingDirectory: p.join(_root, 'packages', 'natigen_dart'));
    expect(built.exitCode, 0, reason: '${built.stdout}\n${built.stderr}');
    // What release.yml does to the bundle before packing it.
    final exe = io.Platform.isWindows ? '.exe' : '';
    final bin = p.join(out.path, 'bundle', 'bin');
    final target = p.join(bin, 'natigen-dart$exe');
    if (io.Platform.isLinux) {
      // The Linux launcher loads lib/libdartaot<its own name>.so, so a renamed
      // copy cannot start; a symlink resolves to the real name.
      io.Link(target).createSync('natigen_dart');
    } else {
      io.File(p.join(bin, 'natigen_dart$exe')).renameSync(target);
    }
    _cli = target;
  });

  group('init → generate → verify → analyze', () {
    test('the C template becomes a package that analyzes clean and calls '
        'into the library', () async {
      final dir = _package();

      final init = await _run(dir, ['init']);
      expect(init.code, 0, reason: init.err);
      expect(init.out, 'natigen_dart.yaml\nnatigen_dart.schema.json\n');
      final config = io.File(p.join(dir, 'natigen_dart.yaml'));
      expect(
        config.readAsStringSync(),
        startsWith(
          '# yaml-language-server: \$schema=natigen_dart.schema.json\n',
        ),
      );
      expect(
        jsonDecode(
          io.File(p.join(dir, 'natigen_dart.schema.json')).readAsStringSync(),
        ),
        containsPair('title', 'Natigen Dart configuration'),
      );
      _write(dir, 'third_party/example/include/example.h', _header);
      _write(dir, 'third_party/example/example.c', _source);

      final first = await _run(dir, ['generate']);
      expect(first.code, 0, reason: first.err);
      expect(
        first.out.split('\n').where((l) => l.isNotEmpty).map(_posix),
        unorderedEquals([
          'lib/src/generated/linux/c.g.dart',
          'lib/demo.dart',
          'lib/demo_io.g.dart',
        ]),
      );
      final once = _generated(dir);

      // Deterministic generation (rule 6): a second run rewrites nothing, and
      // the check mode agrees without writing.
      final second = await _run(dir, ['generate']);
      expect(second.code, 0, reason: second.err);
      expect(_generated(dir), once);
      final check = await _run(dir, ['generate', '--check']);
      expect(check.code, 0, reason: check.err);

      // Nothing generated may point at the old name.
      for (final MapEntry(key: path, value: bytes) in once.entries) {
        expect(
          utf8.decode(bytes).toLowerCase(),
          isNot(contains('bindsmith')),
          reason: path,
        );
      }

      final binding = utf8.decode(once['lib/src/generated/linux/c.g.dart']!);
      expect(binding, startsWith('// GENERATED BY natigen-dart'));
      expect(
        binding,
        contains(
          '@ffi.Native<ffi.Int32 Function(ffi.Int32, ffi.Int32)>()\n'
          'external int example_add(int a, int b);',
        ),
      );
      expect(binding, contains('final class example_point extends ffi.Struct'));
      final facade = utf8.decode(once['lib/demo_io.g.dart']!);
      expect(
        facade,
        contains(
          "import 'package:natigen_dart_runtime/natigen_dart_runtime.dart';",
        ),
      );
      expect(facade, contains('int example_add(int a, int b) =>'));
      expect(facade, contains('double example_norm(example_point p) =>'));
      expect(facade, contains('@NatigenDartVerify('));

      // The IR the facade was built from, as `dump` prints it.
      final dump = await _run(dir, ['dump']);
      expect(dump.code, 0, reason: dump.err);
      final linux =
          (jsonDecode(dump.out) as Map<String, Object?>)['linux'] as List;
      final add = linux.cast<Map<String, Object?>>().singleWhere(
        (d) => d['name'] == 'example_add',
      );
      expect(add['kind'] ?? 'function', 'function');
      expect(jsonEncode(add['returns']), contains('int'));
      expect(
        (add['params'] as List).map((q) => (q as Map<String, Object?>)['name']),
        ['a', 'b'],
      );

      // A struct the facade lays out on the Dart heap carries a marker, and
      // verify does not pass until a human answers it.
      final unanswered = await _run(dir, ['verify']);
      expect(unanswered.code, 1);
      expect(unanswered.err, contains('1 marker(s) still need a human'));
      expect(unanswered.err, contains('example_point is laid out'));
      // The answer is an `ack` on the symbol, and verify stays strict. The
      // marker is also what the facade emitter reads to lay the struct out,
      // so after regenerating it must still compile (the analyze below).
      expect(config.readAsStringSync(), isNot(contains('fixups:')));
      config.writeAsStringSync(
        '${config.readAsStringSync()}'
        'fixups:\n'
        '  - match: { symbol: "example_point.*" }\n'
        '    ack: true\n',
      );
      final regenerated = await _run(dir, ['generate']);
      expect(regenerated.code, 0, reason: regenerated.err);
      final verify = await _run(dir, ['verify']);
      expect(verify.code, 0, reason: '${verify.out}\n${verify.err}');
      expect(verify.err, isNot(contains('example_point is laid out')));
      expect(verify.out, isNot(contains('warned about')));
      final explained = await _run(dir, ['explain', 'example_point']);
      expect(
        explained.out,
        contains('acknowledged  example_point is laid out'),
      );

      final get = await io.Process.run(io.Platform.resolvedExecutable, [
        'pub',
        'get',
        '--offline',
      ], workingDirectory: dir);
      expect(get.exitCode, 0, reason: '${get.stdout}\n${get.stderr}');
      final analyze = await io.Process.run(io.Platform.resolvedExecutable, [
        'analyze',
        '--fatal-infos',
        'lib',
      ], workingDirectory: dir);
      expect(analyze.exitCode, 0, reason: '${analyze.stdout}');

      final compiler = await _compiler();
      if (compiler == null || io.Platform.isWindows) {
        markTestSkipped('no C compiler for a shared library on this host');
        return;
      }
      final library = p.join(
        dir,
        io.Platform.isMacOS ? 'libexample.dylib' : 'libexample.so',
      );
      final built = await io.Process.run(compiler, [
        '-shared',
        '-fPIC',
        '-I',
        p.join(dir, 'third_party/example/include'),
        p.join(dir, 'third_party/example/example.c'),
        '-lm',
        '-o',
        library,
      ]);
      expect(built.exitCode, 0, reason: '${built.stderr}');
      _write(dir, 'bin/smoke.dart', '''
import 'dart:ffi';
import 'dart:io';

import 'package:demo/demo.dart';

void main(List<String> args) {
  // `@Native` falls back to the process, and opening puts the symbols there.
  DynamicLibrary.open(args.single);
  stdout.writeln(example_add(2, 3));
  stdout.writeln(example_norm(example_point(x: 3, y: 4)));
}
''');
      final smoke = await io.Process.run(
        io.Platform.resolvedExecutable,
        ['run', 'bin/smoke.dart', library],
        workingDirectory: dir,
        // dlopen is private on Linux, where the process lookup cannot see it.
        environment: {if (io.Platform.isLinux) 'LD_PRELOAD': library},
      );
      expect(smoke.exitCode, 0, reason: '${smoke.stdout}\n${smoke.stderr}');
      expect(smoke.stdout, '5\n5.0\n');
    });
  });

  group('a construct the C driver cannot bind is reported, not dropped', () {
    test('long double, a struct by value with bit-fields, varargs', () async {
      final dir = _package();
      _write(dir, 'odd.h', _unsupported);
      _write(dir, 'natigen_dart.yaml', '''
name: demo
output: lib/src/generated
facade:
  library: lib/demo.dart
platforms:
  linux:
    driver: c
    headers: [odd.h]
    include: { functions: ["example_*"], structs: ["example_*"] }
''');
      final generate = await _run(dir, ['generate']);
      expect(generate.code, 0, reason: generate.err);

      final ld = await _run(dir, ['explain', 'example_ld']);
      expect(ld.code, 0, reason: ld.err);
      expect(ld.out, contains('dropped  ffigen could not bind this function'));
      expect(ld.out, contains('unsupported return type or parameter type'));
      final byValue = await _run(dir, ['explain', 'example_bits_use']);
      expect(byValue.out, contains('dropped  ffigen could not bind'));
      final bits = await _run(dir, ['explain', 'example_bits']);
      expect(bits.out, contains('verify  ffigen removed every field'));

      final facade = io.File(p.join(dir, 'lib', 'demo_io.g.dart'))
          .readAsStringSync();
      expect(facade, contains('Not emitted by the facade'));
      expect(facade, contains('linux example_ld — ffigen could not bind'));

      final verify = await _run(dir, ['verify']);
      expect(verify.code, 1);
      expect(verify.err, contains('2 marker(s) still need a human'));
      expect(verify.err, contains('variadic'));
      expect(verify.err, contains('ffigen removed every field'));
    });
  });

  group('input that cannot work fails with a reason and a sysexits code', () {
    late String dir;
    setUp(() => dir = _package());

    test('an unknown command is a usage error (64)', () async {
      final run = await _run(dir, ['frobnicate']);
      expect(run.code, 64);
      expect(run.err, contains('Could not find a command named "frobnicate"'));
      expect(run.err, contains('Usage: natigen-dart <command>'));
    });

    test('no configuration is a missing input (66)', () async {
      final run = await _run(dir, ['generate']);
      expect(run.code, 66);
      expect(
        run.err,
        'natigen-dart: no natigen_dart.yaml; '
        'run "natigen-dart init" to write one\n',
      );
    });

    test(
      'YAML that does not parse is unusable data (65), with a position',
      () async {
        _write(dir, 'natigen_dart.yaml', 'name: [demo\n');
        final run = await _run(dir, ['generate']);
        expect(run.code, 65);
        expect(run.err, contains('line 2, column 1 of natigen_dart.yaml'));
        expect(run.err, contains("expected ',' or ']'"));
      },
    );

    test('a driver that does not exist is unusable data (65)', () async {
      _write(
        dir,
        'natigen_dart.yaml',
        'name: demo\noutput: lib/src/generated\n'
            'platforms:\n  linux:\n    driver: rust\n',
      );
      final run = await _run(dir, ['generate']);
      expect(run.code, 65);
      expect(run.err, contains('line 5, column 13 of natigen_dart.yaml'));
      expect(run.err, contains('"rust" is not one of c, objc, swift'));
    });

    test(
      'a missing tool fails generation (70) and says what to install',
      () async {
        _write(dir, 'demo.h', 'int demo(void);\n');
        _write(dir, 'natigen_dart.yaml', '''
name: demo
output: lib/src/generated
platforms:
  linux:
    driver: c
    headers: [demo.h]
    deps: { pkg_config: [zlib] }
''');
        final empty = io.Directory.systemTemp.createTempSync(
          'natigen_dart_path_',
        );
        addTearDown(() => empty.deleteSync(recursive: true));
        final run = await _run(
          dir,
          ['generate'],
          environment: {'PATH': empty.path},
        );
        expect(run.code, 70);
        expect(
          run.err,
          startsWith(
            'natigen-dart: pkg-config is not installed or not on PATH',
          ),
        );
        expect(run.err, contains('Install pkg-config'));
      },
    );
  });

  group('a project from before the rename', () {
    late String dir;
    setUp(() => dir = _package());

    const config =
        'name: demo\noutput: lib/src/generated\n'
        'platforms:\n  linux:\n    driver: c\n    headers: [demo.h]\n';

    for (final command in ['generate', 'verify', 'doctor', 'resolve']) {
      test('bindsmith.yaml is refused by $command with the rename', () async {
        _write(dir, 'bindsmith.yaml', config);
        final run = await _run(dir, [command]);
        expect(run.code, 65, reason: run.err);
        expect(
          run.err,
          'natigen-dart: this project still uses the names from before the '
          'rename from bindsmith; run "git mv bindsmith.yaml '
          'natigen_dart.yaml", then "natigen-dart generate" (see '
          'docs/upgrading.md)\n',
        );
      });
    }

    test('bindsmith.lock beside the new config is refused too', () async {
      _write(dir, 'natigen_dart.yaml', config);
      _write(dir, 'bindsmith.lock', 'version: 1\n');
      final run = await _run(dir, ['generate']);
      expect(run.code, 65);
      expect(
        run.err,
        contains('run "git mv bindsmith.lock natigen_dart.lock"'),
      );
    });

    test('after the renames the project generates', () async {
      _write(dir, 'demo.h', 'int demo_one(void);\n');
      _write(dir, 'bindsmith.yaml', config);
      io.File(p.join(dir, 'bindsmith.yaml'))
          .renameSync(p.join(dir, 'natigen_dart.yaml'));
      final run = await _run(dir, ['generate']);
      expect(run.code, 0, reason: run.err);
      expect(_posix(run.out), contains('lib/src/generated/linux/c.g.dart'));
    });
  });
}
