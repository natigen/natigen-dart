# Upgrading

## How Natigen Dart is pinned

Every upstream generator is pinned to a single major version — `ffigen:
^22.0.0`, not `>=22`. Two of them, swiftgen and swift2objc, are pre-1.0 and
still moving. That pin is deliberate: a generator's *output* is Natigen Dart's
input, so a new major does not merely change an API call, it changes the code
your users compile.

Each upstream generator is reached through exactly one adapter file under
`lib/src/drivers/<name>/`, and nothing else in Natigen Dart imports it. When an
upstream release breaks something, the fix is in that one file. It is never a
`try`/`catch` spread into a pass or an emitter.

## What a Natigen Dart release means for you

Natigen Dart takes a minor version bump for every upstream generator major it
moves to. So `0.4.x → 0.5.0` may change what is generated even though your
configuration did not change, and the changelog says which generator moved.

Nothing regenerates behind your back. Generated files are committed in your
repository, and they change when you run `natigen-dart generate`.

## Upgrading safely

The safe order is: know what you have, upgrade, then see what moved.

```bash
dart run natigen_dart dump > before.json     # what you have now
dart pub upgrade natigen_dart
dart run natigen_dart diff before.json       # what the new version does differently
```

`diff` compares symbol by symbol, on shape rather than on the raw model,
because markers and doc comments move constantly while a changed signature is
what breaks a caller. It exits 1 when anything differs and prints a `~` line
with the previous shape underneath, so the review is a diff of your API, not a
diff of thousands of generated lines.

Then regenerate and read what changed:

```bash
dart run natigen_dart generate
git diff
```

Pay attention to markers that appeared. A new verify marker means the new
version knows something the old one did not, and it is the one thing in a
regeneration diff that is always worth reading.

## Keeping the check in CI

```bash
dart run natigen_dart generate --check
```

fails when the committed output is not what the current Natigen Dart, on the
current headers, would produce. It regenerates into a directory it deletes and
compares, so it never writes into the checkout. Add it beside your analyzer
step: the failure you want to catch is a dependency bump that changed generated
code that nobody regenerated.

Because the throwaway directory is somewhere different on every run, a passing
check also proves that no generated file has recorded where it was generated.
That is not hypothetical: ffigen used to write the Objective-C glue's `#import`
as a relative walk from the generated file to the header it parsed, which for
an absolute entry point put a developer's home directory into a committed file
that then built on no other machine.

## When an upstream generator drops something new

A generator that stops supporting a construct does not make it disappear from
your API silently. It arrives as a marker: the driver diffs what it asked for
against what came back, and anything missing is recorded with the reason.
`natigen-dart explain` on the symbol tells you which one it was, and the wrapper
path — a generated Swift `@objc` bridge, a Kotlin bridge, or a C++ shim — is
how you get it back.

## Migrating from bindsmith

Natigen Dart was called bindsmith. Nothing was published under the old name,
so there is no compatibility layer: the old names are refused with the command
that fixes them rather than read. In a package that used bindsmith:

```bash
git mv bindsmith.yaml natigen_dart.yaml
git mv bindsmith.lock natigen_dart.lock            # only if you have one
git mv bindsmith.schema.json natigen_dart.schema.json
```

1. In `natigen_dart.yaml`, point the editor comment at the new schema:
   `# yaml-language-server: $schema=natigen_dart.schema.json`. The keys are
   unchanged.
2. In `pubspec.yaml`, replace `bindsmith_runtime` with `natigen_dart_runtime`
   under `dependencies:` and `bindsmith` with `natigen_dart` under
   `dev_dependencies:`, then run `dart pub get`.
3. Run `dart run natigen_dart generate`. Every generated file is rewritten with
   the new header, `package:natigen_dart_runtime` import and annotations
   (`@NatigenDartVerify`, `@NatigenDartUnsupported`, `natigenDartPlatform`).
   Hand-written lines outside the `// bindsmith:begin generated` …
   `// bindsmith:end generated` markers of a Swift or Kotlin bridge are kept;
   the markers are rewritten to `// natigen-dart:…`.
4. On Android, generation now writes `android/natigen_dart.gradle` and
   `android/natigen_dart-rules.pro`. Change `apply from: "bindsmith.gradle"` in
   `android/build.gradle` to `natigen_dart.gradle`, then delete the two old
   files. On iOS and macOS do the same for the `natigen_dart.podspec.snippet`
   and `natigen_dart.Package.swift.snippet` you copied from.
5. Delete `.dart_tool/bindsmith/`; the download cache is now
   `.dart_tool/natigen_dart/` and is refilled by `natigen-dart resolve`.
6. Replace `bindsmith` with `natigen-dart` in scripts and CI
   (`natigen-dart generate --check`, `natigen-dart verify`), and code that
   imported `package:bindsmith/bindsmith.dart` with
   `package:natigen_dart/natigen_dart.dart` (`runBindsmith` is
   `runNatigenDart`, `loadBindsmithConfig` is `loadNatigenDartConfig`).

`natigen-dart generate --check` passing afterwards is the proof that nothing
still depends on the old names.

## Releases

GitHub Releases attach a `dart build cli` bundle per OS: `bin/natigen-dart`
and the native libraries its build hooks produced under `lib/`, because
`dart compile exe` refuses a package with build hooks. Homebrew installs the
macOS bundle through the formula `scripts/formula.sh` writes.

A release is cut by the creator, by hand, in this order (there is no bump
workflow; the shared one it called was removed):

```bash
scripts/release.sh minor --dry-run   # the version that would be released
scripts/release.sh minor --local     # one chore(release) commit, both pubspecs
# land that commit on main through a pull request with green checks, then:
git tag vX.Y.Z <commit on main> && git push origin vX.Y.Z
gh release create vX.Y.Z --draft --verify-tag
gh workflow run release.yml --ref vX.Y.Z -f tag=vX.Y.Z
```

`release.yml` refuses to run on anything but the tag it is given and to
upload anywhere but an existing draft, so a mistyped tag stops it.
`dart pub publish` is a separate creator step, not part of the tag workflow.
Both packages are already clean under `dart pub publish --dry-run`: the JVM
and facade goldens that import `jni`, `objective_c`, or `natigen_dart_runtime`
stay in git and are listed in `packages/natigen_dart/.pubignore`, because those
packages cannot be declared here.

