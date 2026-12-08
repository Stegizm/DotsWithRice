#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - hibrit GPU yönetimi (Intel/AMD iGPU + NVIDIA dGPU)

GPU_ENV_FILE=""   # gpu_init içinde doldurulur

gpu_init() {
  GPU_ENV_FILE="$HOME/.config/environment.d/90-$APP_ID-gpu.conf"
}

_find_igpu_icd() {
  local f
  if [[ ${IGPU_VENDOR:-} == 0x8086 ]]; then
    for f in /usr/share/vulkan/icd.d/intel_icd.x86_64.json /usr/share/vulkan/icd.d/intel_icd*.json; do
      [[ -e $f ]] && { printf '%s' "$f"; return 0; }
    done
  else
    for f in /usr/share/vulkan/icd.d/radeon_icd.x86_64.json /usr/share/vulkan/icd.d/radeon_icd*.json; do
      [[ -e $f ]] && { printf '%s' "$f"; return 0; }
    done
  fi
  printf '%s' ""
}

gpu_install_driver() {
  [[ ${DGPU_VENDOR:-} == 0x10de ]] || return 0
  if pkg_installed nvidia-utils; then
    ok "NVIDIA sürücüsü zaten kurulu (nvidia-utils)."
  else
    info "NVIDIA açık kaynak sürücüsü kuruluyor..."
    pkg_install_official nvidia-open-dkms nvidia-utils nvidia-settings nvidia-prime \
      libva-nvidia-driver libva-utils vulkan-icd-loader \
      || warn "NVIDIA sürücü paketlerinin bir kısmı kurulamadı."
  fi
  if ! pkg_installed lib32-nvidia-utils; then
    if confirm "32-bit NVIDIA paketleri (Steam/Wine) kurulsun mu?" y; then
      ensure_multilib && pkg_install_official lib32-nvidia-utils lib32-opencl-nvidia lib32-vulkan-icd-loader \
        || warn "32-bit NVIDIA paketleri kurulamadı."
    fi
  fi
}

gpu_write_udev() {
  [[ ${DGPU_VENDOR:-} == 0x10de ]] || return 0
  local content
  content='# Managed by DWR Launcher - NVIDIA RTD3
ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x030000", TEST=="power/control", ATTR{power/control}="auto"
ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x030200", TEST=="power/control", ATTR{power/control}="auto"
ACTION=="bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x030000", TEST=="power/control", ATTR{power/control}="auto"
ACTION=="bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x030200", TEST=="power/control", ATTR{power/control}="auto"
ACTION=="unbind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x030000", TEST=="power/control", ATTR{power/control}="on"
ACTION=="unbind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", ATTR{class}=="0x030200", TEST=="power/control", ATTR{power/control}="on"'
  write_root_file /etc/udev/rules.d/80-nvidia-pm.rules "$content"
}

gpu_write_modprobe() {
  [[ ${DGPU_VENDOR:-} == 0x10de ]] || return 0
  local pm=0x02 name
  name=$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1)
  if [[ $name =~ (RTX[[:space:]]*(30|40|50)|Ada|A[0-9]{2,4}|L4|L40|H100) ]]; then
    pm=0x03   # Ampere+ laptop: fine-grained (varsayılan)
  fi
  local content
  content="# Managed by DWR Launcher - NVIDIA power management
options nvidia NVreg_DynamicPowerManagement=$pm
options nvidia NVreg_PreserveVideoMemoryAllocations=1"
  write_root_file /etc/modprobe.d/dwr-nvidia.conf "$content"
}

gpu_enable_services() {
  (( ${NVIDIA_PRESENT:-0} )) || return 0
  as_root systemctl enable nvidia-powerd.service 2>/dev/null || true
  # UVM persistence RTD3'ü kapatır; etkinse kapat.
  as_root systemctl disable --now nvidia-persistenced.service 2>/dev/null || true
  local svc
  for svc in nvidia-suspend nvidia-resume nvidia-hibernate; do
    if systemctl cat "$svc.service" >/dev/null 2>&1; then
      as_root systemctl enable "$svc.service" 2>/dev/null || true
    fi
  done
  as_root udevadm control --reload-rules 2>/dev/null || true
  as_root udevadm trigger 2>/dev/null || true
}

