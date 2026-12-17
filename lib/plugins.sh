#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - Hyprland plugins (hyprpm) and QoL packages

HYPR_PLUGIN_URL="https://github.com/hyprwm/hyprland-plugins"

# --- Hyprland essentials (silent, used by presets) -------------------------
# Installs hyprpm (which pulls Hyprland and build tools) and builds the
# official plugin repository. All output is written to the log only.
install_hypr_essentials() {
  if ! pkg_installed gcc || ! pkg_installed make || ! pkg_installed pkgconf; then
    pkg_install_official_quiet base-devel || { logw "Could not install base-devel."; return 0; }
  fi
  pkg_install_official_quiet git hyprpm || { logw "Could not install git/hyprpm."; return 0; }
  (( DRY_RUN )) && return 0
  have hyprpm || { logw "hyprpm is not available."; return 0; }

  log "hyprpm: initializing system headers"
  hyprpm update --system-headers >>"$LOG_FILE" 2>&1 || logw "hyprpm header update failed."

  if ! hyprpm list 2>/dev/null | grep -q 'hyprland-plugins'; then
    log "hyprpm: adding official plugin repository"
    printf 'y\n' | hyprpm add "$HYPR_PLUGIN_URL" >>"$LOG_FILE" 2>&1 \
      || logw "hyprpm add failed (repository may already be added)."
  fi

  log "hyprpm: building official plugins"
  hyprpm update --system-headers >>"$LOG_FILE" 2>&1 || logw "hyprpm plugin build failed."

  if ! pkg_installed hyprmod; then
    log "installing hyprmod (quiet)"
    pkg_install_aur_quiet hyprmod || logw "hyprmod could not be installed."
  fi
}

# --- Compositor essentials -------------------------------------------------
install_niri_essentials() {
  info "Installing Niri + Dux Shell..."
  pkg_install_official niri dux-shell xdg-desktop-portal-gtk xdg-desktop-portal-gnome \
    || warn "Could not install Niri/Dux packages."
}

install_compositor_essentials() {
  case ${COMPOSITOR:-hyprland} in
    niri)
      pkg_install_official_quiet niri dux-shell xdg-desktop-portal-gtk xdg-desktop-portal-gnome \
        || logw "Could not install Niri/Dux essentials."
      ;;
    *)
      install_hypr_essentials
      ;;
  esac
}

niri_dux_setup() {
  if [[ -z ${NIRI_SOCKET:-} ]]; then
    warn "Run this inside a Niri session."
    return 1
  fi
  have dms || { warn "Dux Shell (dms) is not installed."; return 1; }
  info "Configuring Dux Shell for Niri..."
  dms setup || warn "dms setup reported an error."
  niri validate || warn "niri validate reported an error."
  ok "Dux Shell configuration applied. Restart it with: dms restart"
}

# --- Interactive plugin actions -------------------------------------------
hypr_plugins_build() {
  if ! have hyprpm; then
    info "Installing hyprpm (this also installs Hyprland)..."
    pkg_install_official git hyprpm || { warn "Could not install hyprpm."; return 1; }
  fi
  info "Initializing Hyprland headers..."
  hyprpm update --system-headers || warn "Header initialization failed."

  if ! hyprpm list 2>/dev/null | grep -q 'hyprland-plugins'; then
    info "Adding the official plugin repository..."
    printf 'y\n' | hyprpm add "$HYPR_PLUGIN_URL" || warn "Repository may already be added."
  fi

  info "Building plugins (this can take a while)..."
  if hyprpm update --system-headers; then
    ok "Official Hyprland plugins are built."
  else
    warn "Plugin build failed; check the output above."
  fi
}

install_hyprmod() {
  if pkg_installed hyprmod; then
    ok "Hyprmod is already installed."
    return 0
  fi
  ensure_aur_helper || { warn "An AUR helper is required for hyprmod."; return 1; }
  info "Installing hyprmod (AUR)..."
  if "$AUR_HELPER" -S --needed --noconfirm hyprmod; then
    ok "Hyprmod installed."
  else
    warn "Hyprmod install failed."
    return 1
  fi
}

hypr_plugins_enable() {
  if [[ -z ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    warn "This requires a running Hyprland session. Log in to Hyprland first."
    return 1
  fi
  if ! have hyprpm; then
    warn "hyprpm is not installed. Run 'Build/refresh Hyprland plugins' first."
    return 1
  fi

  local -a names=(borders-plus-plus csgo-vulkan-fix hyprbars hyprfocus)
  local -a labels=(
    "borders-plus-plus - add one or two extra window borders"
    "csgo-vulkan-fix - fix CS:GO custom resolutions with -vulkan"
    "hyprbars - add title bars to windows"
    "hyprfocus - flashfocus for windows"
  )

  ui_header
  ui_title "Enable Hyprland plugins"
  ui_multiselect "Select plugins to enable" "${labels[@]}" || return 0
  ((${#MULTI_RESULT[@]})) || { info "No plugins selected."; return 0; }

  local idx
  for idx in "${MULTI_RESULT[@]}"; do
    info "Enabling ${names[idx]}..."
    hyprpm enable "${names[idx]}" || warn "Could not enable ${names[idx]} (is it built?)."
  done
  info "Reloading plugins..."
  hyprpm reload || warn "hyprpm reload failed."
}

# --- QoL catalog -----------------------------------------------------------
_qol_category_count=7

_qol_category_name() {
  case $1 in
    0) printf 'Portals & clipboard' ;;
    1) printf 'Screenshots & recording' ;;
    2) printf 'Lock, idle & wallpaper' ;;
    3) printf 'Colour & display' ;;
    4) printf 'Audio & media' ;;
    5) printf 'System integration' ;;
    6) printf 'Wayland & utilities' ;;
  esac
}

