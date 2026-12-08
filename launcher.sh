#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - giriş noktası
# Kullanım için: ./launcher.sh --help

set -o pipefail

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export ROOT_DIR

for _f in common ui detect state backup pkg dots gpu power; do
  # shellcheck source=/dev/null
  source "$ROOT_DIR/lib/$_f.sh" || { printf 'lib yüklenemedi: %s\n' "$_f" >&2; exit 1; }
done
unset _f

settings_load
gpu_init
state_init

cleanup() {
  [[ -t 1 ]] && printf '\033[?25h'
  sudo_keepalive_stop
}
trap cleanup EXIT INT TERM

usage() {
  cat <<EOF
$APP_NAME v$APP_VERSION - Hyprland dots kurucu ve hibrit GPU yardımcısı

Kullanım:
  ./launcher.sh [seçenekler]

Etkileşimli:
  (seçenek yok)          Ana menüyü açar

Eylemler:
  --list                 Kayıtlı dots'ları listeler
  --install <id|ref>     Dots kur (id, manifest yolu veya URL)
  --uninstall            Kurulu dots'u kaldır (paketler sorulur)
  --switch               Mevcut dots'u kaldırıp yenisini kur
  --gpu <offload|nvidia|integrated|hybrid>
                         GPU modunu ayarla (nvidia/integrated/hybrid: envycontrol)
  --gpu-doctor           GPU tanılama
  --settings             Ayarlar menüsü
  --install-tools        /usr/local/bin'e dwr, game-run, gpu-doctor, gpu-mode kur
  --rollback[=DIR]       Yedeği geri yükle (DIR yoksa en son)
  --self-test            Manifest/lib sağlık kontrolü (sistem değiştirmez)

Genel:
  --dry-run              Hiçbir değişiklik yapma, planı göster
  -y, --yes              Onay sorularını otomatik evet say
  -h, --help             Bu yardımı göster
  -V, --version          Sürümü göster

Örnekler:
  ./launcher.sh
  ./launcher.sh --install end4 --dry-run
  ./launcher.sh --gpu offload
  ./launcher.sh --rollback
EOF
}

dots_print_list() {
  dots_load_registry
  local i
  printf '%-12s %-34s %s\n' "ID" "AD" "MANIFEST"
  printf '%-12s %-34s %s\n' "------------" "----------------------------------" "--------"
  for ((i=0; i<${#REG_ID[@]}; i++)); do
    printf '%-12s %-34s %s\n' "${REG_ID[i]}" "${REG_NAME[i]}" "${REG_MANIFEST[i]}"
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

# --- Eylemler -------------------------------------------------------------
do_install_fresh() {
  local active; active=$(state_active)
  if [[ -n $active ]]; then
    warn "Zaten kurulu dots var: $active ($(state_active_name))."
    if confirm "Yeni dots'u mevcut olanın üstüne kurmak yerine 'Değiştir' kullanmak daha güvenli. Yine de üstüne kurulsun mu?" n; then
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
    info "Kurulu dots yok; yeni kuruluma yönlendiriliyor."
    do_install_fresh
    return
  fi
  ui_header
  ui_title "Dots değiştir"
  printf '  Mevcut: %s (%s)\n\n' "$(state_active_name)" "$active"
  confirm "Eski dots dosyaları kaldırılıp yeni dots kurulsun mu? (yedek alınır, kullanıcı dosyaları korunur)" y || return 0

  pkg_remove_interactive "$OWNED_PKGS"
  dots_uninstall

  # GPU/güç katmanı dots değişiminde korunur.
  gpu_apply_managed

  dots_choose || { warn "Yeni dots seçilmedi; eski dots kaldırıldı."; return 0; }
  dots_install_selected "$DOTS_SELECTED_ID" "$DOTS_SELECTED_MANIFEST"
}

do_uninstall() {
  local active; active=$(state_active)
  if [[ -z $active ]]; then
    warn "Kurulu dots yok."
    return 0
  fi
  ui_header
  ui_title "Dots kaldır"
  printf '  Kaldırılacak: %s (%s)\n\n' "$(state_active_name)" "$active"
  confirm "Dots dosyaları kaldırılsın mı? (yedek alınır, kullanıcı dosyaları korunur)" n || return 0

  pkg_remove_interactive "$OWNED_PKGS"
  dots_uninstall

  detect_gpus
  if [[ -n ${DGPU_CARD:-} ]]; then
    if confirm "GPU/güç ayarları korunsun mu?" y; then
      gpu_apply_managed
    fi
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
  ok "CLI araçları kuruldu: dwr, game-run, gpu-doctor, gpu-mode"
}

do_gpu_menu() {
  while true; do
    ui_header
    ui_title "GPU / güç ayarları"
    detect_gpus
    printf '  iGPU: %s   dGPU: %s (%s)\n' "${IGPU_CARD:-yok}" "${DGPU_PCI:-yok}" "${NVIDIA_VERSION:-?}"
    printf '  Kayıtlı mod: %s\n\n' "$(state_get gpu_mode "${GPU_MODE:-offload}")"
    ui_menu "GPU / güç" \
      "Offload moduna ayarla (masaüstü iGPU, oyunlar dGPU - önerilen)" \
      "Tam NVIDIA modu (envycontrol, yeniden başlatma)" \
      "Hibrit moda dön (envycontrol)" \
      "Integrated moduna dön (envycontrol)" \
      "GPU tanılama (gpu-doctor)" \
      "Güç profilini değiştir" \
      "CLI araçlarını kur (dwr, game-run, gpu-doctor, gpu-mode)" \
      "Geri" || return 0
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
  ui_menu "Güç profili" "power-saver" "balanced" "performance" "Geri" || return 0
  case $MENU_RESULT in
    0) power_set_profile power-saver ;;
    1) power_set_profile balanced ;;
    2) power_set_profile performance ;;
    3) return 0 ;;
  esac
}

