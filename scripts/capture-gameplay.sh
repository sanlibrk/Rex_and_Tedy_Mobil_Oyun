#!/usr/bin/env bash
# macOS preview only. No signed build, store upload, live ads or network at runtime.
set -euo pipefail

out=${1:?Pass an output directory}
mkdir -p "$out"
out=$(cd "$out" && pwd)
raw="$out/segments"
mkdir -p "$raw"

if ! command -v ffmpeg >/dev/null || ! command -v ffprobe >/dev/null; then
  brew install ffmpeg
fi

# Build a capture-only variant of the same native scene; no patch to production sources.
python3 - <<'SWIFT_CAPTURE'
from pathlib import Path
p = Path("Apple/App/AdventureScene.swift")
s = p.read_text()
needle = "    override func didChangeSize("
assert s.count(needle) == 1
s = s.replace("import SpriteKit\n", "import SpriteKit\nimport UIKit\n", 1)
addition = '''    #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
    private var previewFrameTime: TimeInterval = -.infinity
    private var previewFrameNumber = 0

    override func didFinishUpdate() {
        guard captureReplay != nil, let view, size.width > 0, size.height > 0,
              let time = lastFrame, time - previewFrameTime >= 0.10,
              previewFrameNumber < 700 else { return }
        previewFrameTime = time
        let index = previewFrameNumber
        previewFrameNumber += 1
        let crop = CGRect(x: -size.width * anchorPoint.x,
                          y: -size.height * anchorPoint.y,
                          width: size.width, height: size.height)
        guard let frame = view.texture(from: self, crop: crop)?.cgImage() else { return }
        let filename = String(format: "%05d.jpg", index)
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("rex-preview-frames", isDirectory: true)
        let url = directory.appendingPathComponent(filename)
        let scale = min(1, 960 / CGFloat(frame.width))
        let scaled = CGSize(width: floor(CGFloat(frame.width) * scale),
                            height: floor(CGFloat(frame.height) * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let jpeg = UIGraphicsImageRenderer(size: scaled, format: format)
            .jpegData(withCompressionQuality: 0.78) { _ in
                UIImage(cgImage: frame).draw(in: CGRect(origin: .zero, size: scaled))
            }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
        try? jpeg.write(to: url, options: .atomic)
    }
    #endif

'''
p.write_text(s.replace(needle, addition + needle, 1))
SWIFT_CAPTURE

bundle=com.sanlibrk.rexandteddy
xcodebuild -project RexAndTeddy.xcodeproj -scheme RexAndTeddy \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$out/build" CODE_SIGNING_ALLOWED=NO \
  SWIFT_ACTIVE_COMPILATION_CONDITIONS='DEBUG REX_GAMEPLAY_CAPTURE' build

device=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = [d for runtime, ds in json.load(sys.stdin)["devices"].items() if "SimRuntime.iOS" in runtime for d in ds]
for name in ["iPhone 17 Pro Max", "iPhone 16 Pro Max", "iPhone"]:
    device = next((d for d in devices if d["name"].startswith(name)), None)
    if device:
        print(device["udid"])
        break
else:
    sys.exit("No iPhone Simulator found")
')
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$out/build/Build/Products/Debug-iphonesimulator/RexAndTeddy.app"
container=$(xcrun simctl get_app_container "$device" "$bundle" data)
{
  printf 'Source: %s\n' "$(git rev-parse HEAD)"
  printf 'Simulator: %s\n' "$device"
  printf '%s\n' 'Actual SpriteKit scene render from iPhone Simulator using automated controls; HUD excluded. Not a physical device.'
} > "$out/capture-report.txt"
: > "$raw/playlist.txt"

