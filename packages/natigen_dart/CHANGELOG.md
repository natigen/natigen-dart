# Changelog

All notable changes to natigen_dart (formerly bindsmith) are recorded here.

Version policy: natigen_dart takes a **minor** bump for every upstream generator
major it moves to (`ffigen` 22 → 23 is `0.x → 0.x+1`). The changelog names
the generator. Patch releases are fixes that do not change generated output
for a given configuration.

## Unreleased

- Renamed from bindsmith to Natigen Dart: the package is `natigen_dart`, the
  executable `natigen-dart`, the runtime `natigen_dart_runtime`, the files
  `natigen_dart.yaml`, `natigen_dart.lock` and `natigen_dart.schema.json`, and
  the generated annotations `NatigenDartVerify`, `NatigenDartUnsupported` and
  `NatigenDartPlatform`. A project that still has `bindsmith.yaml` or
  `bindsmith.lock` fails with the `git mv` to run; regenerate after renaming.
  Steps: docs/upgrading.md, "Migrating from bindsmith".
- C and Objective-C drivers: `sysroot`, `framework_paths` and
  `compiler_options` keys; on macOS the C driver uses `xcrun --show-sdk-path`
  so Apple SDK C headers parse.
- Facade: facade enums convert to and from the binding's by value; types a
  bound signature mentions are wrapped; members it cannot spell are dropped
  with a reason; bare `Pointer<…>` and `objc.` spellings resolve.
- Build hook: Objective-C glue is compiled with `-fobjc-arc` and linked against
  the frameworks of its headers.

## 0.1.0

First public CLI: one `bindsmith.yaml`, six Flutter platforms, unified IR,
review markers, lockfile. Runtime lives in `bindsmith_runtime`.
