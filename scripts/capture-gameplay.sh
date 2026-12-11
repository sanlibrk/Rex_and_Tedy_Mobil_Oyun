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
cat > "$raw/record.py" <<'RECORD_PY'
import pathlib, subprocess, sys, time

device, movie, stop = sys.argv[1:]
stop = pathlib.Path(stop)
folder = pathlib.Path(movie + ".frames")
folder.mkdir(exist_ok=True)
frames = []
started = time.monotonic()
errors = []
while not stop.exists() and time.monotonic() - started < 270:
    sample = time.monotonic()
    path = folder / ("%05d.png" % len(frames))
    try:
        result = subprocess.run(
            ["xcrun", "simctl", "io", device, "screenshot", str(path)],
            capture_output=True, text=True, timeout=6,
        )
        if result.returncode == 0 and path.is_file() and path.stat().st_size > 0:
            frames.append((path.name, sample))
        else:
            errors.append(result.stderr.strip())
    except subprocess.TimeoutExpired:
        errors.append("Simulator screenshot timed out")
    if len(errors) >= 5 and len(frames) < 2:
        break
    time.sleep(max(0.0, 0.12 - (time.monotonic() - sample)))
ended = time.monotonic()
if len(frames) < 10 or not stop.exists():
    sys.exit("Insufficient Simulator frames (%d): %s" % (len(frames), errors[-5:]))
times = [t for _, t in frames[1:]] + [ended]
playlist = folder / "frames.ffconcat"
with playlist.open("w") as f:
    f.write("ffconcat version 1.0\n")
    for (name, timepoint), next_time in zip(frames, times):
        f.write("file '%s'\nduration %.4f\n" % (name, max(0.04, next_time - timepoint)))
    f.write("file '%s'\n" % frames[-1][0])
print("Captured %d actual frames over %.2f seconds" % (len(frames), ended-started), flush=True)
subprocess.run(
    ["ffmpeg", "-nostdin", "-v", "error", "-y", "-f", "concat", "-safe", "0",
     "-i", str(playlist), "-vf", "fps=24,scale=trunc(iw/2)*2:trunc(ih/2)*2",
     "-c:v", "libx264", "-preset", "ultrafast", "-crf", "19", "-pix_fmt", "yuv420p", movie],
    check=True, timeout=180,
)
RECORD_PY
record_pid=
record_stop=
stop_recording() {
  if [ -n "$record_pid" ]; then
    local code=0
    : > "$record_stop"
    wait "$record_pid" || code=$?
    record_pid=
    return "$code"
  fi
}
trap 'stop_recording || true' EXIT
trap 'exit 130' INT TERM

{
  printf 'Source: %s\n' "$(git rev-parse HEAD)"
  printf 'Simulator: %s\n' "$device"
  printf '%s\n' 'Actual iPhone Simulator display frames with measured capture timing; fixed 60 Hz automated inputs; not a physical device.'
} > "$out/capture-report.txt"
: > "$raw/playlist.txt"

capture() {
  local clip=$1 expected=$2 finishing=$3 wait_limit=$4 trim=$5 still_at=$6
  local marker movie status="" start=0 payload=""
  marker="$container/Documents/rex-capture-$clip.txt"
  movie="$raw/$clip.mov"
  rm -f "$marker" "$movie"
  if [ -r "scripts/replays/$clip.json" ]; then
    payload=$(cat "scripts/replays/$clip.json")
  fi
  xcrun simctl terminate "$device" "$bundle" 2>/dev/null || true
  SIMCTL_CHILD_REX_CAPTURE_ROUTE="$payload" xcrun simctl launch "$device" "$bundle" \
    -AppleLanguages '(tr)' -AppleLocale tr_TR --rex-capture "$clip"
  # Start after iOS changes the display to the game's landscape orientation.
  sleep 2
  record_stop="$raw/$clip.stop"
  rm -f "$record_stop"
  printf 'Recording %s\n' "$clip"
  python3 "$raw/record.py" "$device" "$movie" "$record_stop" > "$raw/$clip.log" 2>&1 &
  record_pid=$!
  if [ -z "$expected" ]; then
    sleep "$finishing"
    status="menu"
  else
    for ((i=0; i<wait_limit; i++)); do
      if [ -s "$marker" ]; then
        status=$(cat "$marker")
        break
      fi
      kill -0 "$record_pid" || { cat "$raw/$clip.log" >&2; exit 1; }
      sleep 1
    done
    case "$status" in
      "$expected"*) ;;
      *) printf 'Unexpected %s result: %s\n' "$clip" "$status" >&2; exit 1;;
    esac
    sleep "$finishing"
  fi
  printf 'Finalizing %s\n' "$clip"
  stop_recording || { cat "$raw/$clip.log" >&2; exit 1; }
  test -s "$movie" || { cat "$raw/$clip.log" >&2; exit 1; }
  cat "$raw/$clip.log"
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