cycle_setting() {
  # cycle_setting <değişken> <değer...>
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
    ui_title "Ayarlar"
    printf '  1) Varsayılan GPU modu     : %s\n' "${GPU_MODE}"
    printf '  2) Güç daemonu             : %s\n' "${POWER_DAEMON}"
    printf '  3) Oyun paketleri          : %s\n' "${INSTALL_GAME_PKGS}"
    printf '  4) Temel masaüstü yığını   : %s\n' "${INSTALL_BASE_STACK}"
    printf '  5) Giriş yöneticisi (SDDM) : %s\n' "${INSTALL_DM}"
    printf '  6) Eski paketler           : %s\n' "${KEEP_PKGS}"
    printf '  7) Tam sistem güncellemesi : %s\n' "${FULL_UPGRADE}"
    printf '  8) Kaydet ve dön\n\n'
    ui_menu "Ayarı değiştir" \
      "GPU modu (offload/nvidia)" \
      "Güç daemonu (ppd/none)" \
      "Oyun paketleri (ask/yes/no)" \
      "Temel masaüstü yığını (ask/yes/no)" \
      "Giriş yöneticisi (ask/yes/no)" \
      "Eski paketler (ask/yes/no)" \
      "Tam güncelleme (ask/yes/no)" \
      "Kaydet ve dön" || return 0
    case $MENU_RESULT in
      0) cycle_setting GPU_MODE offload nvidia ;;
      1) cycle_setting POWER_DAEMON ppd none ;;
      2) cycle_setting INSTALL_GAME_PKGS ask yes no ;;
      3) cycle_setting INSTALL_BASE_STACK ask yes no ;;
      4) cycle_setting INSTALL_DM ask yes no ;;
      5) cycle_setting KEEP_PKGS ask yes no ;;
      6) cycle_setting FULL_UPGRADE ask yes no ;;
      7) settings_save; ok "Ayarlar kaydedildi: $SETTINGS_FILE"; return 0 ;;
    esac
  done
}

