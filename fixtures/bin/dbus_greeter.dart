/// Calls the generated D-Bus binding over a real bus.
///
/// `package:dbus` ships a message bus written in Dart, so this starts one on a
/// loopback TCP port, exports `com.example.Greeter` from a second connection
/// the way a service would, and drives it through the generated
/// `ComExampleGreeter`: a method call, a property read and a signal. What it
/// catches is what a golden cannot — a wrong signature string, a reply read at
/// the wrong index, a signal stream that never matches — all of which compile.
///
/// Run by `packages/natigen_dart/test/drivers/dbus_test.dart`; it exits
/// non-zero with a message when a value is wrong. Nothing here needs a system
/// bus, so it runs on any host.
library;

import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:natigen_dart_fixtures/generated/dbus/greeter.g.dart';

const _interface = 'com.example.Greeter';
const _name = 'com.example.Greeter';
final _path = DBusObjectPath('/com/example/Greeter');

/// The service side, written by hand: it is what a real daemon would export.
final class _Greeter extends DBusObject {
  _Greeter() : super(_path);

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != _interface || call.name != 'Greet') {
      return DBusMethodErrorResponse.unknownMethod();
    }
    final name = call.values.single.asString();
    final greeting = 'Hello, $name!';
    await emitSignal(_interface, 'Greeted', [
      DBusString(name),
      DBusString(greeting),
    ]);
    return DBusMethodSuccessResponse([DBusString(greeting)]);
  }

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    if (interface == _interface && name == 'Version') {
      return DBusGetPropertyResponse(const DBusString('1.2.3'));
    }
    return DBusMethodErrorResponse.unknownProperty();
  }
}

Future<void> main() async {
  final server = DBusServer();
  final address = await server.listenAddress(DBusAddress.tcp('127.0.0.1'));
  final service = DBusClient(address);
  final caller = DBusClient(address);
  final failures = <String>[];
  void check(String what, Object? actual, Object? expected) {
    if (actual != expected) failures.add('$what: got $actual, want $expected');
  }

  try {
    await service.registerObject(_Greeter());
    final reply = await service.requestName(_name);
    check('requestName', reply, DBusRequestNameReply.primaryOwner);

    final greeter = ComExampleGreeter(caller, _name, _path);
    final signal = greeter.greeted.first.timeout(const Duration(seconds: 10));
    // A signal subscription is a match rule on the bus; let it land before
    // the call that emits.
    await Future<void>.delayed(const Duration(milliseconds: 200));

    check('Greet', await greeter.callGreet('Ada'), 'Hello, Ada!');
    check('Version', await greeter.getVersion(), '1.2.3');
    final greeted = await signal;
    check('Greeted.name', greeted.name_, 'Ada');
    check('Greeted.greeting', greeted.greeting, 'Hello, Ada!');
  } finally {
    await caller.close();
    await service.close();
    await server.close();
  }

  if (failures.isNotEmpty) {
    stderr.writeln(failures.join('\n'));
    exit(1);
  }
  stdout.writeln('Greet, Version and Greeted crossed the bus');
}
