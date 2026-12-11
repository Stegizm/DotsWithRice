#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - system detection

detect_distro() {
  DISTRO_ID=""; DISTRO_NAME=""; DISTRO_LIKE=""
  if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    DISTRO_ID=${ID:-}
    DISTRO_NAME=${PRETTY_NAME:-${NAME:-unknown}}
    DISTRO_LIKE=${ID_LIKE:-}
  fi
  if [[ $DISTRO_ID == arch || " $DISTRO_LIKE " == *" arch "* ]]; then
    IS_ARCH=1
  else
    IS_ARCH=0
  fi
}

detect_arch() { ARCH=$(uname -m); }

detect_aur_helper() {
  if have paru; then AUR_HELPER=paru
  elif have yay; then AUR_HELPER=yay
  else AUR_HELPER=""
  fi
}

detect_gpus() {
  IGPU_CARD=""; IGPU_VENDOR=""; DGPU_CARD=""; DGPU_VENDOR=""; DGPU_PCI=""
  local c vendor name
  for c in /sys/class/drm/card[0-9]*; do
    [[ -e "$c" ]] || continue
    name=$(basename "$c")
    [[ $name =~ ^card[0-9]+$ ]] || continue
    [[ -r "$c/device/vendor" ]] || continue
    vendor=$(cat "$c/device/vendor" 2>/dev/null)
    case $vendor in
      0x8086|0x1002)
        if [[ -z $IGPU_CARD ]]; then IGPU_CARD=$name; IGPU_VENDOR=$vendor; fi
        ;;
      0x10de)
        if [[ -z $DGPU_CARD ]]; then
          DGPU_CARD=$name; DGPU_VENDOR=$vendor
          DGPU_PCI=$(basename "$(readlink -f "$c/device")")
        fi
        ;;
    esac
  done
}

detect_nvidia() {
  NVIDIA_PRESENT=0
  NVIDIA_VERSION=""
  NVIDIA_DRIVER="none"
  [[ -e /proc/driver/nvidia/version ]] && NVIDIA_PRESENT=1
  if [[ -r /sys/module/nvidia/version ]]; then
    NVIDIA_VERSION=$(cat /sys/module/nvidia/version 2>/dev/null)
  elif [[ -r /proc/driver/nvidia/version ]]; then
    NVIDIA_VERSION=$(awk 'NR==1{print $8}' /proc/driver/nvidia/version 2>/dev/null)
  fi
  if pacman -Qq nvidia-open-dkms >/dev/null 2>&1 || pacman -Qq nvidia-open >/dev/null 2>&1; then
    NVIDIA_DRIVER="open"
  elif pacman -Qq nvidia-dkms >/dev/null 2>&1 || pacman -Qq nvidia >/dev/null 2>&1; then
    NVIDIA_DRIVER="proprietary"
  fi
}

detect_power_daemon() {
  PPD_INSTALLED=0; TLP_INSTALLED=0; AUTOCPUFREQ_INSTALLED=0
  TLP_ACTIVE=0; AUTOCPUFREQ_ACTIVE=0; PPD_ACTIVE=0
  pacman -Qq power-profiles-daemon >/dev/null 2>&1 && PPD_INSTALLED=1
  pacman -Qq tlp >/dev/null 2>&1 && TLP_INSTALLED=1
  pacman -Qq auto-cpufreq >/dev/null 2>&1 && AUTOCPUFREQ_INSTALLED=1
  if have systemctl; then
    systemctl is-active --quiet tlp.service 2>/dev/null && TLP_ACTIVE=1
    systemctl is-active --quiet auto-cpufreq.service 2>/dev/null && AUTOCPUFREQ_ACTIVE=1
    systemctl is-active --quiet power-profiles-daemon.service 2>/dev/null && PPD_ACTIVE=1
  fi
}

detect_multilib() {
  MULTILIB=0
  if [[ -r /etc/pacman.conf ]]; then
    if grep -Eq '^[[:space:]]*\[multilib\]' /etc/pacman.conf; then
      MULTILIB=1
    fi
  fi
}

detect_bootloader() {
  BOOTLOADER="unknown"
  if [[ -f /boot/loader/loader.conf || -d /boot/loader/entries ]]; then
    BOOTLOADER="systemd-boot"
  elif [[ -f /boot/limine.conf || -f /etc/default/limine ]]; then
    BOOTLOADER="limine"
  elif [[ -f /etc/default/grub ]]; then
    BOOTLOADER="grub"
  fi
}

detect_display_manager() {
  DM=""
  local d
  for d in sddm gdm ly lightdm greetd; do
    if pacman -Qq "$d" >/dev/null 2>&1; then DM=$d; break; fi
  done
  # Prefer the enabled one.
  if have systemctl; then
    for d in sddm gdm ly lightdm greetd; do
      if systemctl is-enabled --quiet "$d.service" 2>/dev/null; then DM=$d; break; fi
    done
  fi
}

detect_all() {
  detect_distro
  detect_arch
  detect_aur_helper
  detect_gpus
  detect_nvidia
  detect_power_daemon
  detect_multilib
  detect_bootloader
  detect_display_manager
}

preflight() {
  [[ ${EUID:-$(id -u)} -eq 0 ]] && die "Do not run as root. Start as your normal user."
  detect_all
  (( IS_ARCH )) || die "Unsupported distribution: $DISTRO_NAME (Arch or ID_LIKE=arch required)."
  have pacman || die "pacman not found."
  [[ ${ARCH:-} == x86_64 ]] || warn "Non-x86_64 architecture is untested ($ARCH)."
  mkdir -p "$STATE_DIR" "$CONFIG_DIR" "$DATA_DIR"
  if have flock; then
    exec 9>"$STATE_DIR/.lock"
    flock -n 9 || die "Another DWR Launcher instance is already running."
  fi
  log_init
  log "distro=$DISTRO_NAME id=$DISTRO_ID kernel=$(uname -r) arch=$ARCH"
  if have curl; then
    curl -fsS --max-time 6 https://archlinux.org >/dev/null 2>&1 \
      || warn "Could not verify internet access (continuing)."
  fi
  local avail_kb
  avail_kb=$(df -Pk "$HOME" 2>/dev/null | awk 'NR==2{print $4}')
  if [[ -n ${avail_kb:-} ]] && (( avail_kb < 2*1024*1024 )); then
    warn "Less than 2GB of free disk space ($((avail_kb/1024)) MB)."
  fi
  if [[ -n ${NVIDIA_VERSION:-} ]]; then log "nvidia driver=$NVIDIA_VERSION type=$NVIDIA_DRIVER"; fi
  if [[ -n ${DGPU_PCI:-} ]]; then log "igpu=$IGPU_CARD($IGPU_VENDOR) dgpu=$DGPU_PCI($DGPU_CARD)"; fi
}