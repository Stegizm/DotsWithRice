#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - dots registry, manifests, install/switch/uninstall

# --- Registry --------------------------------------------------------------
dots_load_registry() {
  REG_ID=(); REG_NAME=(); REG_MANIFEST=()
  local file line id name man
  file="$ROOT_DIR/dots/index.conf"
  [[ -r "$file" ]] || die "Registry not found: $file"
  while IFS='|' read -r id name man || [[ -n $id ]]; do
    id=${id%$'\r'}
    name=${name%$'\r'}
    man=${man%$'\r'}
    [[ -z $id || $id == \#* ]] && continue
    REG_ID+=("$id")
    REG_NAME+=("$name")
    REG_MANIFEST+=("$man")
  done <"$file"
}

dots_manifest_path() {
  local ref=$1 cache f
  if [[ $ref =~ ^https?:// ]]; then
    cache="$DATA_DIR/manifests"
    mkdir -p "$cache"
    f="$cache/$(basename "${ref%%\?*}")"
    if (( DRY_RUN )); then
      printf '%s' "$ref"
      return 0
    fi
    curl -fsSL "$ref" -o "$f" || return 1
    printf '%s' "$f"
  else
    [[ $ref == /* ]] || ref="$ROOT_DIR/$ref"
    printf '%s' "$ref"
  fi
}

# --- Manifest --------------------------------------------------------------
manifest_parse() {
  local LC_ALL=C
  local file=$1 line k v
  declare -gA M=()
  [[ -r "$file" ]] || die "Could not read manifest: $file"
  while IFS= read -r line || [[ -n $line ]]; do
    line=${line%$'\r'}
    [[ $line =~ ^[[:space:]]*# ]] && continue
    [[ $line =~ ^[[:space:]]*$ ]] && continue
    if [[ $line =~ ^([A-Za-z0-9_]+)=(.*)$ ]]; then
      k=${BASH_REMATCH[1]}
      v=${BASH_REMATCH[2]}
      v=${v%\"}; v=${v#\"}
      M[$k]=$v
    fi
  done <"$file"
}

# --- Evaluation ------------------------------------------------------------
dots_eval_validate() {
  local type=${M[type]:-} diff=${M[difficulty]:-} ready=${M[readiness]:-} purp=${M[purpose]:-}
  local tok
  local -a parts
  [[ $type =~ ^(dots|shell|meta)$ ]] || return 1
  [[ $diff =~ ^(easy|medium|hard)$ ]] || return 1
  [[ $ready =~ ^(ready|partial|manual)$ ]] || return 1
  [[ -n $purp ]] || return 1
  IFS=',' read -ra parts <<< "$purp"
  for tok in "${parts[@]}"; do
    tok=${tok// /}
    [[ $tok =~ ^(daily|gaming|developer|minimal|aesthetic|performance|productivity|media|shell|accessibility|keyboard|laptop|theming|low-resource|quickshell|material-you|beginner|wayland)$ ]] || return 1
  done
  return 0
}

manifest_preview() {
  local id=$1 purp
  ui_header
  ui_title "Installation preview"
  purp=${M[purpose]:-daily}; purp=${purp//,/, }
  printf '  %s%s%s\n' "$C_BOLD" "${M[name]:-$id}" "$C_RESET"
  printf '  %s\n\n' "${M[description]:-No description}"
  if [[ -n ${M[includes]:-} ]]; then
    printf '  %sIncludes:%s\n' "$C_CYAN" "$C_RESET"
    _wrap "${M[includes]}"
    printf '\n'
  fi
  if [[ -n ${M[expect]:-} ]]; then
    printf '  %sAfter install:%s\n' "$C_CYAN" "$C_RESET"
    _wrap "${M[expect]}"
    printf '\n'
  fi
  printf '  ID          : %s\n' "$id"
  printf '  Type        : %s\n' "${M[type]:-dots}"
  printf '  Difficulty  : %s\n' "${M[difficulty]:-medium}"
  printf '  Purpose     : %s\n' "$purp"
  printf '  Readiness   : %s\n' "${M[readiness]:-partial}"
  printf '  Notes       : %s\n' "${M[notes]:-}"
  printf '  Repo        : %s (%s)\n' "${M[repo]:-none}" "${M[branch]:-default}"
  printf '  Mode        : %s\n' "${M[install_mode]:-manifest}"
  printf '  Packages    : %s\n' "${M[packages]:-none}"
  printf '  AUR         : %s\n' "${M[aur]:-none}"
  printf '  Copy        : %s\n' "${M[copy]:-none}"
  printf '  Installer   : %s %s\n' "${M[installer]:-none}" "${M[installer_args]:-}"
  printf '  Command     : %s\n' "${M[command]:-none}"
  printf '  Post-hook   : %s\n' "${M[post]:-none}"
  printf '  Compositor  : %s\n' "${M[compositor]:-${COMPOSITOR:-hyprland}}"
  printf '  Recommended : %s\n' "${M[recommended_preset]:-none}"
  printf '  GPU mode    : %s\n' "${M[gpu_mode]:-${GPU_MODE:-offload}}"
  printf '  Login mgr   : %s\n' "${M[login_manager]:-none}"
  ui_hr
  case ${M[install_mode]:-manifest} in
    installer) warn "This dots repo will run its own installer script (third-party code)." ;;
    command)   warn "This entry will run a custom install command (third-party code)." ;;
  esac
}

# --- Installation presets --------------------------------------------------
choose_preset() {
  if [[ -n ${PRESET_ARG:-} ]]; then
    case $PRESET_ARG in
      minimal|daily|gaming|developer|all-in-one|custom) PRESET=$PRESET_ARG; return 0 ;;
      *) die "Invalid --preset '$PRESET_ARG' (minimal|daily|gaming|developer|all-in-one|custom)." ;;
    esac
  fi
  ui_header
  ui_title "Installation preset"
  printf '  Dots are installed in every preset; the preset adds supporting packages.\n'
  [[ -n ${M[recommended_preset]:-} ]] && printf '  Recommended preset for this dots: %s\n' "${M[recommended_preset]}"
  printf '\n'
  ui_menu "Choose an installation preset" \
    "Minimal - dots only, no extra packages" \
    "Daily driver - audio, network, portals, fonts, terminal, login manager" \
    "Gaming - daily driver + full gaming stack (Steam, Wine, Mangohud, 32-bit)" \
    "Developer - daily driver + base-devel, git, neovim, tmux, CLI tools" \
    "All-in-one - daily driver + full gaming stack + developer tools" \
    "Custom - ask me for each optional component" || return 1
  case $MENU_RESULT in
    0) PRESET=minimal ;;
    1) PRESET=daily ;;
    2) PRESET=gaming ;;
    3) PRESET=developer ;;
    4) PRESET=all-in-one ;;
    5) PRESET=custom ;;
  esac
  return 0
}

preset_summary() {
  local id=$1
  ui_header
  ui_title "Ready to install"
  printf '  Dots       : %s (%s)\n' "${M[name]:-$id}" "$id"
  printf '  Repo       : %s\n' "${M[repo]:-local}"
  printf '  Compositor : %s\n' "${COMPOSITOR:-hyprland}"
  printf '  Preset     : %s\n' "$PRESET"
  printf '  Login      : %s\n' "$(login_manager_summary)"
  case $PRESET in
    minimal)   printf '  Extras     : none\n' ;;
    daily)     printf '  Extras     : desktop stack, chosen login manager\n' ;;
    gaming)    printf '  Extras     : desktop stack, full gaming stack, chosen login manager\n' ;;
    developer) printf '  Extras     : desktop stack, dev tools, chosen login manager\n' ;;
    all-in-one) printf '  Extras     : desktop stack, full gaming stack, dev tools, chosen login manager\n' ;;
    custom)    printf '  Extras     : prompted individually\n' ;;
  esac
  printf '  Upgrade : full system upgrade before install\n'
  ui_hr
}

apply_preset() {
  case $PRESET in
    minimal)
      info "Preset: minimal (dots only)"
      install_login_manager_if_missing
      ;;
    daily)
      info "Preset: daily driver"
      install_base_stack
      install_login_manager_if_missing
      ;;
    gaming)
      info "Preset: gaming"
      install_base_stack
      install_game_pkgs
      install_login_manager_if_missing
      ;;
    developer)
      info "Preset: developer"
      install_base_stack
      install_dev_stack
      install_login_manager_if_missing
      ;;
    all-in-one)
      info "Preset: all-in-one"
      install_base_stack
      install_game_pkgs
      install_dev_stack
      install_login_manager_if_missing
      ;;
    custom)
      info "Preset: custom"
      maybe_install_base_stack
      maybe_install_game_pkgs
      maybe_install_dev_stack
      maybe_install_dm
      ;;
    *)
      die "Unknown preset: $PRESET"
      ;;
  esac

  # Compositor essentials: silent, and not in the minimal preset.
  if [[ $PRESET != minimal ]]; then
    install_compositor_essentials
  fi
}

# --- Cloning ---------------------------------------------------------------
dots_clone_repo() {
  local id=$1 repo=$2 branch=$3
  REPO_DIR="$DATA_DIR/repos/$id"
  [[ -n $repo ]] || return 1

  # Local repo path support (used by example manifests).
  if [[ -d $repo ]]; then REPO_DIR=$repo; return 0; fi
  if [[ $repo != http* && -d "$ROOT_DIR/$repo" ]]; then REPO_DIR="$ROOT_DIR/$repo"; return 0; fi

  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run]${C_RESET} git clone $repo -> $REPO_DIR"
    return 0
  fi
  mkdir -p "$(dirname "$REPO_DIR")"
  if [[ -d $REPO_DIR/.git ]]; then
    info "Updating repo: $id"
    git -C "$REPO_DIR" fetch --depth=1 origin || warn "fetch failed."
    if [[ -n $branch ]]; then
      git -C "$REPO_DIR" checkout "$branch" 2>/dev/null || true
    fi
    git -C "$REPO_DIR" pull --ff-only || warn "pull failed (local changes may exist)."
    if [[ ${M[submodules]:-no} == yes ]]; then
      git -C "$REPO_DIR" submodule update --init --recursive --depth=1 \
        || warn "submodule update failed."
    fi
  else
    info "Cloning repo: $repo"
    local -a args=(clone --depth=1)
    [[ ${M[submodules]:-no} == yes ]] && args+=(--recurse-submodules --shallow-submodules)
    [[ -n $branch ]] && args+=(--branch "$branch")
    args+=("$repo" "$REPO_DIR")
    git "${args[@]}" || die "Could not clone repo: $repo"
  fi
}

# --- Ownership-tracked copy ------------------------------------------------
_track_created_dirs() {
  local d=$1 cur
  local -a missing=()
  cur=$d
  while [[ -n $cur && $cur != "/" && ! -e $cur ]]; do
    missing=("$cur" "${missing[@]}")
    cur=$(dirname "$cur")
  done
  (( DRY_RUN )) || mkdir -p "$d"
  local m
  for m in "${missing[@]}"; do state_add_dir "$m"; done
}

copy_tree_tracked() {
  local src=$1 dst=$2 f rel target
  if [[ ! -e $src && ! -L $src ]]; then
    warn "Source missing, skipped: $src"
    return 1
  fi
  if [[ -d $src ]]; then
    _track_created_dirs "$dst"
    while IFS= read -r -d '' f; do
      rel=${f#"$src"/}
      target="$dst/$rel"
      _track_created_dirs "$(dirname "$target")"
      if [[ -e $target || -L $target ]]; then backup_path "$target"; fi
      if (( DRY_RUN )); then
        printf '%s\n' "${C_DIM}[dry-run] copy:${C_RESET} $f -> $target"
      else
        cp -a "$f" "$target"
      fi
      state_add_path "$target"
    done < <(find "$src" -mindepth 1 \( -type f -o -type l \) -print0)
  else
    if [[ -d $dst || $dst == */ ]]; then
      target="$dst/$(basename "$src")"
    else
      target="$dst"
    fi
    _track_created_dirs "$(dirname "$target")"
    if [[ -e $target || -L $target ]]; then backup_path "$target"; fi
    if (( DRY_RUN )); then
      printf '%s\n' "${C_DIM}[dry-run] copy:${C_RESET} $src -> $target"
    else
      cp -a "$src" "$target"
    fi
    state_add_path "$target"
  fi
}

# --- Package helpers -------------------------------------------------------
_install_list_official() {
  local -a newp=()
  local p
  for p in "$@"; do pkg_installed "$p" || newp+=("$p"); done
  ((${#newp[@]})) || return 0
  pkg_install_official "${newp[@]}" || return 1
  for p in "${newp[@]}"; do state_add_pkg "$p"; done
}

_install_list_aur() {
  local -a newp=()
  local p
  for p in "$@"; do pkg_installed "$p" || newp+=("$p"); done
  ((${#newp[@]})) || return 0
  pkg_install_aur "${newp[@]}" || return 1
  for p in "${newp[@]}"; do state_add_pkg "$p"; done
}

# --- Optional components ---------------------------------------------------
install_base_stack() {
  local -a pkgs=(
    pipewire pipewire-pulse pipewire-audio wireplumber
    networkmanager bluez bluez-utils
    xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    polkit polkit-gnome
    noto-fonts noto-fonts-emoji ttf-dejavu ttf-liberation
    kitty
  )
  info "Installing base desktop stack..."
  _install_list_official "${pkgs[@]}" || warn "Some base packages could not be installed."
  as_root systemctl enable --now NetworkManager.service 2>/dev/null || true
  as_root systemctl enable --now bluetooth.service 2>/dev/null || true
}

install_game_pkgs() {
  info "Installing the full gaming stack (this can take a while)..."
  ensure_multilib || warn "multilib is unavailable; 32-bit and Steam packages may be skipped."

  local -a gaming64=(
    lutris mangohud goverlay gamescope winetricks protontricks
    vulkan-icd-loader vulkan-tools giflib openal
    gst-plugins-base-libs mpg123 alsa-plugins gnutls v4l-utils
    libgpg-error sqlite ocl-icd libva gtk3 ttf-liberation
  )
  local -a gaming32=(
    steam umu-launcher lib32-mesa lib32-mangohud lib32-vulkan-icd-loader
    lib32-pipewire lib32-libpulse lib32-alsa-plugins lib32-gnutls
    lib32-libgpg-error lib32-sqlite lib32-ocl-icd lib32-libva lib32-gtk3
  )
  local -a gaming_aur=(lib32-giflib lib32-openal lib32-gst-plugins-base-libs lib32-mpg123 lib32-v4l-utils)

  pkg_install_official "${gaming64[@]}" || warn "Some gaming packages could not be installed."
  if (( MULTILIB )); then
    pkg_install_official "${gaming32[@]}" || warn "Some 32-bit gaming packages could not be installed."
  else
    warn "multilib disabled: skipping Steam/32-bit gaming packages."
  fi

  local have_aur=0
  if (( MULTILIB )); then
    ensure_aur_helper nonfatal && have_aur=1 || warn "AUR helper missing; skipping AUR gaming packages."
  fi

  if (( have_aur )); then
    pkg_install_aur "${gaming_aur[@]}" || warn "Some AUR gaming packages could not be installed."
  fi

  # CachyOS-native packages when available, Arch/AUR fallbacks otherwise.
  if pacman -Si heroic-games-launcher-bin >/dev/null 2>&1; then
    pkg_install_official heroic-games-launcher-bin || warn "heroic-games-launcher-bin could not be installed."
  elif (( have_aur )); then
    pkg_install_aur heroic-games-launcher-bin || warn "heroic-games-launcher-bin (AUR) could not be installed."
  fi

  if pacman -Si faugus-launcher >/dev/null 2>&1; then
    pkg_install_official faugus-launcher || warn "faugus-launcher could not be installed."
  elif (( have_aur )); then
    pkg_install_aur faugus-launcher-bin || warn "faugus-launcher-bin (AUR) could not be installed."
  fi

  if (( MULTILIB )); then
    if pacman -Si wine-cachyos >/dev/null 2>&1; then
      pkg_install_official wine-cachyos || warn "wine-cachyos could not be installed."
    else
      pkg_install_official wine-staging || warn "wine-staging could not be installed."
    fi

    if pacman -Si proton-cachyos-slr >/dev/null 2>&1; then
      pkg_install_official proton-cachyos-slr || warn "proton-cachyos-slr could not be installed."
    elif (( have_aur )); then
      pkg_install_aur proton-ge-custom-bin || warn "proton-ge-custom-bin (AUR) could not be installed."
    fi
  else
    warn "Skipping Wine/Proton packages: multilib is required."
  fi

  ok "Gaming stack installed."
}

install_dev_stack() {
  info "Installing developer tools..."
  _install_list_official base-devel git neovim tmux ripgrep fd fzf jq \
    || warn "Some developer packages could not be installed."
}

install_display_manager() {
  info "Installing SDDM..."
  pkg_install_official sddm || { warn "SDDM could not be installed."; return 1; }
  as_root systemctl enable sddm.service 2>/dev/null || true
  warn "If the desktop session is missing, check /usr/share/wayland-sessions/."
}

login_manager_summary() {
  if [[ -n ${M[login_manager]:-} ]]; then
    printf '%s (from dots)' "${M[login_manager]}"
    return 0
  fi
  if [[ -n ${DM:-} ]]; then
    printf '%s (existing)' "$DM"
    return 0
  fi
  case ${LOGIN_MANAGER_CHOICE:-none} in
    sddm)    printf 'SDDM' ;;
    greetd)  printf 'greetd + tuigreet' ;;
    ly)      printf 'Ly' ;;
    lightdm) printf 'LightDM + GTK greeter' ;;
    gdm)     printf 'GDM' ;;
    *)       printf 'none (TTY)' ;;
  esac
}

choose_login_manager_if_needed() {
  [[ -n ${LOGIN_MANAGER_CHOICE:-} ]] && return 0
  [[ -n ${M[login_manager]:-} ]] && return 0
  [[ -n ${DM:-} ]] && return 0

  if [[ ! -t 0 ]] || (( ASSUME_YES )); then
    LOGIN_MANAGER_CHOICE=sddm
    log "no login manager found; defaulting to sddm"
    return 0
  fi

  ui_header
  ui_title "Login manager"
  printf '  No login manager was detected. Choose one (or keep logging in from a TTY):\n\n'
  ui_menu "Login manager" \
    "SDDM - Qt-based graphical login" \
    "greetd + tuigreet - lightweight TUI login" \
    "Ly - TUI login on tty2" \
    "LightDM + GTK greeter - lightweight graphical login" \
    "GDM - GNOME display manager" \
    "None - log in from a TTY" || return 1
  case $MENU_RESULT in
    0) LOGIN_MANAGER_CHOICE=sddm ;;
    1) LOGIN_MANAGER_CHOICE=greetd ;;
    2) LOGIN_MANAGER_CHOICE=ly ;;
    3) LOGIN_MANAGER_CHOICE=lightdm ;;
    4) LOGIN_MANAGER_CHOICE=gdm ;;
    5) LOGIN_MANAGER_CHOICE=none ;;
  esac
  return 0
}

