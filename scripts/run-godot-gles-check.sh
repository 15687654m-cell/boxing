#!/usr/bin/env bash
set -euo pipefail

target="${1:?Usage: run-godot-gles-check.sh res://tests/check_texture_gles.gd}"
safe_name="$(basename "$target" .gd)"
log_file="${RUNNER_TEMP:-/tmp}/godot-gles-${safe_name}.log"

if ! command -v xvfb-run >/dev/null 2>&1; then
  sudo apt-get update
  sudo apt-get install -y xvfb libgl1-mesa-dri
fi

xvfb-run -a env LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe \
  Godot_v4.8-stable_linux.x86_64 --audio-driver Dummy --path . --rendering-method gl_compatibility \
  -s "$target" 2>&1 | tee "$log_file"

if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:|[[:space:]]E [0-9]{1,2}:' "$log_file"; then
  echo "Godot GLES3 emitted script/runtime/renderer errors while running ${target}."
  exit 1
fi
