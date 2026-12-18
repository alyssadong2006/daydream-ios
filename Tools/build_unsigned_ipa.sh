#!/usr/bin/env bash
# Package a device build for signing on the iPhone. No Apple account or certificate is used here.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_DIR="${1:-$ROOT/dist}"
DERIVED_DATA="${2:-${RUNNER_TEMP:-$ROOT/.build}/DaydreamDerivedData}"
mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"
mkdir -p "$DERIVED_DATA"
DERIVED_DATA="$(cd "$DERIVED_DATA" && pwd)"

(cd "$ROOT" && xcodegen generate)
xcodebuild \
  -project "$ROOT/DaydreamHub.xcodeproj" \
  -scheme DaydreamHub \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED_DATA" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build

APP="$DERIVED_DATA/Build/Products/Release-iphoneos/DaydreamHub.app"
for bundle in "$APP" "$APP/PlugIns/DaydreamHubKeyboard.appex" "$APP/PlugIns/DaydreamHubWidget.appex"; do
  if [ ! -f "$bundle/Info.plist" ]; then
    printf 'Missing expected bundle: %s\n' "$bundle" >&2
    exit 1
  fi
done
for resource in emoji-catalog.tsv pinyin-dictionary.tsv; do
  if [ ! -s "$APP/PlugIns/DaydreamHubKeyboard.appex/$resource" ]; then
    printf 'Missing keyboard resource in the extension bundle: %s\n' "$resource" >&2
    exit 1
  fi
done

if codesign --verify "$APP" >/dev/null 2>&1; then
  printf 'Expected an unsigned build, but the app is already signed.\n' >&2
  exit 1
fi

STAGING="$(mktemp -d "${TMPDIR:-/tmp}/daydream-ipa.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
mkdir -p "$STAGING/Payload"
ditto "$APP" "$STAGING/Payload/DaydreamHub.app"
IPA="$OUTPUT_DIR/Daydream-unsigned.ipa"
rm -f "$IPA"
(cd "$STAGING" && zip -qry "$IPA" Payload)
for entry in 'Payload/DaydreamHub.app/Info.plist' \
             'Payload/DaydreamHub.app/PlugIns/DaydreamHubKeyboard.appex/Info.plist' \
             'Payload/DaydreamHub.app/PlugIns/DaydreamHubWidget.appex/Info.plist'; do
  if ! unzip -Z -1 "$IPA" | grep -Fx "$entry" >/dev/null; then
    printf 'Missing expected IPA entry: %s\n' "$entry" >&2
    exit 1
  fi
done
printf 'Unsigned IPA: %s\n' "$IPA"
