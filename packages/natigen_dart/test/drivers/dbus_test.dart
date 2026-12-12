/// End-to-end for the D-Bus pipeline: `fixtures/dbus/com.example.Greeter.xml`
/// → [DbusDriver] → IR → dart-dbus remote-object client, committed under
/// `fixtures/lib/generated/dbus/` where `dart analyze --fatal-infos fixtures`
/// proves it compiles. Pure Dart: no extra toolchain.
///
/// The last test calls the committed binding over a real bus through
/// `fixtures/bin/dbus_greeter.dart`, which starts `package:dbus`'s own message
/// bus. It needs Linux: dart-dbus authenticates with the Unix user id, which it
/// only reads there, so on macOS and Windows the client cannot log in.
@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:io' as io show Platform;

import 'package:dart_style/dart_style.dart';
import 'package:natigen_dart/src/drivers/dbus/dbus_driver.dart';
import 'package:natigen_dart/src/ir/ir.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../golden.dart';

const _fixture = 'fixtures/dbus/com.example.Greeter.xml';
const _busCall = 'fixtures/bin/dbus_greeter.dart';
// Golden paths are relative to this package, where `dart test` runs.
const _generated = '../../fixtures/lib/generated/dbus/greeter.g.dart';
// `DbusDriver.load` joins [output] onto the repository root, so this one
// must not repeat the `../..` that `_generated` uses to leave the package.
const _output = 'fixtures/lib/generated/dbus/greeter.g.dart';

// packages/natigen_dart → repository root.
final _root = p.dirname(p.dirname(Directory.current.path));

void main() {
  late List<Decl> ir;
  late String binding;

  setUpAll(() async {
    final driver = DbusDriver(xmlFiles: [_fixture]);
    ir = await driver.load(workingDirectory: _root, output: _output);
    binding = DartFormatter(
      languageVersion: DartFormatter.latestLanguageVersion,
    ).format(File(p.join(_root, _output)).readAsStringSync());
  });

  TypeDecl type(String name) =>
      ir.whereType<TypeDecl>().singleWhere((d) => d.name == name);
  Member member(TypeDecl t, String name, MemberKind kind) =>
      t.members.singleWhere((m) => m.name == name && m.kind == kind);

  test('IR snapshot', () {
    final json = const JsonEncoder.withIndent('  ').convert(irToJson(ir));
    expectGolden('test/drivers/goldens/greeter_dbus.ir.json', '$json\n');
  });

  test('the remote object class carries the greet method', () {
    final greeter = type('ComExampleGreeter');
    expect(greeter.id, 'com.example.Greeter');
    expect(greeter.platform, Platform.linux);
    expect(greeter.kind, TypeKind.klass);
    expect(greeter.loc?.file, _fixture);
    expect(greeter.supertypes.single.name, 'DBusRemoteObject');

    final greet = member(greeter, 'callGreet', MemberKind.method);
    expect(greet.native, 'Greet');
    expect(greet.async, Async.future);
    expect(greet.params.single.name, 'name');
    expect(greet.params.single.type, const TypeRef('String', native: 's'));
    expect(greet.returns, const TypeRef('String', native: 's'));

    final version = member(greeter, 'getVersion', MemberKind.method);
    expect(version.returns, const TypeRef('String', native: 's'));

    final greeted = member(greeter, 'greeted', MemberKind.event);
    expect(greeted.native, 'Greeted');
    expect(greeted.async, Async.stream);
    expect(greeted.params.map((p) => p.name), ['name', 'greeting']);
    expect(greeted.markers.single.kind, MarkerKind.verify);
  });

  test('unknown signatures get a verify marker', () {
    const xml = '''
<node>
  <interface name="com.example.Weird">
    <method name="Echo">
      <arg name="value" type="(is)" direction="in"/>
    </method>
  </interface>
</node>
''';
    final weird = dbusToIr(xml).single as TypeDecl;
    final echo = member(weird, 'callEcho', MemberKind.method);
    expect(echo.params.single.type.name, 'List');
    expect(echo.params.single.type.args.single.name, 'DBusValue');
    expect(echo.markers, isNotEmpty);
  });

  test('generated binding golden', () {
    // The driver writes format-clean output, so the committed fixture must
    // equal it byte for byte — no extra newline, or UPDATE_GOLDENS would
    // write a file that fails `dart format --set-exit-if-changed`.
    expectGolden(_generated, binding);
  });

  test('generation is deterministic', () async {
    final first = await DbusDriver(xmlFiles: [_fixture])
        .load(workingDirectory: _root, output: 'tool/scratch/dbus_once.g.dart');
    final second = await DbusDriver(
      xmlFiles: [_fixture],
    ).load(workingDirectory: _root, output: 'tool/scratch/dbus_twice.g.dart');
    expect(irToJson(first), irToJson(second));
    expect(
      File(p.join(_root, 'tool/scratch/dbus_once.g.dart')).readAsStringSync(),
      File(p.join(_root, 'tool/scratch/dbus_twice.g.dart')).readAsStringSync(),
    );
    Directory(p.join(_root, 'tool/scratch')).deleteSync(recursive: true);
  });

  test(
    'the binding calls a method, reads a property and receives a signal over '
    'a real bus',
    () async {
      final result = await Process.run(io.Platform.resolvedExecutable, [
        'run',
        _busCall,
      ], workingDirectory: _root);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      expect(
        result.stdout,
        contains('Greet, Version and Greeted crossed the bus'),
      );
    },
    skip: io.Platform.isLinux
        ? false
        : 'dart-dbus authenticates with the Unix user id, read on Linux only',
  );
}
