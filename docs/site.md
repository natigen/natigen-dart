---
title: Natigen Dart
tagline: Generate Dart bindings for native APIs on all six Flutter platforms from one YAML config.
repo: https://github.com/natigen/natigen-dart
install: "git clone https://github.com/natigen/natigen-dart && cd natigen-dart && mise install && mise run setup"
version: "0.1.0"
status: "In development · no release yet"
accent: "#4FB8AD"
order: 9
---

<!-- Website copy for the pyrlyn project site, copied to pyrlyn/landing as
content/projects/Natigen Dart.md; front matter follows CONTENT_CONTRACT.md in that repository.
Sources (checked 2026-10-14): README.md, docs/getting-started.md and docs/commands.md; version from packages/natigen_dart/pubspec.yaml (no release yet, hence status). accent is --accent in the Natigen Dart site styles. -->

## Overview

One `natigen_dart.yaml`, six Flutter platforms. natigen-dart generates Dart bindings for native APIs on
Android, iOS, macOS, Windows, Linux and Web by driving the official generators (ffigen, swiftgen,
jnigen, winmd, dart-dbus) and a TypeScript `.d.ts` driver for Web, through a unified IR with fixup
passes and one cross-platform facade.

Natigen Dart is in development with no release yet: the drivers, IR, passes and emitters are in
place, and the command line generates for the C and Objective-C drivers so far.

## Features

- **One config.** `natigen-dart init` writes `natigen_dart.yaml` and the JSON Schema an editor checks it against.
- **doctor.** Says which native toolchains this machine is missing and how to install them.
- **Review markers.** Anything a driver could not map keeps a marker; `natigen-dart verify` fails until each is answered.
- **CI checks.** `generate --check`, `diff` and `resolve --check` fail when output, the native API or the lock went stale.
- **Pinned dependencies.** `natigen-dart resolve` pins Maven dependencies with sha256 in `natigen_dart.lock`.
- **explain.** Says what one symbol became on each platform and where it came from.

## Install

Set up from the repository:

```bash
git clone https://github.com/natigen/natigen-dart && cd natigen-dart && mise install && mise run setup
```

## Usage examples

Check the toolchains, then start a config:

```bash
dart run natigen_dart doctor
dart run natigen_dart init
```

Generate bindings and see what still needs a human:

```bash
dart run natigen_dart generate
dart run natigen_dart verify
```

## Links

- Repository: <https://github.com/natigen/natigen-dart>
- Documentation: <https://github.com/natigen/natigen-dart/tree/main/docs>
- License: your choice of GNU GPLv3 or a commercial license (see <https://github.com/natigen/natigen-dart#license>)