do_status() {
  detect_gpus
  detect_nvidia
  detect_power_daemon
  ui_header
  ui_title "Durum"
  local active; active=$(state_active)
  printf '  Dağıtım      : %s\n' "$DISTRO_NAME"
  printf '  Çekirdek     : %s (%s)\n' "$(uname -r)" "${ARCH:-?}"
  printf '  Aktif dots   : %s\n' "${active:-yok}"
  [[ -n $active ]] && printf '  Dots adı     : %s\n' "$(state_active_name)"
  printf '  AUR helper   : %s\n' "${AUR_HELPER:-yok}"
  printf '  iGPU         : %s (%s)\n' "${IGPU_CARD:-yok}" "${IGPU_VENDOR:-?}"
  printf '  dGPU         : %s (%s) / sürücü %s\n' "${DGPU_PCI:-yok}" "${DGPU_CARD:-?}" "${NVIDIA_VERSION:-yok}"
  printf '  GPU modu     : %s\n' "$(state_get gpu_mode "${GPU_MODE:-offload}")"
  printf '  PPD etkin    : %s\n' "${PPD_ACTIVE:-0}"
  printf '  Bootloader   : %s\n' "${BOOTLOADER:-?}"
  printf '  Durum dizini : %s\n' "$STATE_DIR"
  printf '  Log          : %s\n' "${LOG_FILE:-$LOG_DIR}"
  ui_hr
  printf '%s\n' "Tanılama: ./launcher.sh --gpu-doctor"
}

