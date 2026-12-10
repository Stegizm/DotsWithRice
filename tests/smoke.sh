#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - smoke tests (do not modify the system)
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
fail=0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

pass() { printf 'ok   %s\n' "$*"; }
bad()  { printf 'FAIL %s\n' "$*"; fail=$((fail+1)); }

printf '== bash -n ==\n'
while IFS= read -r -d '' f; do
  if bash -n "$f"; then pass "${f#"$ROOT"/}"; else bad "${f#"$ROOT"/}"; fi
done < <(find "$ROOT" -type f \( -name '*.sh' -o -path "$ROOT/bin/*" \) -print0)

printf '\n== self-test (isolated XDG/HOME) ==\n'
if HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/config" \
   XDG_DATA_HOME="$tmp/data" "$ROOT/launcher.sh" --self-test; then
  pass "self-test"
else
  bad "self-test"
fi

printf '\n== manifest parser ==\n'
(
  export HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
  ROOT_DIR="$ROOT"
  # shellcheck source=/dev/null
  source "$ROOT/lib/common.sh"
  # shellcheck source=/dev/null
  source "$ROOT/lib/state.sh"
  # shellcheck source=/dev/null
  source "$ROOT/lib/dots.sh"
  manifest_parse "$ROOT/dots/manifests/example.manifest"
  [[ ${M[id]} == example && ${M[install_mode]} == manifest && ${M[copy]} == *:* ]]
) && pass "example manifest" || bad "example manifest"

printf '\n== dots registry ==\n'
(
  ROOT_DIR="$ROOT"
  # shellcheck source=/dev/null
  source "$ROOT/lib/common.sh"
  # shellcheck source=/dev/null
  source "$ROOT/lib/state.sh"
  # shellcheck source=/dev/null
  source "$ROOT/lib/dots.sh"
  dots_load_registry
  ((${#REG_ID[@]} >= 1))
) && pass "registry" || bad "registry"

printf '\n== list and info ==\n'
list_out=$(HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/config" \
  XDG_DATA_HOME="$tmp/data" "$ROOT/launcher.sh" --list)
if [[ $list_out == *PURPOSE* && $list_out == *READY* ]]; then
  pass "list evaluation columns"
else
  bad "list evaluation columns"
fi
info_out=$(HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/config" \
  XDG_DATA_HOME="$tmp/data" "$ROOT/launcher.sh" --info example)
if [[ $info_out == *Readiness* && $info_out == *Includes* && $info_out == *'After install'* ]]; then
  pass "info evaluation and details"
else
  bad "info evaluation and details"
fi

if (( fail )); then
  printf '\n%d test(s) failed.\n' "$fail"
  exit 1
fi
printf '\nAll smoke tests passed.\n'