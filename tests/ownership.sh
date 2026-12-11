#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Ownership lifecycle test: uninstall removes owned files and keeps user files.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

export HOME="$tmp/home"
export XDG_STATE_HOME="$tmp/state"
export XDG_CONFIG_HOME="$tmp/config"
export XDG_DATA_HOME="$tmp/data"
ROOT_DIR="$ROOT"

# shellcheck source=/dev/null
source "$ROOT/lib/common.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/ui.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/state.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/backup.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/pkg.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/dots.sh"

state_init
mkdir -p "$HOME/.config/dwr-test"
printf 'owned\n' >"$HOME/.config/dwr-test/owned.conf"
printf 'user\n' >"$HOME/.config/dwr-test/user.conf"
state_add_path "$HOME/.config/dwr-test/owned.conf"
state_add_dir "$HOME/.config/dwr-test"
state_set active_dots "test"
state_set active_name "Ownership test"

dots_uninstall >/dev/null 2>&1

if [[ -e "$HOME/.config/dwr-test/owned.conf" ]]; then
  printf 'FAIL: owned file was not removed\n'
  exit 1
fi
if [[ ! -e "$HOME/.config/dwr-test/user.conf" ]]; then
  printf 'FAIL: user file was removed\n'
  exit 1
fi
printf 'ok ownership lifecycle\n'