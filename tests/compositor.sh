#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Compositor/Niri tests: session command, PrismLand manifest and assets.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
fail=0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

pass() { printf 'ok   %s\n' "$*"; }
bad()  { printf 'FAIL %s\n' "$*"; fail=$((fail+1)); }

export HOME="$tmp/home"
export XDG_STATE_HOME="$tmp/state"
export XDG_CONFIG_HOME="$tmp/config"
export XDG_DATA_HOME="$tmp/data"
ROOT_DIR="$ROOT"
mkdir -p "$HOME"

# shellcheck source=/dev/null
source "$ROOT/lib/common.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/ui.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/state.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/dots.sh"

COMPOSITOR=niri
if [[ $(default_session_cmd) == niri-session ]]; then
  pass "niri session command"
else
  bad "niri session command"
fi
COMPOSITOR=hyprland
if [[ $(default_session_cmd) == Hyprland ]]; then
  pass "hyprland session command"
else
  bad "hyprland session command"
fi

manifest_parse "$ROOT/dots/manifests/prismland.manifest"
if [[ ${M[compositor]:-} == niri && ${M[recommended_preset]:-} == all-in-one ]]; then
  pass "PrismLand manifest compositor/preset"
else
  bad "PrismLand manifest compositor/preset"
fi
if dots_eval_validate; then
  pass "PrismLand evaluation"
else
  bad "PrismLand evaluation"
fi
if [[ -x "$ROOT/assets/prismland/bin/prismland-setup" && -f "$ROOT/assets/prismland/niri/config.kdl" ]]; then
  pass "PrismLand assets"
else
  bad "PrismLand assets"
fi

if (( fail )); then
  printf '\n%d test(s) failed.\n' "$fail"
  exit 1
fi
printf '\nAll compositor tests passed.\n'