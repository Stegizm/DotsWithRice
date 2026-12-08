#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - pacman / AUR sarmalayıcı

pkg_installed() { pacman -Qq "$1" >/dev/null 2>&1; }

pkg_update() {
  local do_up=1
  case ${FULL_UPGRADE:-ask} in
    yes) do_up=1 ;;
    no)  do_up=0 ;;
    *)
      if confirm "Tam sistem güncellemesi (pacman -Syu) yapılsın mı? Arch'ta önerilir." y; then
        do_up=1
      else
        do_up=0
      fi
      ;;
  esac
  info "Anahtar halkası güncelleniyor..."
  as_root pacman -Sy --needed --noconfirm archlinux-keyring || warn "archlinux-keyring güncellenemedi."
  if (( do_up )); then
    info "Sistem güncelleniyor (pacman -Syu)..."
    as_root pacman -Syu --noconfirm --needed || die "Sistem güncellemesi başarısız."
  else
    warn "Tam güncelleme atlandı. Kısmi güncelleme sorun çıkarabilir."
  fi
}

pkg_install_official() {
  (($#)) || return 0
  local -a pkgs=("$@") missing=()
  local p
  for p in "${pkgs[@]}"; do
    pkg_installed "$p" || missing+=("$p")
  done
  ((${#missing[@]})) || { ok "Zaten kurulu: ${pkgs[*]}"; return 0; }
  info "Kuruluyor (official): ${missing[*]}"
  if as_root pacman -S --needed --noconfirm "${missing[@]}"; then
    return 0
  fi
  warn "Official kurulum başarısız; AUR ile denenecek: ${missing[*]}"
  pkg_install_aur "${missing[@]}"
}

ensure_aur_helper() {
  detect_aur_helper
  [[ -n $AUR_HELPER ]] && return 0
  warn "AUR helper (paru/yay) bulunamadı."
  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run] paru-bin bootstrap${C_RESET}"
    AUR_HELPER=paru
    return 0
  fi
  confirm "paru-bin otomatik kurulsun mu? (base-devel + git gerekir)" y \
    || die "AUR helper olmadan devam edilemez. 'sudo pacman -S --needed base-devel git' sonrası paru-bin kur."
  pkg_install_official base-devel git
  local tmp
  tmp=$(mktemp -d)
  if ! git clone --depth=1 https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin"; then
    rm -rf "$tmp"
    die "paru-bin indirilemedi."
  fi
  if ! ( cd "$tmp/paru-bin" && makepkg -si --needed --noconfirm ); then
    rm -rf "$tmp"
    die "paru derlenemedi."
  fi
  rm -rf "$tmp"
  detect_aur_helper
  [[ -n $AUR_HELPER ]] || die "paru kuruldu ama bulunamadı."
  ok "AUR helper hazır: $AUR_HELPER"
}

pkg_install_aur() {
  (($#)) || return 0
  local -a pkgs=("$@") missing=()
  local p
  for p in "${pkgs[@]}"; do
    pkg_installed "$p" || missing+=("$p")
  done
  ((${#missing[@]})) || { ok "Zaten kurulu: ${pkgs[*]}"; return 0; }
  ensure_aur_helper
  info "Kuruluyor (AUR): ${missing[*]}"
  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run]${C_RESET} $AUR_HELPER -S --needed --noconfirm ${missing[*]}"
    return 0
  fi
  "$AUR_HELPER" -S --needed --noconfirm "${missing[@]}"
}

ensure_multilib() {
  detect_multilib
  (( MULTILIB )) && return 0
  warn "multilib deposu kapalı (32-bit oyun paketleri için gerekli)."
  confirm "multilib otomatik açılsın mı? (/etc/pacman.conf yedeklenir)" n || {
    warn "multilib atlandı."
    return 1
  }
  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run] multilib açılacak${C_RESET}"
    return 0
  fi
  backup_begin multilib >/dev/null
  backup_path /etc/pacman.conf
  as_root cp -a /etc/pacman.conf /etc/pacman.conf.dwr.bak
  as_root sed -i '/^#\[multilib\]/{s/^#//;n;s/^#//}' /etc/pacman.conf
  detect_multilib
  (( MULTILIB )) || { warn "multilib açılamadı; elle düzenle: /etc/pacman.conf"; return 1; }
  as_root pacman -Sy --noconfirm
  ok "multilib etkinleştirildi."
}

# İnteraktif paket kaldırma (dots değişiminde kullanılır).
pkg_remove_interactive() {
  local list_file=$1
  [[ -s $list_file ]] || { info "Kaldırılacak takip edilen paket yok."; return 0; }
  local -a pkgs=()
  mapfile -t pkgs <"$list_file"
  ((${#pkgs[@]})) || return 0
  info "Dots ile kurulan takip edilen paketler:"
  printf '  %s\n' "${pkgs[@]}"
  local keep
  case ${KEEP_PKGS:-ask} in
    yes) info "Paketler korunacak."; return 0 ;;
    no)  keep=0 ;;
    *)
      ui_menu "Eski paketler ne olsun?" \
        "Sakla (paylaşımlı bağımlılıklar güvende)" \
        "Kaldır (pacman -Rns --noconfirm)" || return 0
      if (( MENU_RESULT == 0 )); then
        info "Paketler korunacak."
        return 0
      fi
      keep=0
      ;;
  esac
  info "Paketler kaldırılıyor: ${pkgs[*]}"
  if ! as_root pacman -Rns --noconfirm "${pkgs[@]}"; then
    warn "Bazı paketler kaldırılamadı (başka paketlerce gerekli olabilir)."
  fi
  : >"$OWNED_PKGS"
}
