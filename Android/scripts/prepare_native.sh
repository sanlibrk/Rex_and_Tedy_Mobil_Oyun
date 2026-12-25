#!/usr/bin/env bash
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
root="$(dirname "$here")"
pkg="$here/.native-build"
mkdir -p "$pkg/Sources" "$pkg/Sources/RexBridge"
rm -rf "$pkg/Sources/RexGameCore"
cp -a "$root/Sources/RexGameCore" "$pkg/Sources/RexGameCore"
cp "$here/native/Bridge.swift" "$pkg/Sources/RexBridge/"
cp "$here/native/Package.swift" "$pkg/Package.swift"
# Extract the original audio implementation without rewriting its composition.
# The source is our own repository's existing Build 5 GameAudio and BrandAudio.
python3 "$here/scripts/extract_audio.py"