gpu_write_env_offload() {
  local libva icd egl content
  if [[ ${IGPU_VENDOR:-} == 0x8086 ]]; then libva=iHD; else libva=radeonsi; fi
  icd=$(_find_igpu_icd)
  egl=/usr/share/glvnd/egl_vendor.d/50_mesa.json
  content="# Managed by DWR Launcher - desktop renders on iGPU
AQ_DRM_DEVICES=/dev/dri/${IGPU_CARD}
LIBVA_DRIVER_NAME=$libva"
  [[ -e $egl ]] && content+=$'\n'"__EGL_VENDOR_LIBRARY_FILENAMES=$egl"
  [[ -n $icd ]] && content+=$'\n'"VK_DRIVER_FILES=$icd"
  write_managed_file "$GPU_ENV_FILE" "$content"
  state_set gpu_mode offload
  ok "Ortam iGPU'ya ayarlandı (offload). Oyunlar için: game-run."
}

gpu_write_env_nvidia() {
  local content
  content="# Managed by DWR Launcher - NVIDIA-only session
AQ_DRM_DEVICES=/dev/dri/${DGPU_CARD}
GBM_BACKEND=nvidia-drm
LIBVA_DRIVER_NAME=nvidia
__GLX_VENDOR_LIBRARY_NAME=nvidia"
  write_managed_file "$GPU_ENV_FILE" "$content"
  state_set gpu_mode nvidia
  ok "Ortam NVIDIA GPU'ya ayarlandı (tam mod)."
}

gpu_apply_managed() {
  gpu_init
  detect_gpus
  detect_nvidia
  if [[ -z ${DGPU_CARD:-} ]]; then
    warn "NVIDIA dGPU tespit edilemedi; GPU katmanı atlandı."
    return 0
  fi
  if [[ -z ${IGPU_CARD:-} ]]; then
    warn "iGPU tespit edilemedi; offload modu güvenilir olmayabilir."
  fi

  gpu_install_driver
  gpu_write_udev
  gpu_write_modprobe
  gpu_enable_services

  local mode
  mode=$(state_get gpu_mode "${GPU_MODE:-offload}")
  case $mode in
    nvidia) gpu_write_env_nvidia ;;
    *)      mode=offload; gpu_write_env_offload ;;
  esac

  power_setup
  info "GPU modu: $mode | iGPU: ${IGPU_CARD:-?} | dGPU: ${DGPU_PCI:-?}"
  info "Değişikliklerin etkinleşmesi için yeniden başlatma önerilir."
}

gpu_switch_mode() {
  local mode=$1
  case $mode in
    integrated|hybrid|nvidia) ;;
    *) die "Geçersiz GPU modu: $mode (integrated|hybrid|nvidia)" ;;
  esac
  gpu_init
  detect_gpus
  gpu_install_driver
  pkg_install_aur envycontrol || die "envycontrol kurulamadı."
  info "envycontrol ile mod değiştiriliyor: $mode"
  as_root envycontrol -s "$mode" || die "envycontrol başarısız."
  case $mode in
    nvidia) gpu_write_env_nvidia ;;
    *)      gpu_write_env_offload ;;
  esac
  state_set gpu_mode "$mode"
  warn "GPU modu '$mode' olarak ayarlandı. Yeniden başlatma gerekir."
}

