import 'platform.dart';

/// Fallback when neither `dart:io` nor `dart:js_interop` is available.
NatigenDartPlatform get natigenDartPlatform => throw UnsupportedError(
  'natigen_dart_runtime: neither dart:io nor dart:js_interop is available',
);
