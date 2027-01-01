#!/usr/bin/env bash
# Requires the Godot editor import, Mesa, Xvfb and FFmpeg.
set -euo pipefail
export BOXING_FRAMES="$(mktemp -d)"
trap 'rm -rf -- "$BOXING_FRAMES"' EXIT
xvfb-run -a env LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe \
  "${GODOT:-Godot_v4.8-stable_linux.x86_64}" --fixed-fps 60 --audio-driver Dummy \
  --resolution 960x540 --path . --rendering-method gl_compatibility \
  -s res://scripts/record_fixes.gd 2>&1 | tee "$BOXING_FRAMES/record.log"
if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:' "$BOXING_FRAMES/record.log"; then exit 1; fi
test -s "$BOXING_FRAMES/0287.jpg"
ffmpeg -nostdin -loglevel error -y -framerate 24 -i "$BOXING_FRAMES/%04d.jpg" \
  -an -c:v libx264 -preset fast -crf 15 -pix_fmt yuv420p -movflags +faststart \
  "${1:-${RUNNER_TEMP:-/tmp}/Boxing_Replay.mp4}"