_qol_category_items() {
  case $1 in
    0) printf '%s\n' \
      'xdg-desktop-portal-hyprland|Hyprland portal for screen sharing' \
      'xdg-desktop-portal-gtk|GTK file pickers' \
      'wl-clipboard|Wayland clipboard CLI' \
      'cliphist|Clipboard history' ;;
    1) printf '%s\n' \
      'grim|Screenshot tool' \
      'slurp|Region selector' \
      'hyprshot|Screenshot helper' \
      'satty|Screenshot annotation' \
      'wf-recorder|Screen recorder' \
      'gpu-screen-recorder|GPU screen recorder' ;;
    2) printf '%s\n' \
      'hyprlock|Lock screen' \
      'hypridle|Idle daemon' \
      'hyprpaper|Wallpaper daemon' ;;
    3) printf '%s\n' \
      'hyprpicker|Colour picker' \
      'hyprsunset|Night light' \
      'brightnessctl|Brightness control' ;;
    4) printf '%s\n' \
      'playerctl|Media control' \
      'pamixer|Volume CLI' \
      'pavucontrol|Audio GUI' ;;
    5) printf '%s\n' \
      'hyprpolkitagent|Polkit agent' \
      'upower|Battery and power info' \
      'network-manager-applet|Network tray' \
      'blueman|Bluetooth manager' \
      'swayosd|Volume and brightness OSD' ;;
    6) printf '%s\n' \
      'qt5-wayland|Qt5 Wayland support' \
      'qt6-wayland|Qt6 Wayland support' \
      'xdg-utils|XDG utilities' \
      'nwg-look|GTK settings editor' ;;
  esac
}

_qol_is_hypr_only() {
  case $1 in
    hyprlock|hypridle|hyprpaper|hyprpicker|hyprsunset|hyprpolkitagent) return 0 ;;
    *) return 1 ;;
  esac
}

_qol_install_category() {
  local c=$1 line pkg desc
  local -a pkgs=() labels=()
  while IFS='|' read -r pkg desc; do
    [[ -n $pkg ]] || continue
    if [[ ${COMPOSITOR:-hyprland} == niri ]] && _qol_is_hypr_only "$pkg"; then
      continue
    fi
    pkgs+=("$pkg")
    if pkg_installed "$pkg"; then
      labels+=("$pkg - $desc [installed]")
    else
      labels+=("$pkg - $desc")
    fi
  done < <(_qol_category_items "$c")

  ui_header
  ui_title "QoL: $(_qol_category_name "$c")"
  ui_multiselect "Select packages to install (Space toggles)" "${labels[@]}" || return 0
  ((${#MULTI_RESULT[@]})) || { info "No packages selected."; ui_pause; return 0; }

  local -a chosen=()
  local idx
  for idx in "${MULTI_RESULT[@]}"; do chosen+=("${pkgs[idx]}"); done
  info "Installing: ${chosen[*]}"
  pkg_install_official "${chosen[@]}" || warn "Some packages could not be installed."
  ok "QoL install finished."
  ui_pause
}

plugins_qol_menu() {
  local c label total inst line pkg
  while true; do
    local -a cat_labels=()
    for ((c=0; c<_qol_category_count; c++)); do
      total=0; inst=0
      while IFS='|' read -r pkg _; do
        [[ -n $pkg ]] || continue
        if [[ ${COMPOSITOR:-hyprland} == niri ]] && _qol_is_hypr_only "$pkg"; then
          continue
        fi
        ((total++))
        pkg_installed "$pkg" && ((inst++))
      done < <(_qol_category_items "$c")
      cat_labels+=("$(_qol_category_name "$c")  ($inst/$total installed)")
    done
    cat_labels+=("Back")
    ui_header
    ui_title "Install QoL packages"
    ui_menu "Choose a QoL category" "${cat_labels[@]}" || return 0
    (( MENU_RESULT == _qol_category_count )) && return 0
    _qol_install_category "$MENU_RESULT"
  done
}

# --- Plugins & QoL menu ----------------------------------------------------
plugins_menu() {
  local hp sess
  if [[ ${COMPOSITOR:-hyprland} == niri ]]; then
    while true; do
      ui_header
      ui_title "Plugins & QoL"
      sess="no"
      [[ -n ${NIRI_SOCKET:-} ]] && sess="yes"
      printf '  Compositor: niri    Niri session: %s\n\n' "$sess"
      ui_menu "Plugins & QoL" \
        "Install Niri/Dux essentials (niri, dux-shell, portals)" \
        "Configure Dux Shell (dms setup, requires a Niri session)" \
        "Install QoL packages" \
        "Back" || return 0
      case $MENU_RESULT in
        0) install_niri_essentials ;;
        1) niri_dux_setup ;;
        2) plugins_qol_menu ;;
        3) return 0 ;;
      esac
      ui_pause
    done
  fi

  while true; do
    ui_header
    ui_title "Plugins & QoL"
    hp="missing"
    have hyprpm && hp="installed"
    sess="no"
    [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && sess="yes"
    printf '  hyprpm: %s    Hyprland session: %s\n\n' "$hp" "$sess"
    ui_menu "Plugins & QoL" \
      "Build/refresh official Hyprland plugins (hyprpm)" \
      "Enable Hyprland plugins (requires a running session)" \
      "Install QoL packages" \
      "Install Hyprmod (Hyprland settings app)" \
      "Back" || return 0
    case $MENU_RESULT in
      0) hypr_plugins_build ;;
      1) hypr_plugins_enable ;;
      2) plugins_qol_menu ;;
      3) install_hyprmod ;;
      4) return 0 ;;
    esac
    ui_pause
  done
}