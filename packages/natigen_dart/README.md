# Natigen Dart

One `natigen_dart.yaml`, six Flutter platforms. Generates Dart bindings for native
APIs by driving ffigen, swiftgen, jnigen, winmd and dart-dbus, plus a
TypeScript `.d.ts` driver for Web.

```bash
dart pub global activate natigen_dart
natigen-dart doctor --json
natigen-dart generate
```

Docs: https://github.com/natigen/natigen-dart#readme
