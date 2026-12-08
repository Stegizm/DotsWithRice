#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - backup and restore

# backup_begin <label> -> sets BACKUP_DIR
backup_begin() {
  local label=${1:-manual}
  mkdir -p "$BACKUP_ROOT"
  BACKUP_DIR="$BACKUP_ROOT/$(date +%Y%m%d-%H%M%S)-$label"
  mkdir -p "$BACKUP_DIR"
  log "backup dir: $BACKUP_DIR"
  printf '%s' "$BACKUP_DIR"
}

# Map an absolute path to its location inside the backup tree.
_backup_target() {
  local p=$1
  if [[ $p == "$HOME"/* ]]; then
    printf '%s' "$BACKUP_DIR/home/${p#"$HOME"/}"
  elif [[ $p == /* ]]; then
    printf '%s' "$BACKUP_DIR/root/${p#/}"
  else
    printf '%s' "$BACKUP_DIR/rel/$p"
  fi
}

backup_path() {
  local p=$1 dest
  [[ -e "$p" || -L "$p" ]] || return 0
  [[ -n "$BACKUP_DIR" ]] || backup_begin manual >/dev/null
  dest=$(_backup_target "$p")
  mkdir -p "$(dirname "$dest")"
  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run] backup:${C_RESET} $p -> $dest"
    return 0
  fi
  cp -a "$p" "$dest"
  log "backup: $p -> $dest"
}

# Back up the whole ~/.config tree before running an unknown installer/command.
backup_config_tree() {
  local cfg="$HOME/.config"
  [[ -d $cfg ]] || return 0
  [[ -n "$BACKUP_DIR" ]] || backup_begin manual >/dev/null
  mkdir -p "$BACKUP_DIR/home"
  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run] backup:${C_RESET} $cfg -> $BACKUP_DIR/home/"
    return 0
  fi
  cp -a "$cfg" "$BACKUP_DIR/home/"
  ok "Backed up ~/.config to $BACKUP_DIR/home/.config"
}

# Restore a backup directory (default: the most recent one).
restore_backup() {
  local dir=${1:-}
  if [[ -z $dir ]]; then
    dir=$(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -1)
  fi
  [[ -n $dir && -d $dir ]] || die "No backup found to restore."
  info "Restoring backup: $dir"
  if [[ -d $dir/home ]]; then
    run cp -a "$dir/home/." "$HOME/"
  fi
  if [[ -d $dir/root ]]; then
    if (( DRY_RUN )); then
      printf '%s\n' "${C_DIM}[dry-run][sudo]${C_RESET} cp -a $dir/root/. /"
    else
      as_root cp -a "$dir/root/." /
    fi
  fi
  ok "Restore complete: $dir"
}

backup_list() {
  find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort
}