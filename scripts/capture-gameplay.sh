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
record_pid=
stop_recording() {
  if [ -n "$record_pid" ]; then
    kill -INT "$record_pid" 2>/dev/null || true
    wait "$record_pid" || true
    record_pid=
  fi
}
trap stop_recording EXIT
trap 'exit 130' INT TERM

{
  printf 'Source: %s\n' "$(git rev-parse HEAD)"
  printf 'Simulator: %s\n' "$device"
  printf '%s\n' 'Real SpriteKit and UIKit output; automated game inputs; not a physical device.'
} > "$out/capture-report.txt"
: > "$raw/playlist.txt"

capture() {
  local clip=$1 expected=$2 briefing=$3 marker movie status=""
  marker="$container/Documents/rex-capture-$clip.txt"
  movie="$raw/$clip.mov"
  rm -f "$marker" "$movie"
  xcrun simctl terminate "$device" "$bundle" 2>/dev/null || true
  xcrun simctl launch "$device" "$bundle" -AppleLanguages '(tr)' -AppleLocale tr_TR --rex-capture "$clip"
  # Start after iOS changes the display to the game's landscape orientation.
  sleep 2
  xcrun simctl io "$device" recordVideo --codec=h264 "$movie" > "$raw/$clip.log" 2>&1 &
  record_pid=$!
  if [ -z "$expected" ]; then
    sleep "$briefing"
    status="menu"
  else
    for ((i=0; i<32; i++)); do
      if [ -s "$marker" ]; then
        status=$(cat "$marker")
        break
      fi
      kill -0 "$record_pid"
      sleep 1
    done
    case "$status" in
      "$expected"*) ;;
      *) printf 'Unexpected %s result: %s\n' "$clip" "$status" >&2; exit 1;;
    esac
    # Keep the native result panel or story clearance panel on screen.
    sleep "$briefing"
  fi
  stop_recording
  test -s "$movie" || { cat "$raw/$clip.log" >&2; exit 1; }
  ffmpeg -nostdin -v error -y -i "$movie" \
    -vf "fps=30,scale=1280:720:force_original_aspect_ratio=decrease:force_divisible_by=2,pad=1280:720:(ow-iw)/2:(oh-ih)/2,setsar=1" \
    -c:v libx264 -preset fast -crf 22 -pix_fmt yuv420p -an "$raw/$clip.mp4"
  printf "file '%s.mp4'\n" "$clip" >> "$raw/playlist.txt"
  printf '%s: %s; duration=%s s\n' "$clip" "$status" "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$raw/$clip.mp4")" \
    >> "$out/capture-report.txt"
  ffmpeg -nostdin -v error -y -ss 6 -i "$raw/$clip.mp4" -frames:v 1 \
    -vf scale=320:180 "$raw/$clip.jpg"
  test -s "$raw/$clip.jpg"
}

capture menu "" 8
capture story finished 5
capture forest finished 5
capture station finished 5
capture rex record: 5
capture teddy record: 5
capture records "" 8

ffmpeg -nostdin -v error -y -f concat -safe 0 -i "$raw/playlist.txt" \
  -c copy -movflags +faststart "$out/Rex-and-Teddy-oynanis.mp4"
ffprobe -v error -show_entries format=duration -of csv=p=0 "$out/Rex-and-Teddy-oynanis.mp4" \
  | awk '{ printf("Total: %s seconds\n",$0); if ($0 < 60 || $0 > 180) exit 1 }' >> "$out/capture-report.txt"
# A frame from each playable clip, for rapid visual review before delivery.
ffmpeg -nostdin -v error -y -i "$raw/story.jpg" -i "$raw/forest.jpg" -i "$raw/station.jpg" \
  -i "$raw/rex.jpg" -i "$raw/teddy.jpg" -i "$raw/records.jpg" \
  -filter_complex '[0:v][1:v][2:v]hstack=inputs=3[top];[3:v][4:v][5:v]hstack=inputs=3[bottom];[top][bottom]vstack' \
  -frames:v 1 "$out/contact-sheet.jpg"
cat "$out/capture-report.txt"
