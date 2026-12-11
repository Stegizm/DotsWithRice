#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - state and ownership tracking

declare -gA _STATE_PATHS=()
declare -gA _STATE_PKGS=()
declare -gA _STATE_DIRS=()

state_init() {
  mkdir -p "$STATE_DIR" "$LOG_DIR" "$BACKUP_ROOT"
  : >>"$STATE_FILE"
  : >>"$OWNED_PATHS"
  : >>"$OWNED_PKGS"
  : >>"$CREATED_DIRS"

  _STATE_PATHS=()
  _STATE_PKGS=()
  _STATE_DIRS=()
  local x
  while IFS= read -r x; do [[ -n $x ]] && _STATE_PATHS["$x"]=1; done <"$OWNED_PATHS"
  while IFS= read -r x; do [[ -n $x ]] && _STATE_PKGS["$x"]=1; done <"$OWNED_PKGS"
  while IFS= read -r x; do [[ -n $x ]] && _STATE_DIRS["$x"]=1; done <"$CREATED_DIRS"
}

state_get() {
  local k=$1 def=${2:-} v
  v=$(grep -m1 "^$k=" "$STATE_FILE" 2>/dev/null | cut -d= -f2-)
  printf '%s' "${v:-$def}"
}

state_set() {
  (( DRY_RUN )) && return 0
  local k=$1 v=$2 tmp
  mkdir -p "$(dirname "$STATE_FILE")"
  : >>"$STATE_FILE"
  tmp=$(mktemp)
  grep -v "^$k=" "$STATE_FILE" >"$tmp" 2>/dev/null || true
  printf '%s=%s\n' "$k" "$v" >>"$tmp"
  mv "$tmp" "$STATE_FILE"
}

state_unset() {
  (( DRY_RUN )) && return 0
  local k=$1 tmp
  [[ -f $STATE_FILE ]] || return 0
  tmp=$(mktemp)
  grep -v "^$k=" "$STATE_FILE" >"$tmp" 2>/dev/null || true
  mv "$tmp" "$STATE_FILE"
}

state_active() { state_get active_dots ""; }
state_active_name() { state_get active_name ""; }

state_add_path() {
  (( DRY_RUN )) && return 0
  local p=$1
  [[ -n ${_STATE_PATHS["$p"]:-} ]] && return 0
  _STATE_PATHS["$p"]=1
  printf '%s\n' "$p" >>"$OWNED_PATHS"
}

state_add_pkg() {
  (( DRY_RUN )) && return 0
  local p=$1
  [[ -n ${_STATE_PKGS["$p"]:-} ]] && return 0
  _STATE_PKGS["$p"]=1
  printf '%s\n' "$p" >>"$OWNED_PKGS"
}

state_add_dir() {
  (( DRY_RUN )) && return 0
  local p=$1
  [[ -n ${_STATE_DIRS["$p"]:-} ]] && return 0
  _STATE_DIRS["$p"]=1
  printf '%s\n' "$p" >>"$CREATED_DIRS"
}

state_clear_owned() {
  (( DRY_RUN )) && return 0
  : >"$OWNED_PATHS"
  : >"$OWNED_PKGS"
  : >"$CREATED_DIRS"
  _STATE_PATHS=()
  _STATE_PKGS=()
  _STATE_DIRS=()
}

state_clear_active() {
  state_set active_dots ""
  state_set active_name ""
  state_set installed_at ""
}