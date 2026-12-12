import 'dart:io' show Platform;

import 'package:natigen_dart_runtime/natigen_dart_runtime.dart';
import 'package:test/test.dart';

void main() {
  test('natigenDartPlatform matches the host OS', () {
    final expected = Platform.isMacOS
        ? NatigenDartPlatform.macos
        : Platform.isLinux
        ? NatigenDartPlatform.linux
        : NatigenDartPlatform.windows;
    expect(natigenDartPlatform, expected);
  });

  test('NatigenDartUnsupported names the symbol and the platform', () {
    final error = NatigenDartUnsupported(
      'Client.connect',
      NatigenDartPlatform.web,
    );
    expect(error, isA<UnsupportedError>());
    expect(error.message, 'Client.connect is not available on web');
    expect(error.symbol, 'Client.connect');
    expect(error.platform, NatigenDartPlatform.web);
  });

  test('NatigenDartVerify is a const annotation carrying a reason', () {
    const marker = NatigenDartVerify('shape differs on ios vs android');
    expect(marker.reason, 'shape differs on ios vs android');
  });
}