disable_other_dms() {
  local keep=$1 svc
  for svc in sddm.service gdm.service lightdm.service ly@tty2.service greetd.service; do
    [[ $svc == "$keep" ]] && continue
    if systemctl is-enabled --quiet "$svc" 2>/dev/null; then
      as_root systemctl disable "$svc" 2>/dev/null || true
    fi
  done
}

default_session_cmd() {
  if [[ ${COMPOSITOR:-hyprland} == niri ]]; then
    printf 'niri-session'
  else
    printf 'Hyprland'
  fi
}

install_greetd_tuigreet() {
  local cmd=${1:-} content
  [[ -n $cmd ]] || cmd=$(default_session_cmd)
  local -a pkgs=(greetd greetd-tuigreet)
  [[ -n ${M[login_manager_pkgs]:-} ]] && read -r -a pkgs <<< "${M[login_manager_pkgs]}"
  pkg_install_official "${pkgs[@]}" || { warn "Could not install greetd/tuigreet."; return 1; }
  content="[terminal]
vt = 1

[default_session]
command = \"tuigreet --time --remember --cmd $cmd\"
user = \"greeter\""
  write_root_file /etc/greetd/config.toml "$content" no
  disable_other_dms greetd.service
  as_root systemctl enable greetd.service 2>/dev/null || true
  ok "Login manager ready: greetd + tuigreet."
}

