#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Search tests: local search/filter and GitHub JSON parsing from a fixture.
# No live API call, so this test works offline in CI.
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
export DATA_DIR="$tmp/data/dwr"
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
# shellcheck source=/dev/null
source "$ROOT/lib/search.sh"

printf '== local search ==\n'
search_local "end4"
if [[ ${SEARCH_L_ID[0]:-} == end4 ]]; then
  pass "exact id ranks first"
else
  bad "exact id ranks first (got '${SEARCH_L_ID[0]:-}')"
fi

_has_id() { local id=$1 x; for x in "${SEARCH_L_ID[@]}"; do [[ $x == "$id" ]] && return 0; done; return 1; }

search_local "quickshell"
if (( ${#SEARCH_L_ID[@]} >= 2 )) && _has_id end4; then
  pass "purpose match finds entries"
else
  bad "purpose match finds entries"
fi

search_local "quickshell theming"
matched=${#SEARCH_L_ID[@]}
if (( matched >= 1 && matched < $(search_local "quickshell"; echo ${#SEARCH_L_ID[@]}) )); then
  pass "multiple words are ANDed"
else
  bad "multiple words are ANDed"
fi

search_local "zzz-no-such-dots"
if (( ${#SEARCH_L_ID[@]} == 0 )); then
  pass "no match returns no rows"
else
  bad "no match returns no rows"
fi

printf '\n== local filter ==\n'
filter_out=$(search_filter "quickshell")
if grep -Fxq end4 <<<"$filter_out"; then
  pass "search_filter matches purpose"
else
  bad "search_filter matches purpose"
fi
if [[ -z $(search_filter "zzz-no-such-dots") ]]; then
  pass "search_filter returns nothing for unknown words"
else
  bad "search_filter returns nothing for unknown words"
fi

printf '\n== github json parse (fixture) ==\n'
cat >"$tmp/gh.json" <<'JSON'
{
  "total_count": 2,
  "items": [
    {
      "full_name": "alpha/hyprland-dots",
      "html_url": "https://github.com/alpha/hyprland-dots",
      "default_branch": "main",
      "stargazers_count": 1200,
      "description": "First result\twith a tab"
    },
    {
      "full_name": "beta/dots",
      "html_url": "https://github.com/beta/dots",
      "default_branch": "master",
      "stargazers_count": 42,
      "description": null
    }
  ]
}
JSON

_check_github() {
  local tool=$1
  _search_parse_github "$tmp/gh.json" "$tool"
  [[ ${#SEARCH_G_NAME[@]} -eq 2 ]] || return 1
  [[ ${SEARCH_G_NAME[0]} == alpha/hyprland-dots ]] || return 1
  [[ ${SEARCH_G_URL[0]} == https://github.com/alpha/hyprland-dots ]] || return 1
  [[ ${SEARCH_G_BRANCH[0]} == main ]] || return 1
  [[ ${SEARCH_G_STARS[0]} == 1200 ]] || return 1
  [[ ${SEARCH_G_NAME[1]} == beta/dots ]] || return 1
  [[ ${SEARCH_G_BRANCH[1]} == master ]] || return 1
  [[ -z ${SEARCH_G_DESC[1]} ]] || return 1
}

if have python3; then
  if _check_github python3; then pass "python3 parser"; else bad "python3 parser"; fi
else
  printf 'skip python3 parser (python3 not found)\n'
fi
if have jq; then
  if _check_github jq; then pass "jq parser"; else bad "jq parser"; fi
else
  printf 'skip jq parser (jq not found)\n'
fi

printf '\n== result rows ==\n'
search_local "end4"
search_github() { :; }
SEARCH_G_NAME=("alpha/hyprland-dots")
SEARCH_G_URL=("https://github.com/alpha/hyprland-dots")
SEARCH_G_BRANCH=("main")
SEARCH_G_STARS=("1200")
SEARCH_G_DESC=("Example")
_search_build_results
if [[ ${RES_SRC[0]} == local && ${RES_SRC[${#RES_SRC[@]}-1]} == github ]] \
   && [[ ${RES_READY[${#RES_READY[@]}-1]} == manual && ${RES_PURPOSE[${#RES_PURPOSE[@]}-1]} == unverified ]]; then
  pass "rows carry source and external tags"
else
  bad "rows carry source and external tags"
fi

printf '\n== temporary github manifest ==\n'
(
  search_prepare_github_manifest() { :; }
)
if command -v true >/dev/null; then
  # The installer check needs the network; validate the template only.
  if [[ $(declare -f search_prepare_github_manifest) == *"notes=External GitHub result; unverified"* ]] \
     && [[ $(declare -f search_prepare_github_manifest) == *"readiness=manual"* ]] \
     && [[ $(declare -f search_prepare_github_manifest) == *"backup_config=yes"* ]]; then
    pass "manifest template fields"
  else
    bad "manifest template fields"
  fi
fi

if (( fail )); then
  printf '\n%d test(s) failed.\n' "$fail"
  exit 1
fi
printf '\nAll search tests passed.\n'
