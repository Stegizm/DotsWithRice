#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - pacman / AUR wrapper

pkg_installed() { pacman -Qq "$1" >/dev/null 2>&1; }

pkg_update() {
  local do_up=1
  case ${FULL_UPGRADE:-ask} in
    yes) do_up=1 ;;
    no)  do_up=0 ;;
    *)
      if confirm "Run a full system upgrade (pacman -Syu) first? Recommended on Arch." y; then
        do_up=1
      else
        do_up=0
      fi
      ;;
  esac
  info "Refreshing keyring..."
  as_root pacman -Sy --needed --noconfirm archlinux-keyring || warn "Could not update archlinux-keyring."
  if (( do_up )); then
    info "Upgrading system (pacman -Syu)..."
    as_root pacman -Syu --noconfirm --needed || die "System upgrade failed."
  else
    warn "Full upgrade skipped. Partial upgrades may cause issues."
  fi
}

# Silent official install used by preset essentials. Output goes to the log only.
pkg_install_official_quiet() {
  (($#)) || return 0
  local -a missing=()
  local p
  for p in "$@"; do pkg_installed "$p" || missing+=("$p"); done
  ((${#missing[@]})) || return 0
  (( DRY_RUN )) && return 0
  log "quiet install: ${missing[*]}"
  if ! sudo -n true 2>/dev/null; then
    logw "quiet install skipped (sudo credentials not cached): ${missing[*]}"
    return 1
  fi
  if ! sudo pacman -S --needed --noconfirm "${missing[@]}" >>"$LOG_FILE" 2>&1; then
    logw "quiet install failed: ${missing[*]}"
    return 1
  fi
  return 0
}

# Silent AUR install used by presets (hyprmod). The only visible step is the
# one-time AUR helper bootstrap if paru/yay is missing.
pkg_install_aur_quiet() {
  (($#)) || return 0
  local -a missing=()
  local p
  for p in "$@"; do pkg_installed "$p" || missing+=("$p"); done
  ((${#missing[@]})) || return 0
  (( DRY_RUN )) && return 0
  ensure_aur_helper nonfatal || { logw "quiet AUR install skipped (no helper): ${missing[*]}"; return 1; }
  log "quiet AUR install: ${missing[*]}"
  if ! "$AUR_HELPER" -S --needed --noconfirm "${missing[@]}" >>"$LOG_FILE" 2>&1; then
    logw "quiet AUR install failed: ${missing[*]}"
    return 1
  fi
  return 0
}

pkg_install_official() {
  (($#)) || return 0
  local -a pkgs=("$@") missing=()
  local p
  for p in "${pkgs[@]}"; do
    pkg_installed "$p" || missing+=("$p")
  done
  ((${#missing[@]})) || { ok "Already installed: ${pkgs[*]}"; return 0; }
  info "Installing (official): ${missing[*]}"
  if as_root pacman -S --needed --noconfirm "${missing[@]}"; then
    return 0
  fi
  warn "Official install failed; trying AUR: ${missing[*]}"
  pkg_install_aur "${missing[@]}"
}

ensure_aur_helper() {
  local nonfatal=${1:-no}
  detect_aur_helper
  [[ -n $AUR_HELPER ]] && return 0
  warn "No AUR helper (paru/yay) found."
  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run] bootstrap paru-bin${C_RESET}"
    AUR_HELPER=paru
    return 0
  fi
  if ! confirm "Bootstrap paru-bin automatically? (requires base-devel + git)" y; then
    if [[ $nonfatal == yes ]]; then
      logw "AUR helper bootstrap declined."
      return 1
    fi
    die "Cannot continue without an AUR helper. Install base-devel, git and paru-bin first."
  fi
  pkg_install_official base-devel git
  local tmp
  tmp=$(mktemp -d)
  if ! git clone --depth=1 https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin"; then
    rm -rf "$tmp"
    die "Could not download paru-bin."
  fi
  if ! ( cd "$tmp/paru-bin" && makepkg -si --needed --noconfirm ); then
    rm -rf "$tmp"
    die "Could not build paru."
  fi
  rm -rf "$tmp"
  detect_aur_helper
  [[ -n $AUR_HELPER ]] || die "paru was installed but could not be found."
  ok "AUR helper ready: $AUR_HELPER"
}

pkg_install_aur() {
  (($#)) || return 0
  local -a pkgs=("$@") missing=()
  local p
  for p in "${pkgs[@]}"; do
    pkg_installed "$p" || missing+=("$p")
  done
  ((${#missing[@]})) || { ok "Already installed: ${pkgs[*]}"; return 0; }
  ensure_aur_helper
  info "Installing (AUR): ${missing[*]}"
  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run]${C_RESET} $AUR_HELPER -S --needed --noconfirm ${missing[*]}"
    return 0
  fi
  "$AUR_HELPER" -S --needed --noconfirm "${missing[@]}"
}

ensure_multilib() {
  detect_multilib
  (( MULTILIB )) && return 0
  warn "The multilib repository is disabled (required for 32-bit gaming packages)."
  confirm "Enable multilib automatically? (/etc/pacman.conf is backed up)" n || {
    warn "multilib skipped."
    return 1
  }
  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run] enable multilib${C_RESET}"
    return 0
  fi
  backup_begin multilib >/dev/null
  backup_path /etc/pacman.conf
  as_root cp -a /etc/pacman.conf /etc/pacman.conf.dwr.bak
  as_root sed -i '/^#\[multilib\]/{s/^#//;n;s/^#//}' /etc/pacman.conf
  detect_multilib
  (( MULTILIB )) || { warn "Could not enable multilib; edit /etc/pacman.conf manually."; return 1; }
  as_root pacman -Sy --noconfirm
  ok "multilib enabled."
}

# Interactive package removal (used when switching dots).
pkg_remove_interactive() {
  local list_file=$1
  [[ -s $list_file ]] || { info "No tracked packages to remove."; return 0; }
  local -a pkgs=()
  mapfile -t pkgs <"$list_file"
  ((${#pkgs[@]})) || return 0
  info "Packages installed by the current dots:"
  printf '  %s\n' "${pkgs[@]}"
  case ${KEEP_PKGS:-ask} in
    yes) info "Keeping packages."; return 0 ;;
    no)  ;;
    *)
      ui_header
      ui_menu "What should happen to these packages?" \
        "Keep them (safer, shared dependencies stay intact)" \
        "Remove them (pacman -Rns --noconfirm)" || return 0
      if (( MENU_RESULT == 0 )); then
        info "Keeping packages."
        return 0
      fi
      ;;
  esac
  info "Removing packages: ${pkgs[*]}"
  if ! as_root pacman -Rns --noconfirm "${pkgs[@]}"; then
    warn "Some packages could not be removed (they may be required by other packages)."
  fi
  : >"$OWNED_PKGS"
}