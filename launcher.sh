#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - entry point
# See ./launcher.sh --help

set -o pipefail

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export ROOT_DIR

for _f in common ui detect state backup pkg dots search plugins gpu power; do
  # shellcheck source=/dev/null
  source "$ROOT_DIR/lib/$_f.sh" || { printf 'Could not load lib: %s\n' "$_f" >&2; exit 1; }
done
unset _f

settings_load
gpu_init
state_init
COMPOSITOR=$(state_get compositor "${COMPOSITOR:-hyprland}")

cleanup() {
  [[ -t 1 ]] && printf '\033[?25h'
  sudo_keepalive_stop
}
trap cleanup EXIT INT TERM

usage() {
  cat <<EOF
$APP_NAME v$APP_VERSION - Hyprland dots installer and hybrid GPU helper

Usage:
  ./launcher.sh [options]

Interactive:
  (no options)            Open the main menu

Actions:
  --list                  List known dots collections with evaluation
  --search <word>         Search local dots and GitHub (install from the menu)
  --info <id|ref>         Show details and evaluation for one entry
  --install <id|ref>      Install dots (id, manifest path or URL)
  --uninstall             Remove installed dots (asks about packages)
  --switch                Remove current dots and install new ones
  --preset <name>         Preset for --install: minimal|daily|gaming|developer|all-in-one|custom
  --compositor <name>     Compositor for search/installs: hyprland|niri
  --login-manager <name>  Login manager: sddm|greetd|ly|lightdm|gdm|none
  --gpu <offload|nvidia|integrated|hybrid>
                          Set the GPU mode (nvidia/integrated/hybrid use envycontrol)
  --gpu-doctor            Run GPU diagnostics
  --settings              Open the settings menu
  --install-tools         Install dwr, game-run, gpu-doctor, gpu-mode to /usr/local/bin
  --rollback[=DIR]        Restore a backup (latest if DIR is omitted)
  --self-test             Validate libs/manifests (changes nothing)

General:
  --dry-run               Do not change anything, only print the plan
  -y, --yes               Assume yes for confirmation prompts
  -h, --help              Show this help
  -V, --version           Show the version

Examples:
  ./launcher.sh
  ./launcher.sh --install end4 --preset gaming
  ./launcher.sh --install end4 --preset minimal --dry-run
  ./launcher.sh --search quickshell
  ./launcher.sh --gpu offload
  ./launcher.sh --rollback
EOF
}