install_selected_login_manager() {
  local lm=${LOGIN_MANAGER_CHOICE:-none}
  case $lm in
    sddm)
      pkg_install_official sddm || { warn "Could not install SDDM."; return 1; }
      disable_other_dms sddm.service
      as_root systemctl enable sddm.service 2>/dev/null || true
      ok "Login manager ready: SDDM."
      ;;
    greetd)
      install_greetd_tuigreet
      ;;
    ly)
      pkg_install_official ly || { warn "Could not install Ly."; return 1; }
      as_root systemctl disable getty@tty2.service 2>/dev/null || true
      disable_other_dms ly@tty2.service
      as_root systemctl enable ly@tty2.service 2>/dev/null || true
      ok "Login manager ready: Ly (tty2)."
      ;;
    lightdm)
      pkg_install_official lightdm lightdm-gtk-greeter || { warn "Could not install LightDM."; return 1; }
      disable_other_dms lightdm.service
      as_root systemctl enable lightdm.service 2>/dev/null || true
      ok "Login manager ready: LightDM."
      ;;
    gdm)
      pkg_install_official gdm || { warn "Could not install GDM."; return 1; }
      disable_other_dms gdm.service
      as_root systemctl enable gdm.service 2>/dev/null || true
      ok "Login manager ready: GDM."
      ;;
    none|"")
      info "No login manager will be installed."
      ;;
    *)
      warn "Unknown login manager '$lm'; skipping."
      ;;
  esac
}

