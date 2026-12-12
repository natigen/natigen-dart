import 'dart:io' as io;

import 'platform.dart';

/// The platform this program is running on, resolved through `dart:io`.
NatigenDartPlatform get natigenDartPlatform {
  if (io.Platform.isAndroid) return NatigenDartPlatform.android;
  if (io.Platform.isIOS) return NatigenDartPlatform.ios;
  if (io.Platform.isMacOS) return NatigenDartPlatform.macos;
  if (io.Platform.isWindows) return NatigenDartPlatform.windows;
  if (io.Platform.isLinux) return NatigenDartPlatform.linux;
  throw UnsupportedError(
    'natigen_dart_runtime: unknown operating system '
    '"${io.Platform.operatingSystem}"',
  );
}
