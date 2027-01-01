#!/usr/bin/env bash
set -euo pipefail

target="${1:?Usage: run-godot-check.sh res://tests/check_name.gd}"
safe_name="$(basename "$target" .gd)"
log_file="${RUNNER_TEMP:-/tmp}/godot-${safe_name}.log"

flags=()
if [[ "$safe_name" == "check_active" ]]; then flags+=(--fixed-fps 60); fi
Godot_v4.8-stable_linux.x86_64 --headless "${flags[@]}" --path . -s "$target" -- "${@:2}" 2>&1 | tee "$log_file"

if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:|[[:space:]]E [0-9]{1,2}:' "$log_file"; then
  echo "Godot emitted script/runtime errors while running ${target}."
  exit 1
fi
