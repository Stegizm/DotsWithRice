#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - güç profili yönetimi (power-profiles-daemon)

power_balanced() {
  (( DRY_RUN )) && { printf '%s\n' "${C_DIM}[dry-run] powerprofilesctl set balanced${C_RESET}"; return 0; }
  if have powerprofilesctl; then
    powerprofilesctl set balanced 2>/dev/null && info "Güç profili: balanced"
  fi
}

power_set_profile() {
  local p=${1:-balanced}
  (( DRY_RUN )) && { printf '%s\n' "${C_DIM}[dry-run] powerprofilesctl set $p${C_RESET}"; return 0; }
  if ! have powerprofilesctl; then
    warn "powerprofilesctl yok (PPD kurulu değil?)."
    return 1
  fi
  if powerprofilesctl set "$p" 2>/dev/null; then
    ok "Güç profili: $p"
  else
    warn "Güç profili ayarlanamadı: $p"
    return 1
  fi
}

power_setup() {
  detect_power_daemon
  case ${POWER_DAEMON:-ppd} in
    none)
      info "Güç yönetimi daemonu yönetilmeyecek."
      return 0
      ;;
  esac

  if (( PPD_ACTIVE )); then
    ok "power-profiles-daemon zaten etkin."
    power_balanced
    return 0
  fi

  if (( TLP_ACTIVE || AUTOCPUFREQ_ACTIVE )); then
    warn "TLP/auto-cpufreq etkin; power-profiles-daemon ile çakışır."
    if ! confirm "TLP/auto-cpufreq devre dışı bırakılıp PPD kurulsun mu?" y; then
      warn "PPD kurulmadı; mevcut güç yönetimi korunuyor."
      return 0
    fi
    as_root systemctl disable --now tlp.service 2>/dev/null || true
    as_root systemctl disable --now auto-cpufreq.service 2>/dev/null || true
  fi

  _install_list_official power-profiles-daemon || { warn "PPD kurulamadı."; return 0; }
  as_root systemctl enable --now power-profiles-daemon.service 2>/dev/null || true
  power_balanced
}

power_status() {
  detect_power_daemon
  ui_header
  ui_title "Güç yönetimi durumu"
  printf '  PPD kurulu/etkin : %s / %s\n' "$PPD_INSTALLED" "$PPD_ACTIVE"
  printf '  TLP etkin        : %s\n' "$TLP_ACTIVE"
  printf '  auto-cpufreq     : %s\n' "$AUTOCPUFREQ_ACTIVE"
  if have powerprofilesctl; then
    printf '  Aktif profil     : %s\n' "$(powerprofilesctl get 2>/dev/null || echo '-')"
  fi
  if (( PPD_ACTIVE && (TLP_ACTIVE || AUTOCPUFREQ_ACTIVE) )); then
    warn "Çakışan güç daemonları var. Aynı anda yalnızca biri çalışmalı."
  fi
}