capture() {
  local clip=$1 expected=$2 finishing=$3 wait_limit=$4 trim=$5 still_at=$6
  local marker movie status="" start=0 payload=""
  marker="$container/Documents/rex-capture-$clip.txt"
  movie="$raw/$clip.mov"
  xcrun simctl terminate "$device" "$bundle" 2>/dev/null || true
  rm -f "$marker" "$movie"
  rm -rf "$container/Documents/rex-preview-frames"
  if [ -r "scripts/replays/$clip.json" ]; then
    payload=$(cat "scripts/replays/$clip.json")
  fi
  xcrun simctl terminate "$device" "$bundle" 2>/dev/null || true
  SIMCTL_CHILD_REX_CAPTURE_ROUTE="$payload" xcrun simctl launch "$device" "$bundle" \
    -AppleLanguages '(tr)' -AppleLocale tr_TR --rex-capture "$clip"
  # Start after iOS changes the display to the game's landscape orientation.
  sleep 2
  frames="$container/Documents/rex-preview-frames"
  printf 'Recording %s from native SpriteKit renderer\n' "$clip"
  if [ -z "$expected" ]; then
    sleep "$finishing"
    status="menu"
  else
    for ((i=0; i<wait_limit; i++)); do
      if [ -s "$marker" ]; then
        status=$(cat "$marker")
        break
      fi
      sleep 1
    done
    case "$status" in
      "$expected"*) ;;
      *) printf 'Unexpected %s result: %s\n' "$clip" "$status" >&2; exit 1;;
    esac
    sleep "$finishing"
  fi
  xcrun simctl terminate "$device" "$bundle" 2>/dev/null || true
  count=$(find "$frames" -name '*.jpg' | wc -l)
  printf 'Captured %s native scene frames for %s\n' "$count" "$clip"
  test "$count" -ge 40
  ffmpeg -nostdin -v error -y -framerate 10 -pattern_type glob -i "$frames/*.jpg" \
    -vf 'scale=trunc(iw/2)*2:trunc(ih/2)*2' -c:v libx264 -preset ultrafast -crf 19 -pix_fmt yuv420p "$movie"
  if [ "$trim" -gt 0 ]; then
    start=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$movie" \
      | awk -v keep="$trim" '{ if ($0 > keep) printf "%.3f", $0-keep; else print 0 }')
  fi
  ffmpeg -nostdin -v error -y -ss "$start" -i "$movie" \
    -vf "fps=30,scale=1600:900:force_original_aspect_ratio=decrease:force_divisible_by=2,pad=1600:900:(ow-iw)/2:(oh-ih)/2,setsar=1" \
    -c:v libx264 -preset fast -crf 22 -pix_fmt yuv420p -an "$raw/$clip.mp4"
  printf "file '%s.mp4'\n" "$clip" >> "$raw/playlist.txt"
  printf '%s: %s; duration=%s s\n' "$clip" "$status" "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$raw/$clip.mp4")" \
    >> "$out/capture-report.txt"
  ffmpeg -nostdin -v error -y -ss "$still_at" -i "$raw/$clip.mp4" -frames:v 1 \
    -vf scale=400:225 "$raw/$clip.jpg"
  test -s "$raw/$clip.jpg"
}

capture menu "" 5 0 0 2
capture tutorial room-cleared: 1 35 0 3
capture chase room-cleared: 1 60 0 13
capture shutter room-cleared: 2 75 0 24
# Record the full, real first chapter, then keep only its closing/result seconds.
capture chapter chapter-result:stars=2 5 220 8 6
capture selection "" 4 0 0 2
capture rex record: 2 40 0 6
capture teddy record: 2 45 0 7

ffmpeg -nostdin -v error -y -f concat -safe 0 -i "$raw/playlist.txt" \
  -c copy -movflags +faststart "$out/Rex-and-Teddy-oynanis.mp4"
ffprobe -v error -show_entries format=duration -of csv=p=0 "$out/Rex-and-Teddy-oynanis.mp4" \
  | awk '{ printf("Total: %s seconds\n",$0); if ($0 < 60 || $0 > 180) exit 1 }' >> "$out/capture-report.txt"
ffmpeg -nostdin -v error -y -i "$raw/tutorial.jpg" -i "$raw/chase.jpg" -i "$raw/shutter.jpg" \
  -i "$raw/chapter.jpg" -i "$raw/rex.jpg" -i "$raw/teddy.jpg" \
  -filter_complex '[0:v][1:v][2:v]hstack=inputs=3[top];[3:v][4:v][5:v]hstack=inputs=3[bottom];[top][bottom]vstack' \
  -frames:v 1 "$out/contact-sheet.jpg"
cat "$out/capture-report.txt"
