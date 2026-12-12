import 'dart:convert';
import 'dart:io';

import 'package:natigen_dart/natigen_dart.dart' hide Platform;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

String request(String platforms, {String extra = '', Object version = 1}) =>
    '{"contract_version":$version,"base_dir":"/work/sdk","name":"z","output":"lib/src/generated",$extra"platforms":$platforms}';

Future<(int, Map<String, Object?>)> run(
  String input, {
  List<String> args = const ['--worker'],
  Generate? generate,
}) async {
  final result = await runWorker(
    args,
    input,
    generate:
        generate ??
        (config, root) async => {
          'lib/src/generated/${config.name}.dart': 'x\r\n',
        },
  );
  expect(result.response, endsWith('\n'));
  expect(result.response.indexOf('\n'), result.response.length - 1);
  final doc = jsonDecode(result.response) as Map<String, Object?>;
  expect(doc['contract_version'], 1);
  if (result.exitCode != 0) {
    expect(doc['files'], isEmpty);
    expect(((doc['diagnostics'] as List).first as Map)['severity'], 'error');
  }
  return (result.exitCode, doc);
}

void main() {
  const linuxC = '{"linux":{"driver":"c","headers":["include/z.h"]}}';

  test('valid request returns the generated files with LF endings', () async {
    String? seenRoot;
    final (code, doc) = await run(
      request(linuxC),
      generate: (config, root) async {
        seenRoot = root;
        return {
          r'lib\src\generated\z.dart': 'a\r\nb\n',
          'hook/build.dart': 'h\n',
        };
      },
    );
    expect(code, 0);
    expect(seenRoot, '/work/sdk');
    expect(doc['files'], [
      {'path': 'hook/build.dart', 'content': 'h\n'},
      {'path': 'lib/src/generated/z.dart', 'content': 'a\nb\n'},
    ]);
  });

  test('facade, fixups and verify are supported, not refused', () async {
    final (code, _) = await run(
      request(
        linuxC,
        extra: '"facade":{"unsupported":"throw"},"fixups":[{"match":{"symbol":"z_*"},"hide":true}],"verify":{"markers":"warn"},',
      ),
    );
    expect(code, 0);
  });

  final bad = {
    'invalid json': '{',
    'empty': '',
    'not an object': '[]',
    'bom': '\uFEFF${request(linuxC)}',
    'wrong contract_version': request(linuxC, version: 2),
    'missing contract_version':
        '{"base_dir":"/w","name":"z","output":"o","platforms":{}}',
    'relative base_dir': '{"contract_version":1,"base_dir":"w","name":"z","output":"o","platforms":{}}',
    'missing name':
        '{"contract_version":1,"base_dir":"/w","output":"o","platforms":{}}',
    'unknown field': request(linuxC, extra: '"extra":1,'),
    'unknown driver': request('{"linux":{"driver":"rust"}}'),
    'deep nesting': '[' * 100000,
    'huge garbage': 'x' * (4 << 20),
  };
  for (final MapEntry(key: name, value: input) in bad.entries) {
    test('bad request exits 2: $name', () async {
      expect((await run(input)).$1, 2);
    });
  }

  test('anything but --worker is refused', () async {
    for (final args in [
      <String>[],
      ['generate'],
      ['--worker', 'x'],
      ['--help'],
    ]) {
      expect((await run(request(linuxC), args: args)).$1, 2, reason: '$args');
    }
  });

  test('a raw UTF-8 BOM is rejected before generation', () async {
    final result = await runWorkerBytes(
      ['--worker'],
      [0xef, 0xbb, 0xbf, ...utf8.encode(request(linuxC))],
      generate: (_, _) async => {'binding.g.dart': 'an example'},
    );
    expect(result.exitCode, WorkerExit.badRequest);
    expect(result.response, contains('byte order mark'));
  });

  test('invalid UTF-8 exits 2', () async {
    final result = await runWorkerBytes(['--worker'], [0x7b, 0xff, 0x7d]);
    expect(result.exitCode, 2);
  });

  test('generator failures map to the contract table', () async {
    Future<int> codeOf(Object error) async =>
        (await run(request(linuxC), generate: (c, r) async => throw error)).$1;
    expect(await codeOf(const ProcessException('clang', [])), 7);
    expect(await codeOf(const FileSystemException('cannot read', '/x')), 6);
    expect(await codeOf(StateError('boom')), 70);
  });

  test('a generated path that escapes base_dir is an internal error', () async {
    final (code, _) = await run(
      request(linuxC),
      generate: (c, r) async => {'../x': ''},
    );
    expect(code, 70);
  });

  test(
    'vendored contract schema is the natigen_dart schema plus the envelope',
    () {
      final root = p.normalize(p.join(Directory.current.path, '..', '..'));
      Map<String, Object?> read(String path) =>
          jsonDecode(File(p.join(root, path)).readAsStringSync())
              as Map<String, Object?>;
      final contract = read('contract/request.schema.json');
      final own = read('schema/natigen_dart.schema.json');
      final props = Map.of(contract['properties'] as Map)
        ..remove('contract_version')
        ..remove('base_dir');
      expect(jsonEncode(props), jsonEncode(own['properties']));
      expect(jsonEncode(contract[r'$defs']), jsonEncode(own[r'$defs']));
      expect(contract['required'], [
        'contract_version',
        'base_dir',
        ...own['required'] as List,
      ]);
    },
  );

  test(
    'integration: the worker binary answers a minimal request over stdin',
    () async {
      final dir = Directory.systemTemp.createTempSync('natigen_dart_worker_');
      addTearDown(() => dir.deleteSync(recursive: true));
      File(p.join(dir.path, 'include', 'z.h'))
        ..createSync(recursive: true)
        ..writeAsStringSync('int z_add(int a, int b);\n');
      final process = await Process.start(Platform.resolvedExecutable, [
        p.join('bin', 'natigen_dart.dart'),
        '--worker',
      ]);
      process.stdin.write(
        request(
          '{"linux":{"driver":"c","headers":["include/z.h"],"include":{"functions":["z_*"]}}}',
        ).replaceFirst('/work/sdk', p.toUri(dir.path).path),
      );
      await process.stdin.close();
      final stdout = await process.stdout.transform(utf8.decoder).join();
      final stderr = await process.stderr.transform(utf8.decoder).join();
      final code = await process.exitCode;
      final doc = jsonDecode(stdout) as Map<String, Object?>;
      expect(doc['contract_version'], 1);
      expect([0, 2, 3, 4, 5, 6, 7, 70], contains(code), reason: stderr);
      if (code == 0) {
        final paths = [
          for (final f in doc['files'] as List) (f as Map)['path'],
        ];
        expect(paths, isNotEmpty);
      }
      final bad = await Process.run(Platform.resolvedExecutable, [
        p.join('bin', 'natigen_dart.dart'),
        'generate',
      ]);
      expect(bad.exitCode, 2);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
