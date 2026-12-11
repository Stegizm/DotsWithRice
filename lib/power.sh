#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - power profile management (power-profiles-daemon)

power_balanced() {
  (( DRY_RUN )) && { printf '%s\n' "${C_DIM}[dry-run] powerprofilesctl set balanced${C_RESET}"; return 0; }
  if have powerprofilesctl; then
    powerprofilesctl set balanced 2>/dev/null && info "Power profile: balanced"
  fi
}

power_set_profile() {
  local p=${1:-balanced}
  (( DRY_RUN )) && { printf '%s\n' "${C_DIM}[dry-run] powerprofilesctl set $p${C_RESET}"; return 0; }
  if ! have powerprofilesctl; then
    warn "powerprofilesctl not found (is PPD installed?)."
    return 1
  fi
  if powerprofilesctl set "$p" 2>/dev/null; then
    ok "Power profile: $p"
  else
    warn "Could not set power profile: $p"
    return 1
  fi
}

power_setup() {
  detect_power_daemon
  case ${POWER_DAEMON:-ppd} in
    none)
      info "Power daemon management skipped."
      return 0
      ;;
  esac

  if (( PPD_ACTIVE )); then
    ok "power-profiles-daemon is already active."
    power_balanced
    return 0
  fi

  if (( TLP_ACTIVE || AUTOCPUFREQ_ACTIVE )); then
    warn "TLP/auto-cpufreq is active; it conflicts with power-profiles-daemon."
    if ! confirm "Disable TLP/auto-cpufreq and install PPD?" y; then
      warn "PPD not installed; keeping the current power management."
      return 0
    fi
    if (( TLP_ACTIVE )); then
      as_root systemctl disable --now tlp.service 2>/dev/null || true
      state_set disabled_tlp 1
    fi
    if (( AUTOCPUFREQ_ACTIVE )); then
      as_root systemctl disable --now auto-cpufreq.service 2>/dev/null || true
      state_set disabled_autocpufreq 1
    fi
  fi

  _install_list_official power-profiles-daemon || { warn "Could not install PPD."; return 0; }
  as_root systemctl enable --now power-profiles-daemon.service 2>/dev/null || true
  power_balanced
}

power_restore_disabled() {
  if [[ $(state_get disabled_tlp 0) == 1 ]]; then
    state_set disabled_tlp 0
    if systemctl is-active --quiet power-profiles-daemon 2>/dev/null; then
      as_root systemctl disable --now power-profiles-daemon.service 2>/dev/null || true
    fi
    as_root systemctl enable --now tlp.service 2>/dev/null || true
    ok "Restored TLP."
  fi
  if [[ $(state_get disabled_autocpufreq 0) == 1 ]]; then
    state_set disabled_autocpufreq 0
    if systemctl is-active --quiet power-profiles-daemon 2>/dev/null; then
      as_root systemctl disable --now power-profiles-daemon.service 2>/dev/null || true
    fi
    as_root systemctl enable --now auto-cpufreq.service 2>/dev/null || true
    ok "Restored auto-cpufreq."
  fi
}

power_status() {
  detect_power_daemon
  ui_header
  ui_title "Power management status"
  printf '  PPD installed/active : %s / %s\n' "$PPD_INSTALLED" "$PPD_ACTIVE"
  printf '  TLP active           : %s\n' "$TLP_ACTIVE"
  printf '  auto-cpufreq active  : %s\n' "$AUTOCPUFREQ_ACTIVE"
  if have powerprofilesctl; then
    printf '  Current profile      : %s\n' "$(powerprofilesctl get 2>/dev/null || echo '-')"
  fi
  if (( PPD_ACTIVE && (TLP_ACTIVE || AUTOCPUFREQ_ACTIVE) )); then
    warn "Conflicting power daemons detected. Only one should run at a time."
  fi
}