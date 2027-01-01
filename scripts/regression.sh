#!/usr/bin/env bash
# Run independent checks even after one fails, then fail the whole group.
set -euo pipefail
case "${1:-}" in
  combat) tests=(check_live_combat check_contact check_angles check_series check_stability check_guard) ;;
  motion) tests=(check_arms check_active check_falls check_impact check_motion check_recordings) ;;
  presentation) tests=(check_atlas check_gym check_ringside check_soundscape check_studio check) ;;
  *) echo "Usage: $0 combat|motion|presentation" >&2; exit 2 ;;
esac
failed=()
for test in "${tests[@]}"; do
  echo "== $test =="
  if ! timeout 300 bash scripts/run-godot-check.sh "res://$test.gd"; then
    failed+=("$test")
  fi
done
if (("${#failed[@]}")); then
  printf 'Failed: %s\n' "${failed[@]}" >&2
  exit 1
fi
