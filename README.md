<h1><img src="docs/assets/landing-v1/icons/logo.svg" width="32" height="32" alt="" align="absmiddle"> Natigen Dart</h1>

One `natigen_dart.yaml`, six Flutter platforms. `natigen-dart` generates Dart bindings for native APIs on Android, iOS, macOS, Windows, Linux and Web by driving the official generators through their library APIs (ffigen, swiftgen, jnigen, winmd, dart-dbus) and adding a TypeScript `.d.ts` driver for Web, a unified IR with fixup passes, review markers for everything that could not be mapped, and one cross-platform facade over the lot.

Work in progress: the drivers, the IR, the passes and the emitters are in place; the command line generates for the C and Objective-C drivers so far. `plan.md` tracks the rest.

## Worker mode (natigen-dart)

This repository is the natigen-dart backend. It has **no command line of its own**:
[natigen-cli](https://github.com/natigen/natigen-cli) is the only natigen CLI. It runs
`natigen-dart --worker` (built from `packages/natigen_dart/bin/natigen_dart.dart`), writes one JSON
request to stdin and reads one JSON response from stdout; any other argument list exits 2.

- The request is the configuration below as JSON, plus `contract_version` (1) and `base_dir`
  (absolute, forward slashes). JSON is YAML, so it goes through the same schema checks as
  `natigen_dart.yaml`; `facade`, `fixups` and `verify` are all supported.
- Generation runs in a scratch directory; nothing under `base_dir` is written. The files come
  back in the response, keyed by forward-slash paths relative to `base_dir`, with LF endings.
- Exit codes: 0 ok, 2 bad request (JSON, schema, `contract_version`, argv), 3 unsupported,
  6 I/O, 7 environment (a toolchain such as clang, Maven, npm or NuGet is missing), 70 internal.
- The contract is natigen-cli's
  [`docs/contract.md`](https://github.com/natigen/natigen-cli/blob/main/docs/contract.md); the
  schemas are vendored byte for byte in [`contract/`](contract/) (hashes in `contract/SHA256SUMS`).
  A test checks that the vendored request schema is exactly `schema/natigen_dart.schema.json` plus
  the two envelope fields.

```bash
echo '{"contract_version":1,"base_dir":"/path/to/project","name":"my_sdk","output":"lib/src/generated","platforms":{"linux":{"driver":"c","headers":["include/example.h"]}}}' \
  | dart run packages/natigen_dart/bin/natigen_dart.dart --worker
```

The `natigen-dart` commands described below (`init`, `doctor`, `generate`, ...) are no longer an
executable; the library API (`runNatigenDart` and the exports of `package:natigen_dart`) is unchanged
and still used by the tests until it is removed in a follow-up.

## Getting started

```bash
dart run natigen_dart doctor        # what this machine is missing, and how to install it
dart run natigen_dart init          # writes natigen_dart.yaml + natigen_dart.schema.json
dart run natigen_dart generate      # drivers → IR → passes → bindings + facade + hook/build.dart
dart run natigen_dart verify        # what in the generated code still needs a human
```

Every command, exit codes and the CI checks: [docs/commands.md](docs/commands.md).

## Configuration

```yaml
# yaml-language-server: $schema=natigen_dart.schema.json
name: my_sdk
output: lib/src/generated       # under lib/, so every binding has a package: URI
facade:
  library: lib/my_sdk.dart

platforms:
  linux:
    driver: c
    headers: [third_party/example/include/example.h]
    include: { functions: ["example_*"], structs: ["example_*"] }
    build:
      sources: [src/example.c]
  macos:
    driver: objc
    headers: [third_party/Example.framework/Headers/Example.h]
    include: { types: ["EXAMPLE*"] }
```

Nothing is bound that was not asked for, and nothing asked for disappears quietly: a declaration a driver could not map keeps a marker saying why, which `dump` prints and which `@NatigenDartVerify` carries into the generated code. `natigen-dart verify` fails while any of them is still there, so a marker has to be answered rather than scrolled past — either by fixing the binding, by deleting the annotation, or by an [`ack: true` fixup](docs/fixups.md). It needs no toolchain, which makes it the cheap gate to run on every push.

## Repository

- `docs/` — the documentation site: [getting started](docs/getting-started.md), [commands](docs/commands.md), [configuration reference](docs/config.md) (generated from the schema), [dependencies and the lock](docs/dependencies.md), [platforms](docs/platforms.md), [fixups](docs/fixups.md), [upgrading](docs/upgrading.md).
- `plan.md` — the implementation plan, per task, with complexity and status.
- `research.md` — findings (RU): landscape, analogs, per-platform recipes, fact-check log.
- `report.html` — the same as a published artifact.
- `AGENTS.md` — how to work in this repository; read it before changing anything.
- `docs/adr/` — decisions already made. `docs/research-raw/` — raw agent reports and fact-check logs.


There is no release yet. Releases are set up to ship a `dart build cli` bundle (the
`natigen-dart` executable and the native libraries its build hooks produce) per OS on
GitHub Releases and a Homebrew formula (`scripts/formula.sh`) in `pyrlyn/homebrew-tap`.
Packages are not published to pub.dev until the creator says so.

## Development

```bash
mise trust && mise install
mise run setup       # dart pub get + npm ci for the .d.ts sidecar
mise run check       # format, dart analyze --fatal-infos, fixtures analyze
mise run test        # dart test (both packages) + node --test (sidecar)
```

## License

You can use this project under **either** of the following licenses, at your choice:

1. [GNU GPLv3](LICENSE): free for open source applications on any platform, including embedded systems.
2. [Commercial license](PRICING.md): for proprietary applications, including embedded systems.
