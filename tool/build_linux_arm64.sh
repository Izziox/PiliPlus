#!/usr/bin/env bash
set -euo pipefail

case ${1:-} in
  ''|--prepare|--with-tests) ;;
  *) echo "Usage: $0 [--prepare|--with-tests]" >&2; exit 2 ;;
esac

if [[ $(uname -s)-$(uname -m) != Linux-aarch64 ]]; then
  echo 'Run this build on Linux ARM64.' >&2
  exit 1
fi
cd "$(dirname "$0")/.."
export GITHUB_WORKSPACE="$PWD"
tools=$(realpath -m "${PILIPLUS_ARM64_TOOLS:-$HOME/.cache/piliplus-linux-arm64}")
export HOME="$tools/community-home"
export FLUTTER_ROOT="$tools/flutter-2026-11-06/flutter"
export PUB_CACHE="$HOME/.pub-cache"
export PATH="$FLUTTER_ROOT/bin:$tools/powershell:$PATH"
export FLUTTER_SUPPRESS_ANALYTICS=true POWERSHELL_TELEMETRY_OPTOUT=1
mkdir -p "$HOME" "$tools/downloads"

fetch() {
  local name=$1 url=$2 digest=$3
  if [[ ! -f $name ]]; then
    curl -fsSL --retry 4 --retry-all-errors --connect-timeout 15 "$url" -o "$name.part"
    printf '%s  %s\n' "$digest" "$name.part" | sha256sum -c -
    mv "$name.part" "$name"
  else
    printf '%s  %s\n' "$digest" "$name" | sha256sum -c -
  fi
}

revision=160338e42aba96761979ad9a290b5f5f7413cc52
if [[ ! -d $FLUTTER_ROOT ]]; then
  archive="$tools/downloads/community-1106.zip"
  fetch "$archive" https://github.com/zhzhzhy/Flutter-SDK-ARM64/releases/download/Flutter-SDK-2026-11-06/Flutter-SDK-ARM64.zip \
    1e03752065d0bf2fc5be2e8684c7a1962702568127be04c47f8561a97c186987
  unzip -q "$archive" -d "${FLUTTER_ROOT%/*}"
fi
[[ -d $FLUTTER_ROOT/.git && $(git -C "$FLUTTER_ROOT" rev-parse --show-toplevel) == "$FLUTTER_ROOT" ]]
[[ $(git -C "$FLUTTER_ROOT" rev-parse HEAD) == "$revision" ]]
tag=3.51.0-0.1.pre
if ! git -C "$FLUTTER_ROOT" show-ref --verify --quiet "refs/tags/$tag"; then
  # Git 2.56.1 can abort in pack-objects when deepening this shallow SDK
  # with --filter=tree:0. Keep the short date range and fetch complete objects.
  git -C "$FLUTTER_ROOT" fetch --no-tags --shallow-since=2026-11-04 \
    https://github.com/flutter/flutter.git "$revision" "refs/tags/$tag:refs/tags/$tag"
fi
[[ $(git -C "$FLUTTER_ROOT" rev-parse "$tag") == d040ef5c5c4c8be0948207fadd35e87305920146 ]]
git -C "$FLUTTER_ROOT" merge-base --is-ancestor HEAD "$tag"
if [[ ! -x $tools/powershell/pwsh ]]; then
  archive="$tools/downloads/powershell-7.4.12-linux-arm64.tar.gz"
  fetch "$archive" https://github.com/PowerShell/PowerShell/releases/download/v7.4.12/powershell-7.4.12-linux-arm64.tar.gz \
    8d961b23557f822a5497f4c271fa93785bfebeed1c8e8350fd627a4d7baf624a
  mkdir -p "$tools/powershell"
  tar xzf "$archive" -C "$tools/powershell"
  chmod +x "$tools/powershell/pwsh"
fi
flutter --no-version-check precache --linux
if [[ ${1:-} == --prepare ]]; then exit 0; fi

version=$(awk -F '[ +]' '/^version:/ {print $2}' pubspec.yaml)
if git rev-parse --verify --quiet MERGE_HEAD >/dev/null; then
  revision=$(git rev-parse MERGE_HEAD)
  count=$(git rev-list --count HEAD MERGE_HEAD)
else
  revision=$(git rev-parse HEAD)
  count=$(git rev-list --count HEAD)
fi
pwsh -NoProfile -NonInteractive -File lib/scripts/patch.ps1 Linux
if [[ ${1:-} == --with-tests ]]; then
  flutter --no-version-check test --no-pub -r expanded \
    test/utils/linux_preferences_test.dart test/pages/live_room
fi
mkdir -p build/linux/arm64/release
fetch "$tools/downloads/mimalloc-2.1.2.tar.gz" https://codeload.github.com/microsoft/mimalloc/tar.gz/refs/tags/v2.1.2 \
  2b1bff6f717f9725c70bf8d79e4786da13de8a270059e4ba0bdd262ae7be46eb
cp "$tools/downloads/mimalloc-2.1.2.tar.gz" build/linux/arm64/release/
flutter --no-version-check build linux --target-platform=linux-arm64 --release --no-pub \
  --build-name="$version" --build-number="$count" \
  --dart-define="pili.name=$version" --dart-define="pili.code=$count" \
  --dart-define="pili.hash=$revision" --dart-define="pili.time=$(date +%s)"
bash tool/package_linux_arm64.sh
