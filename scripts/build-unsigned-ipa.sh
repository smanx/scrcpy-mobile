#!/bin/bash
#
# build-unsigned-ipa.sh — produce an IPA without code signing.
#
# `xcodebuild -exportArchive` requires a signing identity, so it cannot export
# an unsigned IPA. Instead we archive with CODE_SIGNING_ALLOWED=NO and package
# the .app from the .xcarchive into an IPA by hand:
#
#   build/ci/Scrcpy Remote.xcarchive   (archive + dSYMs)
#   build/ci/ipa/<IPA_NAME>.ipa        (unsigned IPA)
#   build/ci/<IPA_NAME>.dSYM.zip       (optional, when dSYMs exist)
#
# Environment overrides:
#   CONFIGURATION  Xcode configuration (default: Debug)
#   BUILD_DIR      Output root (default: <repo>/build/ci)
#   IPA_NAME       IPA filename without extension (default: Scrcpy-Remote-unsigned)
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

PROJECT="$REPO_ROOT/scrcpy-app/Scrcpy Remote.xcodeproj"
SCHEME="Scrcpy Remote"
CONFIGURATION="${CONFIGURATION:-Debug}"
BUILD_DIR="${BUILD_DIR:-$REPO_ROOT/build/ci}"
ARCHIVE_PATH="$BUILD_DIR/$SCHEME.xcarchive"
DERIVED_DATA="$BUILD_DIR/DerivedData"
IPA_DIR="$BUILD_DIR/ipa"
IPA_NAME="${IPA_NAME:-Scrcpy-Remote-unsigned}"
IPA_PATH="$IPA_DIR/$IPA_NAME.ipa"
DSYM_ZIP="$BUILD_DIR/$IPA_NAME.dSYM.zip"

mkdir -p "$BUILD_DIR" "$IPA_DIR"

echo "==> Xcode:  $(xcodebuild -version 2>/dev/null | head -n 1)"
echo "==> SDK:    $(xcrun --sdk iphoneos --show-sdk-version 2>/dev/null)"
echo "==> Config: $CONFIGURATION"

echo "==> Archiving ($SCHEME, unsigned)..."
xcodebuild archive \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -sdk iphoneos \
    -destination 'generic/platform=iOS' \
    -archivePath "$ARCHIVE_PATH" \
    -derivedDataPath "$DERIVED_DATA" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGNING_IDENTITY="" \
    ENABLE_BITCODE=NO \
    DEBUG_INFORMATION_FORMAT=dwarf-with-dsym

shopt -s nullglob
apps=("$ARCHIVE_PATH/Products/Applications"/*.app)
shopt -u nullglob
APP="${apps[0]:-}"
if [[ -z "$APP" ]]; then
    echo "error: no .app found under $ARCHIVE_PATH/Products/Applications" >&2
    exit 1
fi
echo "==> App: $APP"

echo "==> Packaging unsigned IPA..."
rm -rf "$IPA_DIR/Payload" "$IPA_PATH"
mkdir -p "$IPA_DIR/Payload"
cp -R "$APP" "$IPA_DIR/Payload/"
# Strip any stale signature left over from a previously signed build so the
# result is genuinely unsigned.
find "$IPA_DIR/Payload" -type d -name '_CodeSignature' -prune -exec rm -rf {} +
( cd "$IPA_DIR" && zip -qry "$IPA_PATH" Payload )

if [[ -d "$ARCHIVE_PATH/dSYMs" ]]; then
    echo "==> Zipping dSYMs..."
    rm -f "$DSYM_ZIP"
    ( cd "$ARCHIVE_PATH/dSYMs" && zip -qry "$DSYM_ZIP" . )
fi

echo ""
echo "==> Done."
echo "    IPA:   $IPA_PATH ($(du -h "$IPA_PATH" | cut -f1))"
if [[ -f "$DSYM_ZIP" ]]; then
    echo "    dSYMs: $DSYM_ZIP"
fi
