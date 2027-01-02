#!/usr/bin/env bash
# Run after the editor import. Keep renderer settings in an isolated profile.
set -euo pipefail
export BOXING_MENU_DIR="${1:-${RUNNER_TEMP:-/tmp}/boxing-menu}"
mkdir -p "$BOXING_MENU_DIR"
profile="$(mktemp -d)"
trap 'rm -rf -- "$profile"' EXIT
timeout 100 xvfb-run -a env LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe XDG_DATA_HOME="$profile" \
  "${GODOT:-Godot_v4.8-stable_linux.x86_64}" --fixed-fps 60 --audio-driver Dummy \
  --resolution 1280x720 --path . --rendering-method gl_compatibility \
  -s res://scripts/record_menu.gd 2>&1 | tee "$profile/menu.log"
if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:' "$profile/menu.log"; then exit 1; fi
test -s "$BOXING_MENU_DIR/12-training.png"