dots_print_list() {
  dots_load_registry
  local i mf purp
  printf '%-10s  %-28s  %-5s  %-8s  %-7s  %s\n' "ID" "NAME" "TYPE" "DIFF" "READY" "PURPOSE"
  printf '%-10s  %-28s  %-5s  %-8s  %-7s  %s\n' \
    "----------" "----------------------------" "-----" "--------" "-------" "--------------------------"
  for ((i=0; i<${#REG_ID[@]}; i++)); do
    mf=${REG_MANIFEST[i]}
    if [[ $mf =~ ^https?:// ]]; then
      printf '%-10s  %-28s  %-5s  %-8s  %-7s  %s\n' \
        "${REG_ID[i]}" "${REG_NAME[i]}" "remote" "-" "-" "-"
      continue
    fi
    [[ $mf == /* ]] || mf="$ROOT_DIR/$mf"
    if [[ -r $mf ]] && manifest_parse "$mf" 2>/dev/null; then
      purp=${M[purpose]:-?}
      purp=${purp//,/, }
      printf '%-10s  %-28s  %-5s  %-8s  %-7s  %s\n' \
        "${REG_ID[i]}" "${REG_NAME[i]}" \
        "${M[type]:-?}" "${M[difficulty]:-?}" "${M[readiness]:-?}" "$purp"
    else
      printf '%-10s  %-28s  %-5s  %-8s  %-7s  %s\n' \
        "${REG_ID[i]}" "${REG_NAME[i]}" "?" "?" "?" "?"
    fi
  done
}

resolve_ref() {
  local id=$1 i
  dots_load_registry
  for ((i=0; i<${#REG_ID[@]}; i++)); do
    if [[ ${REG_ID[i]} == "$id" ]]; then
      printf '%s' "${REG_MANIFEST[i]}"
      return 0
    fi
  done
  printf '%s' "$id"
}

# --- Actions ---------------------------------------------------------------
do_install_fresh() {
  local active; active=$(state_active)
  if [[ -n $active ]]; then
    warn "Dots are already installed: $active ($(state_active_name))."
    if confirm "Using 'Switch' is safer than installing on top. Install anyway?" n; then
      :
    else
      return 0
    fi
  fi
  dots_choose || return 0
  dots_install_selected "$DOTS_SELECTED_ID" "$DOTS_SELECTED_MANIFEST"
}

do_switch() {
  local active; active=$(state_active)
  if [[ -z $active ]]; then
    info "No dots installed; starting a fresh install."
    do_install_fresh
    return
  fi
  ui_header
  ui_title "Switch dots"
  printf '  Current: %s (%s)\n\n' "$(state_active_name)" "$active"
  confirm "Remove the current dots and install new ones? (backup taken, your files kept)" y || return 0

  pkg_remove_interactive "$OWNED_PKGS"
  dots_uninstall

  # Keep the GPU/power layer across dots changes.
  gpu_apply_managed

  dots_choose || { warn "No new dots selected; the previous dots were removed."; return 0; }
  dots_install_selected "$DOTS_SELECTED_ID" "$DOTS_SELECTED_MANIFEST"
}

do_search() {
  search_menu || return 0
  [[ -n $SEARCH_SELECTED_ID ]] || return 0
  dots_install_selected "$SEARCH_SELECTED_ID" "$SEARCH_SELECTED_MANIFEST"
}

do_uninstall() {
  local active; active=$(state_active)
  if [[ -z $active ]]; then
    warn "No dots installed."
    return 0
  fi
  ui_header
  ui_title "Uninstall dots"
  printf '  To remove: %s (%s)\n\n' "$(state_active_name)" "$active"
  confirm "Remove the dots files? (backup taken, your files kept)" n || return 0

  pkg_remove_interactive "$OWNED_PKGS"
  dots_uninstall

  local keep_gpu=0
  detect_gpus
  if [[ -n ${DGPU_CARD:-} ]]; then
    if confirm "Keep the GPU/power settings?" y; then
      keep_gpu=1
      gpu_apply_managed
    fi
  fi
  if (( ! keep_gpu )); then
    power_restore_disabled
  fi
}

install_cli_tools() {
  local tmp b
  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run] /usr/local/bin/{dwr,game-run,gpu-doctor,gpu-mode}${C_RESET}"
    return 0
  fi
  as_root install -d /usr/local/bin
  tmp=$(mktemp)
  cat >"$tmp" <<EOF
#!/usr/bin/env bash
exec "$ROOT_DIR/launcher.sh" "\$@"
EOF
  as_root install -m755 "$tmp" /usr/local/bin/dwr
  rm -f "$tmp"
  for b in game-run gpu-doctor gpu-mode; do
    if [[ -f "$ROOT_DIR/bin/$b" ]]; then
      as_root install -m755 "$ROOT_DIR/bin/$b" "/usr/local/bin/$b"
    fi
  done
  ok "CLI tools installed: dwr, game-run, gpu-doctor, gpu-mode"
}

do_gpu_menu() {
  while true; do
    ui_header
    ui_title "GPU / power settings"
    detect_gpus
    printf '  iGPU: %s   dGPU: %s (%s)\n' "${IGPU_CARD:-none}" "${DGPU_PCI:-none}" "${NVIDIA_VERSION:-?}"
    printf '  Stored mode: %s\n\n' "$(state_get gpu_mode "${GPU_MODE:-offload}")"
    ui_menu "GPU / power" \
      "Set offload mode (desktop on iGPU, games on dGPU - recommended)" \
      "Full NVIDIA mode (envycontrol, reboot)" \
      "Hybrid mode (envycontrol)" \
      "Integrated-only mode (envycontrol)" \
      "GPU diagnostics (gpu-doctor)" \
      "Change power profile" \
      "Install CLI tools (dwr, game-run, gpu-doctor, gpu-mode)" \
      "Back" || return 0
    case $MENU_RESULT in
      0) state_set gpu_mode offload; gpu_apply_managed ;;
      1) gpu_switch_mode nvidia ;;
      2) gpu_switch_mode hybrid ;;
      3) gpu_switch_mode integrated ;;
      4) gpu_doctor ;;
      5) gpu_power_profile_menu ;;
      6) install_cli_tools ;;
      7) return 0 ;;
    esac
    ui_pause
  done
}

gpu_power_profile_menu() {
  detect_power_daemon
  ui_header
  ui_menu "Power profile" "power-saver" "balanced" "performance" "Back" || return 0
  case $MENU_RESULT in
    0) power_set_profile power-saver ;;
    1) power_set_profile balanced ;;
    2) power_set_profile performance ;;
    3) return 0 ;;
  esac
}

cycle_setting() {
  # cycle_setting <variable> <value...>
  local var=$1; shift
  local -a vals=("$@")
  local cur i next
  eval "cur=\${$var:-}"
  for ((i=0; i<${#vals[@]}; i++)); do
    if [[ ${vals[i]} == "$cur" ]]; then
      next=${vals[$(((i+1)%${#vals[@]}))]}
      eval "$var=\$next"
      return 0
    fi
  done
  eval "$var=\${vals[0]}"
}

do_settings_menu() {
  while true; do
    ui_header
    ui_title "Settings"
    printf '  1) Default GPU mode        : %s\n' "${GPU_MODE}"
    printf '  2) Power daemon            : %s\n' "${POWER_DAEMON}"
    printf '  3) Keep packages on switch : %s\n' "${KEEP_PKGS}"
    printf '  4) Full system upgrade     : %s\n' "${FULL_UPGRADE}"
    printf '  5) Save and return\n\n'
    ui_menu "Change a setting" \
      "Default GPU mode (offload/nvidia)" \
      "Power daemon (ppd/none)" \
      "Keep packages on switch (ask/yes/no)" \
      "Full system upgrade (ask/yes/no)" \
      "Save and return" || return 0
    case $MENU_RESULT in
      0) cycle_setting GPU_MODE offload nvidia ;;
      1) cycle_setting POWER_DAEMON ppd none ;;
      2) cycle_setting KEEP_PKGS ask yes no ;;
      3) cycle_setting FULL_UPGRADE ask yes no ;;
      4) settings_save; ok "Settings saved: $SETTINGS_FILE"; return 0 ;;
    esac
  done
}

do_status() {
  detect_gpus
  detect_nvidia
  detect_power_daemon
  ui_header
  ui_title "Status"
  local active; active=$(state_active)
  printf '  Distro       : %s\n' "$DISTRO_NAME"
  printf '  Kernel       : %s (%s)\n' "$(uname -r)" "${ARCH:-?}"
  printf '  Version      : %s\n' "$APP_VERSION"
  printf '  Active dots  : %s\n' "${active:-none}"
  [[ -n $active ]] && printf '  Dots name    : %s\n' "$(state_active_name)"
  printf '  AUR helper   : %s\n' "${AUR_HELPER:-none}"
  printf '  iGPU         : %s (%s)\n' "${IGPU_CARD:-none}" "${IGPU_VENDOR:-?}"
  printf '  dGPU         : %s (%s) / driver %s\n' "${DGPU_PCI:-none}" "${DGPU_CARD:-?}" "${NVIDIA_VERSION:-none}"
  printf '  GPU mode     : %s\n' "$(state_get gpu_mode "${GPU_MODE:-offload}")"
  printf '  Compositor   : %s\n' "${COMPOSITOR:-hyprland}"
  printf '  PPD active   : %s\n' "${PPD_ACTIVE:-0}"
  printf '  Bootloader   : %s\n' "${BOOTLOADER:-?}"
  printf '  State dir    : %s\n' "$STATE_DIR"
  printf '  Log          : %s\n' "${LOG_FILE:-$LOG_DIR}"
  ui_hr
  printf '%s\n' "Diagnostics: ./launcher.sh --gpu-doctor"
}

self_test() {
  local rc=0 f id
  printf '%s\n' "== DWR Launcher self-test =="
  for f in common ui detect state backup pkg dots search plugins gpu power; do
    if [[ -r "$ROOT_DIR/lib/$f.sh" ]]; then
      printf 'ok   lib/%s.sh\n' "$f"
    else
      printf 'FAIL lib/%s.sh missing\n' "$f"; rc=1
    fi
  done
  for f in launcher.sh dots/index.conf; do
    [[ -r "$ROOT_DIR/$f" ]] && printf 'ok   %s\n' "$f" || { printf 'FAIL %s missing\n' "$f"; rc=1; }
  done
  if dots_load_registry 2>/dev/null; then
    local i
    for ((i=0; i<${#REG_ID[@]}; i++)); do
      id=${REG_ID[i]}
      if [[ ${REG_MANIFEST[i]} =~ ^https?:// ]]; then
        printf 'skip %-10s remote manifest\n' "$id"
      else
        local mf="${REG_MANIFEST[i]}"
        [[ $mf == /* ]] || mf="$ROOT_DIR/$mf"
        if [[ -r $mf ]]; then
          if ( manifest_parse "$mf" && [[ -n ${M[id]:-} && -n ${M[name]:-} ]] && dots_eval_validate && [[ -n ${M[includes]:-} && -n ${M[expect]:-} ]] ); then
            printf 'ok   %-12s manifest + details\n' "$id"
          else
            printf 'FAIL %-12s manifest/evaluation/details invalid\n' "$id"; rc=1
          fi
        else
          printf 'FAIL %-10s manifest missing: %s\n' "$id" "$mf"; rc=1
        fi
      fi
    done
  else
    printf 'FAIL registry\n'; rc=1
  fi
  if (( rc == 0 )); then
    printf '%s\n' "== self-test: OK =="
  else
    printf '%s\n' "== self-test: FAILED =="
  fi
  return $rc
}

main_menu() {
  local active active_name gpu_line mode_line ppd_txt install_label
  while true; do
    ui_clear
    detect_gpus
    detect_power_daemon
    active=$(state_active)
    active_name=$(state_active_name)
    mode_line=$(state_get gpu_mode "${GPU_MODE:-offload}")
    ppd_txt="disabled"
    (( ${PPD_ACTIVE:-0} )) && ppd_txt="enabled"

    if [[ -n ${DGPU_PCI:-} ]]; then
      gpu_line="iGPU ${IGPU_CARD:-?} + dGPU ${DGPU_PCI} (${NVIDIA_VERSION:-none})"
    else
      gpu_line="iGPU ${IGPU_CARD:-none}"
    fi

    printf '  %sSTATUS%s\n' "$C_CYAN$C_BOLD" "$C_RESET"
    printf '   %s•%s Dots     : %s\n' "$C_GREEN" "$C_RESET" \
      "${active_name:-none}${active:+ ($active)}"
    printf '   %s•%s GPU      : %s\n' "$C_GREEN" "$C_RESET" "$gpu_line"
    printf '   %s•%s GPU mode : %s\n' "$C_GREEN" "$C_RESET" "$mode_line"
    printf '   %s•%s Compositor: %s\n' "$C_GREEN" "$C_RESET" "${COMPOSITOR:-hyprland}"
    printf '   %s•%s Distro   : %s\n' "$C_GREEN" "$C_RESET" "$DISTRO_NAME"
    printf '   %s•%s Version  : %s\n' "$C_GREEN" "$C_RESET" "$APP_VERSION"
    printf '   %s•%s PPD      : %s\n' "$C_GREEN" "$C_RESET" "$ppd_txt"
    printf '\n'
    printf '  %sWHAT IT DOES%s\n' "$C_CYAN$C_BOLD" "$C_RESET"
    printf '   %s•%s Installs / switches / removes Hyprland dots (keeps your files)\n' "$C_DIM" "$C_RESET"
    printf '   %s•%s Configures NVIDIA power management (RTD3, Dynamic Boost, suspend)\n' "$C_DIM" "$C_RESET"
    printf "   %s•%s Offloads games to the dGPU on demand (prime offload)\n" "$C_DIM" "$C_RESET"
    printf '   %s•%s Takes a backup at every step; --rollback restores it\n' "$C_DIM" "$C_RESET"
    ui_hr
    ui_banner

    install_label="Install dots"
    [[ -n $active ]] && install_label="Install new dots (on top of current)"
    ui_menu "Main menu - what do you want to do?" \
      "$install_label" \
      "Switch dots - remove current, install new" \
      "Uninstall dots - clean the current setup" \
      "Search dots - local registry and GitHub" \
      "GPU / power settings - offload, full mode, diagnostics" \
      "Plugins & QoL - hyprpm plugins and quality-of-life packages" \
      "Status and diagnostics - system summary" \
      "Settings - default behavior" \
      "Exit" || return 0
    case $MENU_RESULT in
      0) do_install_fresh ;;
      1) do_switch ;;
      2) do_uninstall ;;
      3) do_search ;;
      4) do_gpu_menu ;;
      5) plugins_menu ;;
      6) do_status ;;
      7) do_settings_menu ;;
      8) return 0 ;;
    esac
    ui_pause
  done
}

# --- Argument parsing ------------------------------------------------------
ACTION=""
OPT_INSTALL=""
OPT_INFO=""
OPT_SEARCH=""
ROLLBACK_DIR=""
GPU_ARG=""
PRESET_ARG=""
LOGIN_MANAGER_CHOICE=""

while (($#)); do
  case $1 in
    -h|--help) usage; exit 0 ;;
    -V|--version)
      hash=""
      if have git && [[ -d "$ROOT_DIR/.git" ]]; then
        hash=$(git -C "$ROOT_DIR" rev-parse --short HEAD 2>/dev/null)
      fi
      printf '%s %s%s\n' "$APP_NAME" "$APP_VERSION" "${hash:+ ($hash)}"
      exit 0
      ;;
    --list) ACTION=list ;;
    --self-test) ACTION=self-test ;;
    --dry-run) DRY_RUN=1 ;;
    -y|--yes) ASSUME_YES=1 ;;
    --uninstall) ACTION=uninstall ;;
    --switch) ACTION=switch ;;
    --gpu-doctor) ACTION=gpu-doctor ;;
    --settings) ACTION=settings ;;
    --install-tools) ACTION=install-tools ;;
    --info)
      ACTION=info; OPT_INFO=${2:-}; shift ;;
    --info=*) ACTION=info; OPT_INFO=${1#*=} ;;
    --install)
      ACTION=install; OPT_INSTALL=${2:-}; shift ;;
    --install=*) ACTION=install; OPT_INSTALL=${1#*=} ;;
    --search)
      ACTION=search; OPT_SEARCH=${2:-}; shift ;;
    --search=*) ACTION=search; OPT_SEARCH=${1#*=} ;;
    --preset)
      PRESET_ARG=${2:-}; shift ;;
    --preset=*) PRESET_ARG=${1#*=} ;;
    --compositor)
      COMPOSITOR=${2:-}; shift ;;
    --compositor=*) COMPOSITOR=${1#*=} ;;
    --login-manager)
      LOGIN_MANAGER_CHOICE=${2:-}; shift ;;
    --login-manager=*) LOGIN_MANAGER_CHOICE=${1#*=} ;;
    --gpu)
      ACTION=gpu; GPU_ARG=${2:-}; shift ;;
    --gpu=*) ACTION=gpu; GPU_ARG=${1#*=} ;;
    --rollback) ACTION=rollback; ROLLBACK_DIR="" ;;
    --rollback=*) ACTION=rollback; ROLLBACK_DIR=${1#*=} ;;
    *) die "Unknown argument: $1 (see --help)" ;;
  esac
  shift
done

case ${LOGIN_MANAGER_CHOICE:-} in
  ""|sddm|greetd|ly|lightdm|gdm|none) ;;
  *) die "Invalid --login-manager '$LOGIN_MANAGER_CHOICE' (sddm|greetd|ly|lightdm|gdm|none)." ;;
esac

case ${COMPOSITOR:-hyprland} in
  hyprland|niri) ;;
  *) die "Invalid --compositor '$COMPOSITOR' (hyprland|niri)." ;;
esac

case $ACTION in
  list)
    dots_print_list
    ;;
  self-test)
    self_test || exit 1
    ;;
  info)
    [[ -n $OPT_INFO ]] || die "--info requires an id or manifest."
    ref=$(resolve_ref "$OPT_INFO")
    dots_show_info "$OPT_INFO" "$ref"
    ;;
  rollback)
    preflight
    restore_backup "$ROLLBACK_DIR"
    ;;
  install)
    [[ -n $OPT_INSTALL ]] || die "--install requires an id or manifest."
    preflight
    ref=$(resolve_ref "$OPT_INSTALL")
    dots_install_selected "$OPT_INSTALL" "$ref"
    ;;
  search)
    [[ -n $OPT_SEARCH ]] || die "--search requires a word."
    preflight
    search_cli "$OPT_SEARCH" || exit 0
    [[ -n $SEARCH_SELECTED_ID ]] || exit 0
    dots_install_selected "$SEARCH_SELECTED_ID" "$SEARCH_SELECTED_MANIFEST"
    ;;
  uninstall)
    preflight
    do_uninstall
    ;;
  switch)
    preflight
    do_switch
    ;;
  gpu)
    preflight
    case ${GPU_ARG:-} in
      offload) state_set gpu_mode offload; gpu_apply_managed ;;
      nvidia|integrated|hybrid) gpu_switch_mode "$GPU_ARG" ;;
      *) die "--gpu expects: offload|nvidia|integrated|hybrid" ;;
    esac
    ;;
  gpu-doctor)
    preflight
    gpu_doctor
    ;;
  settings)
    preflight
    do_settings_menu
    ;;
  install-tools)
    preflight
    install_cli_tools
    ;;
  "")
    preflight
    main_menu
    ;;
esac