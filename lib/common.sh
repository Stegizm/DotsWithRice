#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - common helpers (logging, sudo, dry-run, settings)

: "${APP_NAME:=DWR Launcher}"
: "${APP_ID:=dwr}"
: "${APP_VERSION:=0.3.3}"
: "${COMPOSITOR:=hyprland}"
: "${ROOT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/$APP_ID"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/$APP_ID"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/$APP_ID"
SETTINGS_FILE="$CONFIG_DIR/settings.conf"
STATE_FILE="$STATE_DIR/state.conf"
OWNED_PATHS="$STATE_DIR/owned.paths"
OWNED_PKGS="$STATE_DIR/owned.pkgs"
CREATED_DIRS="$STATE_DIR/created.dirs"
LOG_DIR="$STATE_DIR/logs"
BACKUP_ROOT="$STATE_DIR/backups"
LOG_FILE=""
BACKUP_DIR=""
DRY_RUN="${DRY_RUN:-0}"
ASSUME_YES="${ASSUME_YES:-0}"
AUR_HELPER=""
SUDO_KEEPALIVE_PID=""

if [[ -t 1 && -z "${NO_COLOR:-}" && ${TERM:-} != dumb ]]; then
  C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'; C_DIM=$'\033[2m'
  C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'
  C_BLUE=$'\033[34m'; C_CYAN=$'\033[36m'; C_MAG=$'\033[35m'
else
  C_RESET=""; C_BOLD=""; C_DIM=""; C_RED=""; C_GREEN=""; C_YELLOW=""
  C_BLUE=""; C_CYAN=""; C_MAG=""
fi

have() { command -v "$1" >/dev/null 2>&1; }

log_init() {
  mkdir -p "$LOG_DIR" "$STATE_DIR" "$CONFIG_DIR" "$DATA_DIR"
  LOG_FILE="$LOG_DIR/$(date +%Y%m%d-%H%M%S).log"
  : >"$LOG_FILE"
  ls -1t "$LOG_DIR"/*.log 2>/dev/null | tail -n +21 | xargs -r rm -f
}

_log() {
  local lvl=$1; shift
  [[ -n "$LOG_FILE" ]] || return 0
  printf '[%s] [%s] %s\n' "$(date +%H:%M:%S)" "$lvl" "$*" >>"$LOG_FILE"
}
log()  { _log INFO "$*"; }
logw() { _log WARN "$*"; }
loge() { _log ERROR "$*"; }

info() { printf '%s\n' "${C_BLUE}::${C_RESET} $*"; log "$*"; }
ok()   { printf '%s\n' "${C_GREEN}ok${C_RESET} $*"; log "$*"; }
warn() { printf '%s\n' "${C_YELLOW}!${C_RESET} $*" >&2; logw "$*"; }
err()  { printf '%s\n' "${C_RED}x${C_RESET} $*" >&2; loge "$*"; }
die()  { err "$*"; exit 1; }

run() {
  log "RUN: $*"
  if (( DRY_RUN )); then printf '%s\n' "${C_DIM}[dry-run]${C_RESET} $*"; return 0; fi
  "$@"
}

as_root() {
  if [[ ${EUID:-$(id -u)} -eq 0 ]]; then
    die "Do not run this tool as root. Run it as your normal user; sudo is used automatically."
  fi
  log "ROOT: $*"
  if (( DRY_RUN )); then printf '%s\n' "${C_DIM}[dry-run][sudo]${C_RESET} $*"; return 0; fi
  sudo "$@"
}

sudo_keepalive() {
  (( DRY_RUN )) && return 0
  have sudo || die "sudo not found."
  sudo -v || die "Could not obtain sudo privileges."
  ( while true; do sudo -n true 2>/dev/null; sleep 50; done ) </dev/null >/dev/null 2>&1 &
  SUDO_KEEPALIVE_PID=$!
}

sudo_keepalive_stop() {
  [[ -n "$SUDO_KEEPALIVE_PID" ]] && kill "$SUDO_KEEPALIVE_PID" 2>/dev/null
  SUDO_KEEPALIVE_PID=""
}

confirm() {
  local prompt=${1:-"Continue?"} default=${2:-n} ans
  (( ASSUME_YES )) && return 0
  [[ -t 0 ]] || return 1
  if [[ $default == y ]]; then prompt="$prompt [Y/n] "; else prompt="$prompt [y/N] "; fi
  printf '%s' "$prompt" >&2
  read -r ans || ans=""
  ans=${ans:-$default}
  [[ $ans =~ ^[Yy]$ ]]
}

# --- Settings --------------------------------------------------------------
settings_defaults() {
  GPU_MODE="offload"          # offload | nvidia
  POWER_DAEMON="ppd"          # ppd | none
  INSTALL_GAME_PKGS="ask"     # ask | yes | no  (custom preset only)
  INSTALL_BASE_STACK="ask"    # ask | yes | no  (custom preset only)
  INSTALL_DEV_STACK="ask"     # ask | yes | no  (custom preset only)
  INSTALL_DM="ask"            # ask | yes | no  (custom preset only)
  KEEP_PKGS="ask"             # ask | yes | no
  FULL_UPGRADE="yes"          # ask | yes | no
}

settings_load() {
  settings_defaults
  if [[ -r "$SETTINGS_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$SETTINGS_FILE"
  fi
}

settings_save() {
  mkdir -p "$CONFIG_DIR"
  {
    printf '# %s settings\n' "$APP_NAME"
    printf 'GPU_MODE=%q\n' "$GPU_MODE"
    printf 'POWER_DAEMON=%q\n' "$POWER_DAEMON"
    printf 'INSTALL_GAME_PKGS=%q\n' "$INSTALL_GAME_PKGS"
    printf 'INSTALL_BASE_STACK=%q\n' "$INSTALL_BASE_STACK"
    printf 'INSTALL_DEV_STACK=%q\n' "$INSTALL_DEV_STACK"
    printf 'INSTALL_DM=%q\n' "$INSTALL_DM"
    printf 'KEEP_PKGS=%q\n' "$KEEP_PKGS"
    printf 'FULL_UPGRADE=%q\n' "$FULL_UPGRADE"
  } >"$SETTINGS_FILE"
}

# Write a managed file: back up the previous version and record ownership.
# Usage: write_managed_file <path> <content>
write_managed_file() {
  local path=$1 content=$2
  mkdir -p "$(dirname "$path")"
  if [[ -e "$path" || -L "$path" ]]; then
    backup_path "$path"
  fi
  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run] write:${C_RESET} $path"
    printf '%s\n' "$content" | sed 's/^/    /'
  else
    printf '%s\n' "$content" >"$path"
  fi
  state_add_path "$path"
}

# Write a managed root-owned file (udev/modprobe). Backup goes to the user backup tree.
# Usage: write_root_file <path> <content>
write_root_file() {
  local path=$1 content=$2 track=${3:-yes} tmp
  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run][root] write:${C_RESET} $path"
    printf '%s\n' "$content" | sed 's/^/    /'
    return 0
  fi
  if [[ -e "$path" ]]; then
    backup_path "$path"
  fi
  tmp=$(mktemp)
  printf '%s\n' "$content" >"$tmp"
  as_root install -Dm644 "$tmp" "$path"
  rm -f "$tmp"
  [[ $track == yes ]] && state_add_path "$path"
}
