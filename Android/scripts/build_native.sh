#!/usr/bin/env bash
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
: "${ANDROID_NDK_HOME:?Set ANDROID_NDK_HOME to NDK r30}"
: "${SWIFT_ANDROID_SDK:=swift-6.4.4-RELEASE_android}"
"$here/scripts/prepare_native.sh"
pkg="$here/.native-build"
# Build an audio exporter on the host using identical product source.
mkdir -p "$pkg/Sources/AudioExport"
printf '%s\n' 'import Foundation' 'import RexBridge' 'try OriginalAudio.export(to:CommandLine.arguments[1])' > "$pkg/Sources/AudioExport/main.swift"
python3 - "$pkg/Package.swift" <<'PY'
import sys
from pathlib import Path
p=Path(sys.argv[1]); text=p.read_text()
text=text.replace('.target(name: "RexBridge", dependencies: ["RexGameCore"])', '.target(name: "RexBridge", dependencies: ["RexGameCore"]), .executableTarget(name:"AudioExport",dependencies:["RexBridge"])')
p.write_text(text)
PY
swift run --package-path "$pkg" -c release AudioExport "$here/app/src/main/assets/audio"
sdkroot="${SWIFT_SDKS_DIR:-$HOME/.swiftpm/swift-sdks}"
ndk="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64"
for abi in "${@:-x86_64}"; do
  case "$abi" in
    x86_64) triple=x86_64; ndktriple=x86_64-linux-android;;
    arm64-v8a) triple=aarch64; ndktriple=aarch64-linux-android;;
    *) echo "Unsupported ABI: $abi"; exit 1;;
  esac
  # Dynamic bridge library statically embeds the Swift runtime and core.
  swift build --package-path "$pkg" -c release --product RexBridge --swift-sdk "$SWIFT_ANDROID_SDK" --triple "$triple-unknown-linux-android28" --static-swift-stdlib -Xlinker -z -Xlinker max-page-size=16384
  bin=$(swift build --package-path "$pkg" -c release --swift-sdk "$SWIFT_ANDROID_SDK" --triple "$triple-unknown-linux-android28" --static-swift-stdlib --show-bin-path)
  out="$here/app/src/main/jniLibs/$abi"
  mkdir -p "$out"
  cp "$bin/libRexBridge.so" "$out/"
  cp "$ndk/sysroot/usr/lib/$ndktriple/libc++_shared.so" "$out/"
  "$ndk/bin/${ndktriple}28-clang" -shared -fPIC -O2 "$here/native/jni.c" -L"$out" -lRexBridge -Wl,-z,max-page-size=16384 -o "$out/librexjni.so"
  # Swift SDK dynamic runtime dependencies, if any, must be bundled; verify
  # architecture against the target rather than mixing emulator/device libs.
  python3 "$here/scripts/bundle_runtime.py" "$sdkroot" "$out" "$triple" "$ndk/bin/llvm-readelf"
done
