#!/usr/bin/env bash
# The one place a Natigen Dart release version is decided.
#
#   scripts/release.sh [patch|minor|major] [--dry-run|--local]
#
#   --dry-run  print the version that would be released; change nothing
#              (the default)
#   --local    make the version commit and stop
#
# The version in packages/natigen_dart/pubspec.yaml is the version to release; it
# is raised (scripts/bump_version.dart) only when `v<version>` is already
# tagged, and both pubspecs move together. Never pushes, never tags: the rest
# of a release is the creator's, in the order docs/upgrading.md ("Releases")
# gives — land the commit through a pull request, tag the commit on main,
# create a draft release, dispatch release.yml on the tag.
set -euo pipefail

cd "$(dirname "$0")/.."

level="${1:-patch}"
mode="${2:---dry-run}"
case "$level" in
  patch | minor | major) ;;
  *) echo "level must be patch, minor or major (got '$level')" >&2; exit 2 ;;
esac
case "$mode" in
  --dry-run | --local) ;;
  *) echo "unknown option: $mode" >&2; exit 2 ;;
esac

pubspecs=(packages/natigen_dart/pubspec.yaml packages/natigen_dart_runtime/pubspec.yaml)
current="$(awk '/^version: / { print $2; exit }' "${pubspecs[0]}")"
[ -n "$current" ] || { echo "no version in ${pubspecs[0]}" >&2; exit 1; }

version="$current"
if git rev-parse -q --verify "refs/tags/v$current" >/dev/null; then
  version="$(dart run scripts/bump_version.dart --bump "$level" --current "$current")"
fi

echo "current $current -> release v$version"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "version=$version" >>"$GITHUB_OUTPUT"
fi

if [ "$mode" = "--dry-run" ]; then
  echo "dry run: nothing written"
  exit 0
fi
if [ "$version" = "$current" ]; then
  echo "local: v$version is not tagged yet; nothing to commit"
  exit 0
fi

for f in "${pubspecs[@]}"; do
  sed -i.bak -E "s/^version: .*/version: $version/" "$f" && rm -f "$f.bak"
done
git add "${pubspecs[@]}"
git commit --quiet -m "chore(release): v$version"
echo "local: version commit made, not pushed, not tagged"