gpu_status() {
  gpu_init
  detect_gpus
  detect_nvidia
  ui_header
  ui_title "GPU durumu"
  printf '  Dağıtım       : %s\n' "$DISTRO_NAME"
  printf '  iGPU          : %s (%s) -> /dev/dri/%s\n' "${IGPU_CARD:-yok}" "${IGPU_VENDOR:-?}" "${IGPU_CARD:-?}"
  printf '  dGPU          : %s (%s) -> /dev/dri/%s\n' "${DGPU_PCI:-yok}" "${DGPU_CARD:-?}" "${DGPU_CARD:-?}"
  printf '  NVIDIA sürücü : %s (%s)\n' "${NVIDIA_VERSION:-yok}" "${NVIDIA_DRIVER:-none}"
  printf '  Kayıtlı mod   : %s\n' "$(state_get gpu_mode "${GPU_MODE:-offload}")"
  printf '  Env dosyası   : %s\n' "$GPU_ENV_FILE"
  if [[ -n ${DGPU_PCI:-} && -r /sys/bus/pci/devices/$DGPU_PCI/power/runtime_status ]]; then
    printf '  RTD3 durumu   : %s\n' "$(cat "/sys/bus/pci/devices/$DGPU_PCI/power/runtime_status")"
  fi
  if [[ -n ${DGPU_PCI:-} && -r /proc/driver/nvidia/gpus/$DGPU_PCI/power ]]; then
    grep -E 'Runtime D3 status|Video Memory' "/proc/driver/nvidia/gpus/$DGPU_PCI/power" | sed 's/^/  /'
  fi
}

gpu_doctor() {
  gpu_init
  detect_gpus
  detect_nvidia
  local problems=0
  ui_header
  ui_title "GPU tanılama (gpu-doctor)"

  if [[ -z ${DGPU_CARD:-} ]]; then
    warn "NVIDIA dGPU bulunamadı."
    problems=$((problems+1))
  else
    ok "dGPU: $DGPU_PCI"
  fi

  if [[ -n ${DGPU_PCI:-} && -r /sys/bus/pci/devices/$DGPU_PCI/power/runtime_status ]]; then
    local rs; rs=$(cat "/sys/bus/pci/devices/$DGPU_PCI/power/runtime_status")
    printf '  runtime_status: %s\n' "$rs"
    if [[ $rs == suspended ]]; then
      ok "dGPU uyku durumunda (RTD3 çalışıyor)."
    else
      warn "dGPU şu an aktif ($rs). Boşta değilse bir süreç onu uyanık tutuyor olabilir."
    fi
  else
    warn "/sys .../power/runtime_status okunamadı."
    problems=$((problems+1))
  fi

  if [[ -n ${DGPU_PCI:-} && -r /proc/driver/nvidia/gpus/$DGPU_PCI/power ]]; then
    grep -E 'Runtime D3 status' "/proc/driver/nvidia/gpus/$DGPU_PCI/power" | sed 's/^/  /'
  fi

  if pkg_installed nvidia-utils; then ok "nvidia-utils kurulu."; else warn "nvidia-utils yok."; problems=$((problems+1)); fi
  if have prime-run; then ok "prime-run mevcut."; else warn "prime-run yok (nvidia-prime)."; problems=$((problems+1)); fi
  if [[ -f $GPU_ENV_FILE ]]; then ok "GPU env dosyası mevcut: $GPU_ENV_FILE"; else warn "GPU env dosyası yok."; problems=$((problems+1)); fi
  if systemctl is-active --quiet power-profiles-daemon 2>/dev/null; then ok "power-profiles-daemon etkin."; else warn "PPD etkin değil."; fi
  if systemctl is-active --quiet tlp 2>/dev/null; then warn "TLP etkin (PPD ile çakışabilir)."; fi

  ui_hr
  if (( problems )); then
    warn "Tanılama $problems sorun bildirdi. Log: $LOG_FILE"
  else
    ok "Belirgin bir sorun yok."
  fi
  printf '%s\n' "Notlar: 'nvidia-smi' GPU'yu uyandırır; boşta güç ölçümü için kullanma."
  printf '%s\n' "Oyun: game-run %command%  |  Steam: game-run %%command%%"
}