install_login_manager_if_missing() {
  if [[ -n ${M[login_manager]:-} ]]; then
    info "Skipping the default login manager; this dots uses: ${M[login_manager]}"
    return 0
  fi
  if [[ -n ${LOGIN_MANAGER_CHOICE:-} ]]; then
    install_selected_login_manager
    return 0
  fi
  if [[ -n ${DM:-} ]]; then
    info "Display manager already present: $DM"
  else
    install_selected_login_manager
  fi
}

# Install the login manager a dots declares in its manifest.
install_manifest_login_manager() {
  local lm=${M[login_manager]:-} cmd
  [[ -n $lm ]] || return 0
  case $lm in
    greetd)
      cmd=${M[login_manager_cmd]:-$(default_session_cmd)}
      info "Installing the recommended login manager: greetd + tuigreet"
      install_greetd_tuigreet "$cmd"
      ;;
    none|"")
      return 0
      ;;
    *)
      warn "Unknown login_manager '$lm'; install it manually."
      ;;
  esac
}

maybe_install_base_stack() {
  local ans=0
  case ${INSTALL_BASE_STACK:-ask} in
    yes) ans=1 ;;
    no) ans=0 ;;
    *) confirm "Install the base desktop stack? (pipewire, NetworkManager, portals, fonts, kitty)" y && ans=1 ;;
  esac
  (( ans )) && install_base_stack
  return 0
}

maybe_install_game_pkgs() {
  local ans=0
  case ${INSTALL_GAME_PKGS:-ask} in
    yes) ans=1 ;;
    no) ans=0 ;;
    *) confirm "Install the full gaming stack? (Steam, Wine, Mangohud, 32-bit, launchers)" y && ans=1 ;;
  esac
  (( ans )) && install_game_pkgs
  return 0
}

maybe_install_dev_stack() {
  local ans=0
  case ${INSTALL_DEV_STACK:-ask} in
    yes) ans=1 ;;
    no) ans=0 ;;
    *) confirm "Install developer tools? (base-devel, git, neovim, tmux, CLI tools)" y && ans=1 ;;
  esac
  (( ans )) && install_dev_stack
  return 0
}

maybe_install_dm() {
  if [[ -n ${M[login_manager]:-} ]]; then
    info "Skipping the default login manager; this dots uses: ${M[login_manager]}"
    return 0
  fi
  if [[ -n ${LOGIN_MANAGER_CHOICE:-} ]]; then
    install_selected_login_manager
    return 0
  fi
  [[ -n ${DM:-} ]] && return 0
  if [[ ${INSTALL_DM:-ask} == no ]]; then
    info "Login manager skipped."
    return 0
  fi
  choose_login_manager_if_needed || return 0
  install_selected_login_manager
  return 0
}

# --- Installer snapshot (best-effort ownership) ---------------------------
_snapshot_user_state() {
  local out=$1
  {
    find "$HOME/.config" "$HOME/.local/share" "$HOME/.local/bin" -xdev \( -type f -o -type l \) -print 2>/dev/null
    find "$HOME" -maxdepth 1 -type f -name '.*' -print 2>/dev/null
  } | LC_ALL=C sort -u >"$out"
}

_snapshot_new_tracked() {
  local before=$1 after=$2 p
  while IFS= read -r p; do
    [[ -n $p ]] || continue
    [[ -e $p || -L $p ]] || continue
    state_add_path "$p"
  done < <(LC_ALL=C comm -13 "$before" "$after")
}

