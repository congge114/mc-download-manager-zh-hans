#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
OUT="$ROOT/dist/MC Download Manager 简体中文.app"
[[ ! -e "$OUT" && ! -L "$OUT" ]] || { echo "dist 中已有构建，请将它移走后重试。"; exit 1; }
[[ "$(/usr/bin/uname -m)" == arm64 ]] || { echo "此构建流程目前只验证了 Apple Silicon。"; exit 1; }
[[ -d dist || ! -e dist ]] && [[ ! -L dist ]]
/bin/mkdir -p "$ROOT/dist"
stage="$(/usr/bin/mktemp -d "$ROOT/dist/.build.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/MC Download Manager 简体中文.app"
/bin/mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/zh-Hans.lproj"
cp Info.plist "$app/Contents/Info.plist"
cp Resources/{AppIcon.icns,Assets.car,LocalEdition.txt} "$app/Contents/Resources/"
cp Resources/zh-Hans.lproj/Localizable.strings "$app/Contents/Resources/zh-Hans.lproj/"
cp LICENSE "$app/Contents/Resources/Upstream-LICENSE.txt"
cp Scripts/mcdm-caption-bridge "$app/Contents/Resources/"
chmod 755 "$app/Contents/Resources/mcdm-caption-bridge"

sdk_ver="$(/usr/bin/xcrun --show-sdk-version 2>/dev/null || echo 0)"
sdk_major="${sdk_ver%%.*}"
if [[ -f Tools/LocalSpeech/main.swift && "$sdk_major" =~ ^[0-9]+$ && "$sdk_major" -ge 26 ]]; then
  /usr/bin/swiftc -O -target arm64-apple-macos26.0 \
    -module-cache-path "$stage/module-cache" \
    Tools/LocalSpeech/main.swift -o "$app/Contents/Resources/mcdm-local-speech"
  chmod 755 "$app/Contents/Resources/mcdm-local-speech"
  /usr/bin/codesign --force --sign - "$app/Contents/Resources/mcdm-local-speech"
else
  printf 'Note: skipped mcdm-local-speech (requires macOS 26+ SDK; found SDK %s).\n' "$sdk_ver" >&2
fi

sources=()
while IFS= read -r -d '' swift; do sources+=("$swift"); done < <(find Sources -type f -name '*.swift' -print0)
/usr/bin/swiftc -O -target arm64-apple-macos13.0 -module-name MCDownloadManagerZh \
  -module-cache-path "$stage/module-cache" -o "$app/Contents/MacOS/MCDownloadManagerZh" "${sources[@]}"
/usr/bin/codesign --force --sign - "$app"
/usr/bin/codesign --verify --deep --strict "$app"
/bin/mv "$app" "$OUT"
printf 'Built: %s\n' "$OUT"
