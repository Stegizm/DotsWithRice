#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - dots search (local registry + live GitHub)

SEARCH_SELECTED_ID=""
SEARCH_SELECTED_NAME=""
SEARCH_SELECTED_MANIFEST=""

SEARCH_CACHE_TTL=600

_search_lower() { printf '%s' "$1" | LC_ALL=C tr '[:upper:]' '[:lower:]'; }

_search_can_github() { have jq || have python3; }

_search_json_tool() {
  if have jq; then printf 'jq'
  elif have python3; then printf 'python3'
  else return 1
  fi
}

# --- Local search ----------------------------------------------------------
# search_filter <words> -> prints the ids of local manifests that contain every
# word in id, name, description, includes, purpose or notes (case-insensitive,
# locale-safe). Used by search_local and by the "/" filter in dots_choose.
search_filter() {
  local query=$1
  local -a terms=()
  local i mf tmpmf hay term ok
  dots_load_registry
  read -ra terms <<<"$(_search_lower "$query")"
  for ((i=0; i<${#REG_ID[@]}; i++)); do
    mf=${REG_MANIFEST[i]}
    [[ $mf =~ ^https?:// ]] && continue
    tmpmf=$mf
    [[ $tmpmf == /* ]] || tmpmf="$ROOT_DIR/$tmpmf"
    [[ -r $tmpmf ]] || continue
    manifest_parse "$tmpmf" 2>/dev/null || continue
    hay=$(_search_lower "${REG_ID[i]}
${REG_NAME[i]}
${M[description]:-}
${M[includes]:-}
${M[purpose]:-}
${M[notes]:-}")
    ok=1
    for term in "${terms[@]}"; do
      [[ -z $term ]] && continue
      [[ $hay == *"$term"* ]] || { ok=0; break; }
    done
    (( ok )) && printf '%s\n' "${REG_ID[i]}"
  done
  return 0
}

search_local() {
  local query=$1
  SEARCH_L_ID=(); SEARCH_L_NAME=(); SEARCH_L_TYPE=(); SEARCH_L_DIFF=()
  SEARCH_L_READY=(); SEARCH_L_PURPOSE=(); SEARCH_L_REF=(); SEARCH_L_DESC=()
  SEARCH_L_DIFF=()

  dots_load_registry
  local qn
  qn=$(_search_lower "$query")
  local -a terms=()
  read -ra terms <<<"$qn"

  local i mf id name desc inc notes purpose hay score term
  local -a t_id=() t_name=() t_type=() t_diff=() t_ready=() t_purpose=() t_ref=() t_desc=() t_score=()

  for ((i=0; i<${#REG_ID[@]}; i++)); do
    mf=${REG_MANIFEST[i]}
    [[ $mf =~ ^https?:// ]] && continue
    local tmpmf=$mf
    [[ $tmpmf == /* ]] || tmpmf="$ROOT_DIR/$tmpmf"
    [[ -r $tmpmf ]] || continue
    manifest_parse "$tmpmf" 2>/dev/null || continue

    id=${REG_ID[i]}
    name=${REG_NAME[i]}
    desc=${M[description]:-}
    inc=${M[includes]:-}
    notes=${M[notes]:-}
    purpose=${M[purpose]:-}

    hay=$(_search_lower "$id
$name
$desc
$inc
$purpose
$notes")

    if ((${#terms[@]})); then
      local ok=1
      for term in "${terms[@]}"; do
        [[ -z $term ]] && continue
        [[ $hay == *"$term"* ]] || { ok=0; break; }
      done
      (( ok )) || continue
    fi

    score=0
    [[ -z $qn ]] && score=1
    local idl namel descl purpl incl
    idl=$(_search_lower "$id")
    namel=$(_search_lower "$name")
    descl=$(_search_lower "$desc")
    purpl=$(_search_lower "$purpose")
    incl=$(_search_lower "$inc")
    if [[ -n $qn && ( $qn == "$idl" || $qn == "$namel" ) ]]; then
      score=$((score + 100))
    fi
    for term in "${terms[@]}"; do
      [[ -z $term ]] && continue
      [[ $namel == *"$term"* ]] && score=$((score + 50))
      [[ $idl == *"$term"* ]] && score=$((score + 30))
      [[ $descl == *"$term"* ]] && score=$((score + 10))
      [[ $incl == *"$term"* ]] && score=$((score + 5))
      [[ $purpl == *"$term"* ]] && score=$((score + 5))
    done

    t_id+=("$id"); t_name+=("$name")
    t_type+=("${M[type]:-dots}"); t_diff+=("${M[difficulty]:-medium}")
    t_ready+=("${M[readiness]:-partial}"); t_purpose+=("${M[purpose]:-daily}")
    t_ref+=("$mf"); t_desc+=("$desc"); t_score+=("$score")
  done

  local tmp score idx
  tmp=$(mktemp)
  for i in "${!t_score[@]}"; do printf '%s\t%s\n' "${t_score[i]}" "$i" >>"$tmp"; done
  while IFS=$'\t' read -r score idx; do
    SEARCH_L_ID+=("${t_id[idx]}"); SEARCH_L_NAME+=("${t_name[idx]}")
    SEARCH_L_TYPE+=("${t_type[idx]}"); SEARCH_L_DIFF+=("${t_diff[idx]}")
    SEARCH_L_READY+=("${t_ready[idx]}"); SEARCH_L_PURPOSE+=("${t_purpose[idx]}")
    SEARCH_L_REF+=("${t_ref[idx]}"); SEARCH_L_DESC+=("${t_desc[idx]}")
  done < <(sort -rn "$tmp")
  rm -f "$tmp"
}

# --- GitHub search ---------------------------------------------------------
_search_parse_github() {
  local file=$1 tool=$2 tmp
  SEARCH_G_NAME=(); SEARCH_G_URL=(); SEARCH_G_BRANCH=(); SEARCH_G_STARS=(); SEARCH_G_DESC=()
  tmp=$(mktemp)
  if [[ $tool == jq ]]; then
    jq -r '.items[]? | [.full_name, .html_url, .default_branch, ((.stargazers_count // 0)|tostring), (.description // "")] | @tsv' \
      "$file" >"$tmp" 2>/dev/null || true
  else
    python3 - "$file" >"$tmp" 2>/dev/null <<'PY'
import sys, json
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    sys.exit()
for r in data.get("items", []):
    name = r.get("full_name", "")
    url = r.get("html_url", "")
    branch = r.get("default_branch", "main")
    stars = str(r.get("stargazers_count", 0))
    desc = (r.get("description") or "").replace("\t", " ").replace("\n", " ")
    print("\t".join([name, url, branch, stars, desc]))
PY
  fi
  local name url branch stars desc
  while IFS=$'\t' read -r name url branch stars desc; do
    [[ -n $name ]] || continue
    SEARCH_G_NAME+=("$name")
    SEARCH_G_URL+=("$url")
    SEARCH_G_BRANCH+=("${branch:-main}")
    SEARCH_G_STARS+=("${stars:-0}")
    SEARCH_G_DESC+=("$desc")
  done <"$tmp"
  rm -f "$tmp"
}

search_github() {
  local query=$1 tool cache dir key now age
  SEARCH_G_NAME=(); SEARCH_G_URL=(); SEARCH_G_BRANCH=(); SEARCH_G_STARS=(); SEARCH_G_DESC=()

  tool=$(_search_json_tool) || { warn "GitHub search needs jq or python3; local search still works."; return 1; }

  dir="$DATA_DIR/search"
  mkdir -p "$dir"
  key=$(printf '%s' "$query" | sha256sum | awk '{print $1}')
  cache="$dir/gh-$key.json"
  now=$(date +%s)

  if [[ -s $cache ]]; then
    age=$(( now - $(stat -c %Y "$cache" 2>/dev/null || echo 0) ))
    if (( age < SEARCH_CACHE_TTL )); then
      _search_parse_github "$cache" "$tool"
      return 0
    fi
  fi

  local -a hdr=(-H 'Accept: application/vnd.github+json')
  [[ -n ${GITHUB_TOKEN:-} ]] && hdr+=(-H "Authorization: Bearer $GITHUB_TOKEN")

  if ! curl -fsSL "${hdr[@]}" --get \
      --data-urlencode "q=$query ${COMPOSITOR:-hyprland} dotfiles" \
      --data 'sort=stars' --data 'order=desc' --data 'per_page=15' \
      https://api.github.com/search/repositories -o "$cache"; then
    rm -f "$cache"
    warn "GitHub search failed (network or rate limit). Local results are shown."
    return 1
  fi

  _search_parse_github "$cache" "$tool"
}

_search_github_installer() {
  local full=$1 tool json names cand
  tool=$(_search_json_tool) || return 1
  local -a hdr=(-H 'Accept: application/vnd.github+json')
  [[ -n ${GITHUB_TOKEN:-} ]] && hdr+=(-H "Authorization: Bearer $GITHUB_TOKEN")

  json=$(mktemp)
  if ! curl -fsSL "${hdr[@]}" "https://api.github.com/repos/$full/contents/" -o "$json" 2>/dev/null; then
    rm -f "$json"
    return 1
  fi
  if [[ $tool == jq ]]; then
    names=$(jq -r '.[]?.name' "$json" 2>/dev/null)
  else
    names=$(python3 - "$json" 2>/dev/null <<'PY'
import sys, json
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    sys.exit()
for item in data:
    print(item.get("name", ""))
PY
)
  fi
  rm -f "$json"

  for cand in install.sh install setup.sh setup; do
    if grep -Fxq "$cand" <<<"$names"; then
      printf '%s' "$cand"
      return 0
    fi
  done
  return 1
}

search_prepare_github_manifest() {
  local full=$1 url=$2 branch=$3 desc=$4 id mf inst
  inst=$(_search_github_installer "$full") || {
    warn "No supported installer found in $full (looked for install.sh/install/setup.sh/setup)."
    return 1
  }
  id="github-$(printf '%s' "$full" | LC_ALL=C tr '/.' '--' | tr -cd 'A-Za-z0-9_-')"
  mf="$DATA_DIR/tmp/search-$id.manifest"
  mkdir -p "$DATA_DIR/tmp"
  desc=${desc//$'\t'/ }; desc=${desc//$'\n'/ }
  {
    printf 'id=%s\n' "$id"
    printf 'name=%s\n' "$full"
    printf 'description=%s\n' "${desc:-External GitHub repository}"
    printf 'repo=%s\n' "$url"
    printf 'branch=%s\n' "${branch:-main}"
    printf 'install_mode=installer\n'
    printf 'installer=%s\n' "$inst"
    printf 'multilib=yes\n'
    printf 'gpu_mode=offload\n'
    printf 'compositor=%s\n' "${COMPOSITOR:-hyprland}"
    printf 'backup_config=yes\n'
    printf 'type=dots\n'
    printf 'difficulty=hard\n'
    printf 'purpose=daily\n'
    printf 'readiness=manual\n'
    printf 'includes=Unknown (external repository)\n'
    printf 'expect=External GitHub repository. The launcher runs its installer after confirmation and backs up ~/.config.\n'
    printf 'notes=External GitHub result; unverified\n'
  } >"$mf"
  printf '%s' "$mf"
}

# --- Result rows -----------------------------------------------------------
# One row layout for the TUI and the CLI, matching the dots table.
_search_build_results() {
  local i p
  RES_SRC=(); RES_NAME=(); RES_TYPE=(); RES_DIFF=(); RES_READY=()
  RES_PURPOSE=(); RES_ID=(); RES_REF=(); RES_URL=(); RES_BRANCH=(); RES_DESC=()
  for ((i=0; i<${#SEARCH_L_ID[@]}; i++)); do
    p=$(_dots_purpose_short "${SEARCH_L_PURPOSE[i]}")
    RES_SRC+=("local")
    RES_NAME+=("${SEARCH_L_NAME[i]}")
    RES_TYPE+=("${SEARCH_L_TYPE[i]}")
    RES_DIFF+=("${SEARCH_L_DIFF[i]}")
    RES_READY+=("${SEARCH_L_READY[i]}")
    RES_PURPOSE+=("${p:-${SEARCH_L_PURPOSE[i]}}")
    RES_ID+=("${SEARCH_L_ID[i]}")
    RES_REF+=("${SEARCH_L_REF[i]}")
    RES_URL+=(""); RES_BRANCH+=(""); RES_DESC+=("${SEARCH_L_DESC[i]}")
  done
  for ((i=0; i<${#SEARCH_G_NAME[@]}; i++)); do
    RES_SRC+=("github")
    RES_NAME+=("${SEARCH_G_NAME[i]}")
    RES_TYPE+=("external")
    RES_DIFF+=("hard")
    RES_READY+=("manual")
    RES_PURPOSE+=("unverified")
    RES_ID+=(""); RES_REF+=("")
    RES_URL+=("${SEARCH_G_URL[i]}")
    RES_BRANCH+=("${SEARCH_G_BRANCH[i]}")
    RES_DESC+=("${SEARCH_G_DESC[i]}")
  done
}

_search_print_table() {
  local i
  dots_table_header yes
  for ((i=0; i<${#RES_NAME[@]}; i++)); do
    dots_table_row 0 "$((i+1))" "${RES_NAME[i]}" "${RES_TYPE[i]}" \
      "${RES_DIFF[i]}" "${RES_READY[i]}" "${RES_PURPOSE[i]}" "${RES_SRC[i]}"
  done
}

# Select row $1 (0-based). Local rows set the selection directly; GitHub rows
# ask for confirmation and build a temporary manifest with an installer.
_search_select_result() {
  local sel=$1
  if [[ ${RES_SRC[sel]} == local ]]; then
    SEARCH_SELECTED_ID=${RES_ID[sel]}
    SEARCH_SELECTED_NAME=${RES_NAME[sel]}
    SEARCH_SELECTED_MANIFEST=${RES_REF[sel]}
    return 0
  fi

  local mf
  ui_header
  ui_title "External GitHub result (unverified)"
  printf '  Repo   : %s\n' "${RES_NAME[sel]}"
  printf '  URL    : %s\n' "${RES_URL[sel]}"
  printf '  Stars  : %s\n' "${SEARCH_G_STARS[sel]:-?}"
  printf '  About  : %s\n\n' "${RES_DESC[sel]:-No description}"
  warn "This repository is third-party code and is not verified by the launcher."
  warn "The installer runs after confirmation and backs up ~/.config."
  printf '  Tip: inspect the repo, or try it with --dry-run first.\n\n'
  confirm "Install this repository?" n || return 1
  mf=$(search_prepare_github_manifest "${RES_NAME[sel]}" "${RES_URL[sel]}" "${RES_BRANCH[sel]}" "${RES_DESC[sel]}") || return 1
  SEARCH_SELECTED_ID="github-${RES_NAME[sel]//\//-}"
  SEARCH_SELECTED_NAME=${RES_NAME[sel]}
  SEARCH_SELECTED_MANIFEST=$mf
  return 0
}

# --- Search results menu ---------------------------------------------------
search_results_menu() {
  local total=$(( ${#SEARCH_L_ID[@]} + ${#SEARCH_G_NAME[@]} ))
  local i sel=0 key rest num
  if (( total == 0 )); then
    info "No matching dots found."
    return 1
  fi
  _search_build_results

  if [[ ! -t 0 || ! -t 1 ]]; then
    _search_print_table
    return 1
  fi

  printf '\033[?25l'
  while true; do
    ui_clear
    ui_title "Search results"
    ui_hr
    printf '\n'
    _search_print_table
    printf '\n%s  ↑/↓ or j/k • Enter: install/select • i: info • q: cancel%s\n' "$C_DIM" "$C_RESET"
    IFS= read -rsn1 key || { printf '\033[?25h'; return 1; }
    case $key in
      $'\e')
        IFS= read -rsn2 -t 0.05 rest || rest=""
        case $rest in
          '[A') sel=$((sel-1)) ;;
          '[B') sel=$((sel+1)) ;;
        esac
        ;;
      k|K) sel=$((sel-1)) ;;
      j|J) sel=$((sel+1)) ;;
      i|I)
        if [[ ${RES_SRC[sel]} == local ]]; then
          dots_show_info "${RES_ID[sel]}" "${RES_REF[sel]}"
        else
          ui_clear
          ui_header
          ui_title "GitHub result"
          printf '  %s\n' "${RES_NAME[sel]}"
          printf '  %s\n' "${RES_URL[sel]}"
          printf '  %s\n' "${RES_DESC[sel]:-No description}"
          ui_hr
        fi
        ui_pause
        continue
        ;;
      q|Q) printf '\033[?25h'; return 1 ;;
      ''|$'\n') break ;;
      *)
        if [[ $key =~ ^[0-9]$ ]]; then
          IFS= read -rsn1 -t 0.3 rest || rest=""
          if [[ $rest =~ ^[0-9]$ ]]; then
            num=$((10#$key * 10 + 10#$rest))
          else
            num=$((10#$key))
          fi
          if (( num >= 1 && num <= total )); then sel=$((num-1)); fi
        fi
        ;;
    esac
    (( sel < 0 )) && sel=$((total-1))
    (( sel >= total )) && sel=0
  done
  printf '\033[?25h'
  _search_select_result "$sel"
}

search_menu() {
  SEARCH_SELECTED_ID=""; SEARCH_SELECTED_NAME=""; SEARCH_SELECTED_MANIFEST=""
  local query
  query=$(ui_input "Search dots (empty = local list)")
  search_local "$query"
  if [[ -n $query ]]; then
    if _search_can_github; then
      info "Searching GitHub..."
      search_github "$query" || true
    else
      warn "GitHub search skipped: install jq or python3."
    fi
  fi
  search_results_menu
}

# CLI: print the table, then (in a terminal) offer to install one result.
search_cli() {
  local query=$1 choice
  SEARCH_SELECTED_ID=""; SEARCH_SELECTED_NAME=""; SEARCH_SELECTED_MANIFEST=""
  search_local "$query"
  if [[ -n $query ]]; then
    if _search_can_github; then
      search_github "$query" || true
    else
      warn "GitHub search skipped: install jq or python3."
    fi
  fi

  if (( ${#SEARCH_L_ID[@]} + ${#SEARCH_G_NAME[@]} == 0 )); then
    info "No matching dots found."
    return 1
  fi
  _search_build_results
  _search_print_table
  printf '\n%s  Local rows install directly. GitHub rows are external and unverified.%s\n' "$C_DIM" "$C_RESET"

  [[ -t 0 && -t 1 ]] || return 0
  choice=$(ui_input "Install # (empty = exit)")
  [[ $choice =~ ^[0-9]+$ ]] || return 0
  (( choice >= 1 && choice <= ${#RES_NAME[@]} )) || { warn "Invalid selection."; return 1; }
  _search_select_result "$((choice-1))"
}