# --- Installation ----------------------------------------------------------
dots_install_manifest() {
  local id=$1 pair src dst
  if (( DRY_RUN )); then
    info "[dry-run] manifest mode: $id"
    [[ -n ${M[packages]:-} ]] && printf '[dry-run] pacman -S %s\n' "${M[packages]}"
    [[ -n ${M[aur]:-} ]] && printf '[dry-run] AUR -S %s\n' "${M[aur]}"
    for pair in ${M[copy]:-}; do printf '[dry-run] copy %s\n' "$pair"; done
    return 0
  fi
  if [[ -n ${M[packages]:-} ]]; then
    # shellcheck disable=SC2086
    _install_list_official ${M[packages]} || warn "Some official packages could not be installed."
  fi
  if [[ -n ${M[aur]:-} ]]; then
    # shellcheck disable=SC2086
    _install_list_aur ${M[aur]} || warn "Some AUR packages could not be installed."
  fi
  for pair in ${M[copy]:-}; do
    if [[ $pair != *:* ]]; then
      warn "Ignoring invalid copy entry (expected src:dst): $pair"
      continue
    fi
    src=${pair%%:*}
    dst=${pair#*:}
    [[ $dst == /* ]] || dst="$HOME/$dst"
    copy_tree_tracked "$REPO_DIR/$src" "$dst"
  done
  if [[ -n ${M[post]:-} ]]; then
    local hook="$REPO_DIR/${M[post]}"
    if [[ -f $hook ]]; then
      warn "A third-party post-install hook will run: ${M[post]}"
      confirm "Run it?" n || { warn "Post-hook skipped."; return 0; }
      info "Running post-hook: ${M[post]}"
      ( cd "$REPO_DIR" && bash "$hook" ) || die "Post-hook failed: ${M[post]}"
    else
      warn "Post-hook not found: ${M[post]}"
    fi
  fi
}

dots_install_installer() {
  local id=$1 cand script="" before after interp
  local -a iargs=()
  if (( DRY_RUN )); then
    info "[dry-run] installer mode: $id (${M[installer]:-install.sh})"
    return 0
  fi
  for cand in "${M[installer]:-}" install.sh install setup.sh setup; do
    [[ -n $cand ]] || continue
    if [[ -f "$REPO_DIR/$cand" ]]; then script="$REPO_DIR/$cand"; break; fi
  done
  [[ -n $script ]] || die "Installer not found (id=$id)."

  if [[ -n ${M[installer_sha256]:-} ]]; then
    local actual
    actual=$(sha256sum "$script" | awk '{print $1}')
    if [[ $actual != "${M[installer_sha256]}" ]]; then
      die "Installer checksum mismatch for ${M[installer]:-install.sh}."
    fi
    ok "Installer checksum verified."
  fi

  interp=${M[interpreter]:-}
  if [[ -z $interp ]]; then
    case $script in
      *.py) interp=python3 ;;
      *)    interp=bash ;;
    esac
  fi
  if [[ -n ${M[installer_args]:-} ]]; then
    read -r -a iargs <<< "${M[installer_args]}"
  fi

  if [[ ${M[backup_config]:-no} == yes ]]; then
    backup_begin "installer-$id" >/dev/null
    backup_config_tree
  fi

  warn "A third-party installer will run: $interp ${script#"$REPO_DIR"/} ${iargs[*]}"
  confirm "Run it?" n || die "Cancelled by user."
  before=$(mktemp); after=$(mktemp)
  _snapshot_user_state "$before"
  if ! ( cd "$REPO_DIR" && "$interp" "$script" "${iargs[@]}" ); then
    rm -f "$before" "$after"
    die "Installer failed: $script"
  fi
  _snapshot_user_state "$after"
  _snapshot_new_tracked "$before" "$after"
  rm -f "$before" "$after"
  ok "Installer finished; new user files were added to ownership (best-effort)."
}

dots_run_command() {
  local id=$1 cmd=${2:-} before after
  [[ -n $cmd ]] || die "install_mode=command requires command=."
  warn "A custom install command will run: $cmd"
  confirm "Run it?" n || die "Cancelled by user."

  if (( ! DRY_RUN )) && [[ ${M[backup_config]:-yes} == yes ]]; then
    backup_begin "command-$id" >/dev/null
    backup_config_tree
  fi

  before=$(mktemp); after=$(mktemp)
  _snapshot_user_state "$before"
  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run] command:${C_RESET} $cmd"
  else
    if ! ( cd "${REPO_DIR:-$HOME}" && bash -c "$cmd" ); then
      rm -f "$before" "$after"
      die "Command failed: $cmd"
    fi
    _snapshot_user_state "$after"
    _snapshot_new_tracked "$before" "$after"
  fi
  rm -f "$before" "$after"
  ok "Command finished; new user files were added to ownership (best-effort)."
}

dots_install_selected() {
  local id=$1 ref=$2 mf mode
  mf=$(dots_manifest_path "$ref") || die "Could not fetch manifest: $ref"
  if [[ $mf =~ ^https?:// ]]; then
    M=([id]="$id" [name]="$id" [repo]="" [install_mode]="installer" [installer]="install.sh")
    warn "Dry-run: remote manifest not downloaded; assuming installer mode."
  else
    manifest_parse "$mf"
  fi
  if ! dots_eval_validate; then
    warn "Manifest evaluation fields are invalid; continuing with defaults."
  fi
  COMPOSITOR=${M[compositor]:-${COMPOSITOR:-hyprland}}
  manifest_preview "$id"
  choose_preset || return 1
  choose_login_manager_if_needed || return 1
  preset_summary "$id"
  confirm "Start installation?" y || return 1

  sudo_keepalive
  state_init
  pkg_update
  apply_preset

  mode=${M[install_mode]:-manifest}
  if [[ ${M[multilib]:-no} == yes ]]; then
    ensure_multilib || warn "multilib is not enabled; 32-bit packages may fail."
  fi

  if [[ $mode == command ]]; then
    # Command-mode entries provide their own packages/aur/deps.
    if [[ -n ${M[packages]:-} ]]; then
      # shellcheck disable=SC2086
      _install_list_official ${M[packages]} || warn "Some official packages could not be installed."
    fi
    if [[ -n ${M[aur]:-} ]]; then
      # shellcheck disable=SC2086
      _install_list_aur ${M[aur]} || warn "Some AUR packages could not be installed."
    fi
  elif [[ -n ${M[repo]:-} ]]; then
    dots_clone_repo "$id" "${M[repo]}" "${M[branch]:-}"
  fi

  if [[ $mode == installer && ${M[needs_aur]:-no} == yes ]]; then
    ensure_aur_helper || warn "This installer requires an AUR helper."
  fi

  case $mode in
    command)   dots_run_command "$id" "${M[command]:-}" ;;
    installer) dots_install_installer "$id" ;;
    manifest|*) dots_install_manifest "$id" ;;
  esac

  install_manifest_login_manager

  state_set active_dots "$id"
  state_set active_name "${M[name]:-$id}"
  state_set compositor "$COMPOSITOR"
  state_set gpu_mode "${M[gpu_mode]:-${GPU_MODE:-offload}}"
  state_set installed_at "$(date -Is)"
  log "install complete id=$id mode=$mode preset=$PRESET"

  gpu_apply_managed

  ok "Dots installed: ${M[name]:-$id} (preset: $PRESET)"
  ui_hr
  printf '%s\n' "Next step: log out and start your Hyprland session (or run 'gpu-doctor')."
}

# --- Selection -------------------------------------------------------------
dots_prompt_custom() {
  local url f
  url=$(ui_input "Manifest (raw) or dots repo URL")
  [[ -n $url ]] || return 1
  warn "Custom repositories and manifests run third-party code; review them before installing."
  confirm "Continue with this custom URL?" n || return 1
  if [[ $url == manifest:* ]]; then
    printf '%s' "${url#manifest:}"
    return 0
  fi
  if [[ $url == *.manifest ]]; then
    printf '%s' "$url"
    return 0
  fi
  if [[ -f $url && $url == *.manifest ]]; then
    printf '%s' "$url"
    return 0
  fi
  mkdir -p "$DATA_DIR/tmp"
  f="$DATA_DIR/tmp/custom-$(date +%s).manifest"
  {
    printf 'id=custom\n'
    printf 'name=Custom dots (%s)\n' "$(basename "$url" .git)"
    printf 'description=User-provided repository\n'
    printf 'repo=%s\n' "$url"
    printf 'install_mode=installer\n'
    printf 'installer=install.sh\n'
  } >"$f"
  printf '%s' "$f"
}

_dots_purpose_short() {
  local raw=$1 out="" tok i
  local -a parts
  IFS=',' read -ra parts <<< "$raw"
  for ((i=0; i<${#parts[@]} && i<2; i++)); do
    tok=${parts[i]// /}
    [[ -n $tok ]] || continue
    [[ -n $out ]] && out+=" · "
    out+=$tok
  done
  printf '%s' "$out"
}

_dots_fit() {
  local s=$1 max=$2
  if (( ${#s} > max )); then
    printf '%s' "${s:0:max-3}..."
  else
    printf '%s' "$s"
  fi
}

# --- Aligned tables --------------------------------------------------------
# Shared by dots_choose and the search results so both look the same.
# dots_table_header [yes|no] - yes adds a SOURCE column.
dots_table_header() {
  if [[ ${1:-no} == yes ]]; then
    printf '  %-4s  %-28s  %-5s  %-7s  %-7s  %-9s  %s\n' \
      "#" "NAME" "TYPE" "DIFF" "READY" "PURPOSE" "SOURCE"
  else
    printf '  %-4s  %-28s  %-5s  %-7s  %-7s  %s\n' \
      "#" "NAME" "TYPE" "DIFF" "READY" "PURPOSE"
  fi
}

# dots_table_row <selected> <number> <name> <type> <diff> <ready> <purpose> [source]
dots_table_row() {
  local selected=$1 num=$2 name=$3 type=$4 diff=$5 ready=$6 purpose=$7 source=${8:-}
  local name_str purpose_str
  name_str=$(_dots_fit "$name" 28)
  purpose_str=$(_dots_fit "$purpose" 24)
  if [[ -n $source ]]; then
    if (( selected )); then
      printf '  %s▶ %s%2d%s  %s%-28s%s  %-5s  %-7s  %-7s  %-9s  %s\n' \
        "$C_CYAN" "$C_CYAN" "$num" "$C_RESET" "$C_BOLD" "$name_str" "$C_RESET" \
        "$type" "$diff" "$ready" "$purpose_str" "$source"
    else
      printf '    %s%2d%s  %-28s  %-5s  %-7s  %-7s  %-9s  %s\n' \
        "$C_DIM" "$num" "$C_RESET" "$name_str" "$type" "$diff" "$ready" "$purpose_str" "$source"
    fi
    return 0
  fi
  if (( selected )); then
    printf '  %s▶ %s%2d%s  %s%-28s%s  %-5s  %-7s  %-7s  %s\n' \
      "$C_CYAN" "$C_CYAN" "$num" "$C_RESET" "$C_BOLD" "$name_str" "$C_RESET" \
      "$type" "$diff" "$ready" "$purpose_str"
  else
    printf '    %s%2d%s  %-28s  %-5s  %-7s  %-7s  %s\n' \
      "$C_DIM" "$num" "$C_RESET" "$name_str" "$type" "$diff" "$ready" "$purpose_str"
  fi
}

# dots_table_plain_row <selected> <number> <text>
dots_table_plain_row() {
  if (( $1 )); then
    printf '  %s▶ %s%2d%s  %s%s%s\n' \
      "$C_CYAN" "$C_CYAN" "$2" "$C_RESET" "$C_BOLD" "$3" "$C_RESET"
  else
    printf '    %s%2d%s  %s\n' "$C_DIM" "$2" "$C_RESET" "$3"
  fi
}

# Fill DOTSC_VIS with the row indexes that match a filter string.
# Uses search_filter (lib/search.sh) so the local filter matches the search.
_dots_choose_visible() {
  local filter=$1 i id
  local -A match=()
  DOTSC_VIS=()
  if [[ -z $filter ]]; then
    for ((i=0; i<${#DOTSC_NAME[@]}; i++)); do DOTSC_VIS+=("$i"); done
    return 0
  fi
  while IFS= read -r id; do
    [[ -n $id ]] && match[$id]=1
  done < <(search_filter "$filter")
  for ((i=0; i<${#DOTSC_NAME[@]}; i++)); do
    [[ ${DOTSC_KIND[i]} == dots ]] || continue
    id=${REG_ID[${DOTSC_REG[i]}]}
    [[ -n ${match[$id]:-} ]] && DOTSC_VIS+=("$i")
  done
}

dots_choose() {
  dots_load_registry
  local i mf name type diff ready purpose purp
  local sel key rest choice idx second num vi filter="" filter_mode=0
  DOTSC_NAME=(); DOTSC_TYPE=(); DOTSC_DIFF=(); DOTSC_READY=()
  DOTSC_PURPOSE=(); DOTSC_REG=(); DOTSC_KIND=(); DOTSC_VIS=()

  for ((i=0; i<${#REG_ID[@]}; i++)); do
    mf=${REG_MANIFEST[i]}
    name=${REG_NAME[i]}
    type="remote"; diff="-"; ready="-"; purpose="-"
    if [[ ! $mf =~ ^https?:// ]]; then
      local tmpmf=$mf
      [[ $tmpmf == /* ]] || tmpmf="$ROOT_DIR/$tmpmf"
      if [[ -r $tmpmf ]] && manifest_parse "$tmpmf" 2>/dev/null; then
        type=${M[type]:-dots}
        diff=${M[difficulty]:-?}
        ready=${M[readiness]:-?}
        purpose=${M[purpose]:-?}
      fi
    fi
    DOTSC_NAME+=("$name"); DOTSC_TYPE+=("$type"); DOTSC_DIFF+=("$diff")
    DOTSC_READY+=("$ready"); DOTSC_PURPOSE+=("$purpose")
    DOTSC_REG+=("$i"); DOTSC_KIND+=("dots")
  done

  DOTSC_NAME+=("Custom manifest / repo URL")
  DOTSC_TYPE+=(""); DOTSC_DIFF+=(""); DOTSC_READY+=(""); DOTSC_PURPOSE+=("")
  DOTSC_REG+=("-1"); DOTSC_KIND+=("custom")

  DOTSC_NAME+=("Back")
  DOTSC_TYPE+=(""); DOTSC_DIFF+=(""); DOTSC_READY+=(""); DOTSC_PURPOSE+=("")
  DOTSC_REG+=("-1"); DOTSC_KIND+=("back")

  sel=0

  if [[ ! -t 0 || ! -t 1 ]]; then
    ui_title "Select a dots collection"
    dots_table_header
    for ((i=0; i<${#DOTSC_NAME[@]}; i++)); do
      if [[ ${DOTSC_KIND[i]} == dots ]]; then
        purp=$(_dots_purpose_short "${DOTSC_PURPOSE[i]}")
        printf '  %2d)   %-28s  %-5s  %-7s  %-7s  %s\n' \
          "$((i+1))" "${DOTSC_NAME[i]}" "${DOTSC_TYPE[i]}" "${DOTSC_DIFF[i]}" "${DOTSC_READY[i]}" "$purp"
      else
        printf '  %2d)   %s\n' "$((i+1))" "${DOTSC_NAME[i]}"
      fi
    done
    while true; do
      printf 'Select [1-%d]: ' "${#DOTSC_NAME[@]}" >&2
      read -r choice || return 1
      if [[ $choice =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#DOTSC_NAME[@]} )); then
        sel=$((choice-1)); break
      fi
      warn "Invalid selection."
    done
  else
    _dots_choose_visible "$filter"
    printf '\033[?25l'
    while true; do
      ui_clear
      ui_title "Select a dots collection"
      ui_hr
      printf '\n'
      if ((${#DOTSC_VIS[@]})); then
        dots_table_header
      fi
      for vi in "${!DOTSC_VIS[@]}"; do
        i=${DOTSC_VIS[vi]}
        if [[ ${DOTSC_KIND[i]} == dots ]]; then
          purp=$(_dots_purpose_short "${DOTSC_PURPOSE[i]}")
          if (( vi == sel )); then
            dots_table_row 1 "$((vi+1))" "${DOTSC_NAME[i]}" "${DOTSC_TYPE[i]}" \
              "${DOTSC_DIFF[i]}" "${DOTSC_READY[i]}" "$purp"
          else
            dots_table_row 0 "$((vi+1))" "${DOTSC_NAME[i]}" "${DOTSC_TYPE[i]}" \
              "${DOTSC_DIFF[i]}" "${DOTSC_READY[i]}" "$purp"
          fi
        elif (( vi == sel )); then
          dots_table_plain_row 1 "$((vi+1))" "${DOTSC_NAME[i]}"
        else
          dots_table_plain_row 0 "$((vi+1))" "${DOTSC_NAME[i]}"
        fi
      done
      if ((${#DOTSC_VIS[@]} == 0)); then
        printf '  %sNo local dots match "%s".%s\n' "$C_DIM" "$filter" "$C_RESET"
      fi
      if (( filter_mode )); then
        printf '\n%s  Filter: %s%s  (Enter: apply • Esc: clear • type to filter)%s\n' \
          "$C_DIM" "$C_BOLD" "$filter" "$C_RESET"
      elif [[ -n $filter ]]; then
        printf '\n%s  Filter: "%s" • /: edit • Esc: clear • ↑/↓ or j/k • Enter: select • i: info • q: cancel%s\n' \
          "$C_DIM" "$filter" "$C_RESET"
      else
        printf '\n%s  ↑/↓ or j/k • Enter: select • i: info • /: filter • 1-99: quick select • q: cancel%s\n' \
          "$C_DIM" "$C_RESET"
      fi
      IFS= read -rsn1 key || { printf '\033[?25h'; return 1; }
      local redraw=0
      if (( filter_mode )); then
        case $key in
          $'\e')
            filter=""; filter_mode=0; sel=0; redraw=1
            ;;
          $'\x7f'|$'\b')
            filter=${filter%?}; redraw=1
            ;;
          ''|$'\n')
            filter_mode=0
            ;;
          *)
            filter+=$key; redraw=1
            ;;
        esac
      else
        case $key in
          $'\e')
            IFS= read -rsn2 -t 0.05 rest || rest=""
            case $rest in
              '[A') sel=$((sel-1)) ;;
              '[B') sel=$((sel+1)) ;;
              *)    filter=""; redraw=1 ;;
            esac
            ;;
          k|K) sel=$((sel-1)) ;;
          j|J) sel=$((sel+1)) ;;
          /) filter_mode=1 ;;
          i|I)
            idx=${DOTSC_REG[${DOTSC_VIS[sel]-0}]:--1}
            if (( idx >= 0 )); then
              dots_show_info "${REG_ID[idx]}" "${REG_MANIFEST[idx]}"
              ui_pause
            else
              ui_clear
              ui_header
              ui_title "Information"
              if [[ ${DOTSC_KIND[${DOTSC_VIS[sel]-0}]:-} == custom ]]; then
                printf '  Provide a raw manifest URL or a dots git repository URL.\n'
                printf '  The launcher fetches the manifest or runs the repo installer.\n'
              else
                printf '  No additional information.\n'
              fi
              ui_hr
              ui_pause
            fi
            continue
            ;;
          q|Q) printf '\033[?25h'; return 1 ;;
          ''|$'\n') break ;;
          *)
            if [[ $key =~ ^[0-9]$ && -z $filter ]]; then
              second=""
              IFS= read -rsn1 -t 0.3 second || second=""
              if [[ $second =~ ^[0-9]$ ]]; then
                num=$((10#$key * 10 + 10#$second))
              else
                num=$((10#$key))
              fi
              if (( num >= 1 && num <= ${#DOTSC_VIS[@]} )); then sel=$((num-1)); break; fi
            fi
            ;;
        esac
      fi
      if (( redraw )); then
        _dots_choose_visible "$filter"
        sel=0
      fi
      if ((${#DOTSC_VIS[@]})); then
        (( sel < 0 )) && sel=$((${#DOTSC_VIS[@]}-1))
        (( sel >= ${#DOTSC_VIS[@]} )) && sel=0
      else
        sel=0
      fi
    done
    printf '\033[?25h'
    i=${DOTSC_VIS[sel]-}
    [[ -n $i ]] || return 1
    choice=${DOTSC_KIND[i]}
    if [[ $choice == custom ]]; then
      DOTS_SELECTED_ID="custom"
      DOTS_SELECTED_NAME="Custom"
      DOTS_SELECTED_MANIFEST=$(dots_prompt_custom) || return 1
      return 0
    elif [[ $choice == back ]]; then
      return 1
    fi
    i=${DOTSC_REG[i]}
    DOTS_SELECTED_ID=${REG_ID[i]}
    DOTS_SELECTED_NAME=${REG_NAME[i]}
    DOTS_SELECTED_MANIFEST=${REG_MANIFEST[i]}
    return 0
  fi

  if [[ ${DOTSC_KIND[sel]} == custom ]]; then
    DOTS_SELECTED_ID="custom"
    DOTS_SELECTED_NAME="Custom"
    DOTS_SELECTED_MANIFEST=$(dots_prompt_custom) || return 1
    return 0
  elif [[ ${DOTSC_KIND[sel]} == back ]]; then
    return 1
  fi
  i=${DOTSC_REG[sel]}
  DOTS_SELECTED_ID=${REG_ID[i]}
  DOTS_SELECTED_NAME=${REG_NAME[i]}
  DOTS_SELECTED_MANIFEST=${REG_MANIFEST[i]}
  return 0
}

# --- Info ------------------------------------------------------------------
dots_show_info() {
  local id=$1 ref=$2 mf tmp purp
  mf=$(dots_manifest_path "$ref") || die "Could not fetch manifest: $ref"
  if [[ $mf =~ ^https?:// ]]; then
    tmp=$(mktemp)
    curl -fsSL "$mf" -o "$tmp" || { rm -f "$tmp"; die "Could not download manifest: $ref"; }
    manifest_parse "$tmp"
    rm -f "$tmp"
  else
    manifest_parse "$mf"
  fi

  ui_header
  ui_title "Dots information"
  purp=${M[purpose]:-daily}; purp=${purp//,/, }
  printf '  %s%s%s\n' "$C_BOLD" "${M[name]:-$id}" "$C_RESET"
  printf '  %s\n\n' "${M[description]:-No description}"
  printf '  %sIncludes:%s\n' "$C_CYAN" "$C_RESET"
  _wrap "${M[includes]:-none}"
  printf '\n  %sAfter install:%s\n' "$C_CYAN" "$C_RESET"
  _wrap "${M[expect]:-none}"
  printf '\n  %sNotes:%s\n' "$C_CYAN" "$C_RESET"
  _wrap "${M[notes]:-none}"
  printf '\n'
  printf '  ID          : %s\n' "$id"
  printf '  Type        : %s\n' "${M[type]:-dots}"
  printf '  Difficulty  : %s\n' "${M[difficulty]:-medium}"
  printf '  Purpose     : %s\n' "$purp"
  printf '  Readiness   : %s\n' "${M[readiness]:-partial}"
  printf '  Repo        : %s (%s)\n' "${M[repo]:-none}" "${M[branch]:-default}"
  printf '  Mode        : %s\n' "${M[install_mode]:-manifest}"
  printf '  Packages    : %s\n' "${M[packages]:-none}"
  printf '  AUR         : %s\n' "${M[aur]:-none}"
  printf '  Installer   : %s %s\n' "${M[installer]:-none}" "${M[installer_args]:-}"
  printf '  Command     : %s\n' "${M[command]:-none}"
  printf '  Copy        : %s\n' "${M[copy]:-none}"
  printf '  Post-hook   : %s\n' "${M[post]:-none}"
  printf '  Compositor  : %s\n' "${M[compositor]:-${COMPOSITOR:-hyprland}}"
  printf '  Recommended : %s\n' "${M[recommended_preset]:-none}"
  printf '  GPU mode    : %s\n' "${M[gpu_mode]:-${GPU_MODE:-offload}}"
  printf '  Login mgr   : %s\n' "${M[login_manager]:-none}"
  ui_hr
}

# --- Uninstall -------------------------------------------------------------
dots_uninstall() {
  state_init
  local active; active=$(state_active)
  [[ -n $active ]] || { warn "No dots installed."; return 0; }
  info "Uninstalling: $active ($(state_active_name))"
  backup_begin "uninstall-$active" >/dev/null
  local p count=0
  if [[ -s $OWNED_PATHS ]]; then
    while IFS= read -r p; do
      [[ -n $p ]] || continue
      [[ -e $p || -L $p ]] || continue
      ((count++))
    done <"$OWNED_PATHS"
  fi
  info "Tracked files to remove: $count"
  if [[ -s $OWNED_PATHS ]]; then
    while IFS= read -r p; do
      [[ -n $p ]] || continue
      [[ -e $p || -L $p ]] || continue
      backup_path "$p"
      if (( DRY_RUN )); then
        printf '%s\n' "${C_DIM}[dry-run] remove:${C_RESET} $p"
      elif [[ $p == "$HOME"/* || $p != /* ]]; then
        rm -f -- "$p"
      else
        as_root rm -f -- "$p"
      fi
    done <"$OWNED_PATHS"
  fi
  if [[ -s $CREATED_DIRS ]]; then
    while IFS= read -r p; do
      [[ -d $p ]] || continue
      if (( DRY_RUN )); then
        printf '%s\n' "${C_DIM}[dry-run] rmdir:${C_RESET} $p"
      else
        rmdir -- "$p" 2>/dev/null || true
      fi
    done < <(awk '{print length"\t"$0}' "$CREATED_DIRS" | sort -rn | cut -f2-)
  fi
  state_clear_owned
  state_clear_active
  ok "Old dots files removed. Your own files were left untouched."
}