self_test() {
  local rc=0 f id
  printf '%s\n' "== DWR Launcher self-test =="
  for f in common ui detect state backup pkg dots gpu power; do
    if [[ -r "$ROOT_DIR/lib/$f.sh" ]]; then
      printf 'ok   lib/%s.sh\n' "$f"
    else
      printf 'FAIL lib/%s.sh eksik\n' "$f"; rc=1
    fi
  done
  for f in launcher.sh dots/index.conf; do
    [[ -r "$ROOT_DIR/$f" ]] && printf 'ok   %s\n' "$f" || { printf 'FAIL %s eksik\n' "$f"; rc=1; }
  done
  if dots_load_registry 2>/dev/null; then
    local i
    for ((i=0; i<${#REG_ID[@]}; i++)); do
      id=${REG_ID[i]}
      if [[ ${REG_MANIFEST[i]} =~ ^https?:// ]]; then
        printf 'skip %-10s uzak manifest\n' "$id"
      else
        local mf="${REG_MANIFEST[i]}"
        [[ $mf == /* ]] || mf="$ROOT_DIR/$mf"
        if [[ -r $mf ]]; then
          if ( manifest_parse "$mf" && [[ -n ${M[id]:-} && -n ${M[name]:-} ]] ); then
            printf 'ok   %-10s manifest\n' "$id"
          else
            printf 'FAIL %-10s manifest eksik alan\n' "$id"; rc=1
          fi
        else
          printf 'FAIL %-10s manifest yok: %s\n' "$id" "$mf"; rc=1
        fi
      fi
    done
  else
    printf 'FAIL registry\n'; rc=1
  fi
  if (( rc == 0 )); then
    printf '%s\n' "== self-test: TAMAM =="
  else
    printf '%s\n' "== self-test: HATA =="
  fi
  return $rc
}

main_menu() {
  local active active_name gpu_line mode_line ppd_txt install_label
  while true; do
    ui_header
    detect_gpus
    detect_power_daemon
    active=$(state_active)
    active_name=$(state_active_name)
    mode_line=$(state_get gpu_mode "${GPU_MODE:-offload}")
    ppd_txt="kapalı"
    (( ${PPD_ACTIVE:-0} )) && ppd_txt="etkin"

    if [[ -n ${DGPU_PCI:-} ]]; then
      gpu_line="iGPU ${IGPU_CARD:-?} + dGPU ${DGPU_PCI} (${NVIDIA_VERSION:-yok})"
    else
      gpu_line="iGPU ${IGPU_CARD:-yok}"
    fi

    printf '  %sDURUM%s\n' "$C_CYAN$C_BOLD" "$C_RESET"
    printf '   %s•%s Dots     : %s\n' "$C_GREEN" "$C_RESET" \
      "${active_name:-yok}${active:+ ($active)}"
    printf '   %s•%s GPU      : %s\n' "$C_GREEN" "$C_RESET" "$gpu_line"
    printf '   %s•%s GPU modu : %s\n' "$C_GREEN" "$C_RESET" "$mode_line"
    printf '   %s•%s Dağıtım  : %s\n' "$C_GREEN" "$C_RESET" "$DISTRO_NAME"
    printf '   %s•%s PPD      : %s\n' "$C_GREEN" "$C_RESET" "$ppd_txt"
    printf '\n'
    printf '  %sNE YAPAR?%s\n' "$C_CYAN$C_BOLD" "$C_RESET"
    printf '   %s•%s Hyprland dots kurar / değiştirir / kaldırır (kullanıcı dosyalarını korur)\n' "$C_DIM" "$C_RESET"
    printf '   %s•%s NVIDIA güç yönetimini ayarlar (RTD3, Dynamic Boost, suspend)\n' "$C_DIM" "$C_RESET"
    printf "   %s•%s Oyunları gerektiğinde dGPU'ya yönlendirir (prime offload)\n" "$C_DIM" "$C_RESET"
    printf '   %s•%s Her adımda yedek alır; --rollback ile geri döner\n' "$C_DIM" "$C_RESET"
    ui_hr

    install_label="Dots kur"
    [[ -n $active ]] && install_label="Yeni dots kur (mevcut üstüne)"
    ui_menu "Ana menü — ne yapmak istersin?" \
      "$install_label" \
      "Dots değiştir — eskiyi kaldır, yenisini kur" \
      "Dots kaldır — kurulu dots'u temizle" \
      "GPU / güç ayarları — offload, tam mod, tanılama" \
      "Durum ve tanılama — sistem özeti ve gpu-doctor" \
      "Ayarlar — varsayılan davranışlar" \
      "Çıkış" || return 0
    case $MENU_RESULT in
      0) do_install_fresh ;;
      1) do_switch ;;
      2) do_uninstall ;;
      3) do_gpu_menu ;;
      4) do_status ;;
      5) do_settings_menu ;;
      6) return 0 ;;
    esac
    ui_pause
  done
}

# --- Argüman ayrıştırma ----------------------------------------------------
ACTION=""
OPT_INSTALL=""
ROLLBACK_DIR=""
GPU_ARG=""

while (($#)); do
  case $1 in
    -h|--help) usage; exit 0 ;;
    -V|--version) printf '%s %s\n' "$APP_NAME" "$APP_VERSION"; exit 0 ;;
    --list) ACTION=list ;;
    --self-test) ACTION=self-test ;;
    --dry-run) DRY_RUN=1 ;;
    -y|--yes) ASSUME_YES=1 ;;
    --uninstall) ACTION=uninstall ;;
    --switch) ACTION=switch ;;
    --gpu-doctor) ACTION=gpu-doctor ;;
    --settings) ACTION=settings ;;
    --install-tools) ACTION=install-tools ;;
    --install)
      ACTION=install; OPT_INSTALL=${2:-}; shift ;;
    --install=*) ACTION=install; OPT_INSTALL=${1#*=} ;;
    --gpu)
      ACTION=gpu; GPU_ARG=${2:-}; shift ;;
    --gpu=*) ACTION=gpu; GPU_ARG=${1#*=} ;;
    --rollback) ACTION=rollback; ROLLBACK_DIR="" ;;
    --rollback=*) ACTION=rollback; ROLLBACK_DIR=${1#*=} ;;
    *) die "Bilinmeyen argüman: $1 (--help)" ;;
  esac
  shift
done

case $ACTION in
  list)
    dots_print_list
    ;;
  self-test)
    self_test || exit 1
    ;;
  rollback)
    preflight
    restore_backup "$ROLLBACK_DIR"
    ;;
  install)
    [[ -n $OPT_INSTALL ]] || die "--install için bir id/manifest gerekli."
    preflight
    ref=$(resolve_ref "$OPT_INSTALL")
    dots_install_selected "$OPT_INSTALL" "$ref"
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
      *) die "--gpu için: offload|nvidia|integrated|hybrid" ;;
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
