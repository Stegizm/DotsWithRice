#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - dots registry, manifest, kur/değiştir/kaldır

# --- Registry --------------------------------------------------------------
dots_load_registry() {
  REG_ID=(); REG_NAME=(); REG_MANIFEST=()
  local file line id name man
  file="$ROOT_DIR/dots/index.conf"
  [[ -r "$file" ]] || die "Registry bulunamadı: $file"
  while IFS='|' read -r id name man || [[ -n $id ]]; do
    id=${id%$'\r'}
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
  [[ -r "$file" ]] || die "Manifest okunamadı: $file"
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

manifest_preview() {
  local id=$1
  ui_header
  ui_title "Kurulum önizlemesi"
  printf '  Kimlik    : %s\n' "$id"
  printf '  Ad        : %s\n' "${M[name]:-$id}"
  printf '  Açıklama  : %s\n' "${M[description]:-}"
  printf '  Repo      : %s (%s)\n' "${M[repo]:-yok}" "${M[branch]:-varsayılan}"
  printf '  Mod       : %s\n' "${M[install_mode]:-manifest}"
  printf '  Paketler  : %s\n' "${M[packages]:-yok}"
  printf '  AUR       : %s\n' "${M[aur]:-yok}"
  printf '  Kopyala   : %s\n' "${M[copy]:-yok}"
  printf '  Post-hook : %s\n' "${M[post]:-yok}"
  printf '  GPU modu  : %s\n' "${M[gpu_mode]:-${GPU_MODE:-offload}}"
  ui_hr
  if [[ ${M[install_mode]:-manifest} == installer ]]; then
    warn "Bu dots kendi kurulum script'ini çalıştıracak (üçüncü taraf kod)."
  fi
}

# --- Klonlama --------------------------------------------------------------
dots_clone_repo() {
  local id=$1 repo=$2 branch=$3 dest
  REPO_DIR="$DATA_DIR/repos/$id"
  [[ -n $repo ]] || return 1

  # Yerel repo yolu desteği (örnek manifestler için)
  if [[ -d $repo ]]; then REPO_DIR=$repo; return 0; fi
  if [[ $repo != http* && -d "$ROOT_DIR/$repo" ]]; then REPO_DIR="$ROOT_DIR/$repo"; return 0; fi

  if (( DRY_RUN )); then
    printf '%s\n' "${C_DIM}[dry-run]${C_RESET} git clone $repo -> $REPO_DIR"
    return 0
  fi
  mkdir -p "$(dirname "$REPO_DIR")"
  if [[ -d $REPO_DIR/.git ]]; then
    info "Repo güncelleniyor: $id"
    git -C "$REPO_DIR" fetch --depth=1 origin || warn "fetch başarısız."
    if [[ -n $branch ]]; then
      git -C "$REPO_DIR" checkout "$branch" 2>/dev/null || true
    fi
    git -C "$REPO_DIR" pull --ff-only || warn "pull başarısız (yerel değişiklik olabilir)."
  else
    info "Repo indiriliyor: $repo"
    local -a args=(clone --depth=1)
    [[ -n $branch ]] && args+=(--branch "$branch")
    args+=("$repo" "$REPO_DIR")
    git "${args[@]}" || die "Repo indirilemedi: $repo"
  fi
}

# --- Sahiplik takipli kopyalama -------------------------------------------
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
    warn "Kaynak yok, atlandı: $src"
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
        printf '%s\n' "${C_DIM}[dry-run] kopyala:${C_RESET} $f -> $target"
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
      printf '%s\n' "${C_DIM}[dry-run] kopyala:${C_RESET} $src -> $target"
    else
      cp -a "$src" "$target"
    fi
    state_add_path "$target"
  fi
}

# --- Paket yardımcıları ----------------------------------------------------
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

# --- Ek (opsiyonel) bileşenler --------------------------------------------
install_base_stack() {
  local -a pkgs=(
    pipewire pipewire-pulse pipewire-audio wireplumber
    networkmanager bluez bluez-utils
    xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    polkit polkit-gnome
    noto-fonts noto-fonts-emoji ttf-dejavu ttf-liberation
    kitty
  )
  info "Temel masaüstü yığını kuruluyor..."
  _install_list_official "${pkgs[@]}" || warn "Bazı temel paketler kurulamadı."
  as_root systemctl enable --now NetworkManager.service 2>/dev/null || true
  as_root systemctl enable --now bluetooth.service 2>/dev/null || true
}

install_game_pkgs() {
  info "Oyun araçları kuruluyor..."
  ensure_multilib || warn "multilib yok; 32-bit paketler atlanacak."
  _install_list_official gamemode mangohud gamescope || warn "Bazı oyun paketleri kurulamadı."
  if (( MULTILIB )); then
    _install_list_official lib32-gamemode lib32-mangohud || warn "Bazı 32-bit paketler kurulamadı."
  fi
}

install_display_manager() {
  info "SDDM kuruluyor..."
  _install_list_official sddm || { warn "SDDM kurulamadı."; return 1; }
  as_root systemctl enable sddm.service 2>/dev/null || true
  warn "Hyprland oturumu görünmezse /usr/share/wayland-sessions/ altını kontrol et."
}

maybe_install_base_stack() {
  local ans=0
  case ${INSTALL_BASE_STACK:-ask} in
    yes) ans=1 ;;
    no) ans=0 ;;
    *) confirm "Temel masaüstü yığını kurulsun mu? (pipewire, NetworkManager, portal, fontlar, kitty)" y && ans=1 ;;
  esac
  (( ans )) && install_base_stack
  return 0
}

maybe_install_game_pkgs() {
  local ans=0
  case ${INSTALL_GAME_PKGS:-ask} in
    yes) ans=1 ;;
    no) ans=0 ;;
    *) confirm "Oyun araçları kurulsun mu? (gamemode, mangohud, gamescope + 32-bit)" y && ans=1 ;;
  esac
  (( ans )) && install_game_pkgs
  return 0
}

maybe_install_dm() {
  local ans=0
  [[ -n ${DM:-} ]] && return 0
  case ${INSTALL_DM:-ask} in
    yes) ans=1 ;;
    no) ans=0 ;;
    *) confirm "Giriş yöneticisi (SDDM) kurulsun mu?" n && ans=1 ;;
  esac
  (( ans )) && install_display_manager
  return 0
}

# --- Installer snapshot (best-effort sahiplik) ----------------------------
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

# --- Kurulum ---------------------------------------------------------------
dots_install_manifest() {
  local id=$1 pair src dst
  if (( DRY_RUN )); then
    info "[dry-run] manifest modu: $id"
    [[ -n ${M[packages]:-} ]] && printf '[dry-run] pacman -S %s\n' "${M[packages]}"
    [[ -n ${M[aur]:-} ]] && printf '[dry-run] AUR -S %s\n' "${M[aur]}"
    for pair in ${M[copy]:-}; do printf '[dry-run] kopyala %s\n' "$pair"; done
    return 0
  fi
  if [[ -n ${M[packages]:-} ]]; then
    # shellcheck disable=SC2086
    _install_list_official ${M[packages]} || warn "Bazı official paketler kurulamadı."
  fi
  if [[ -n ${M[aur]:-} ]]; then
    # shellcheck disable=SC2086
    _install_list_aur ${M[aur]} || warn "Bazı AUR paketleri kurulamadı."
  fi
  for pair in ${M[copy]:-}; do
    if [[ $pair != *:* ]]; then
      warn "copy girişi yok sayıldı (src:dst değil): $pair"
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
      info "Post-hook çalıştırılıyor: ${M[post]}"
      ( cd "$REPO_DIR" && bash "$hook" ) || die "Post-hook başarısız: ${M[post]}"
    else
      warn "Post-hook bulunamadı: ${M[post]}"
    fi
  fi
}

dots_install_installer() {
  local id=$1 cand script="" before after
  if (( DRY_RUN )); then
    info "[dry-run] installer modu: $id (${M[installer]:-install.sh})"
    return 0
  fi
  for cand in "${M[installer]:-}" install.sh install setup.sh setup; do
    [[ -n $cand ]] || continue
    if [[ -f "$REPO_DIR/$cand" ]]; then script="$REPO_DIR/$cand"; break; fi
  done
  [[ -n $script ]] || die "Installer bulunamadı (id=$id)."
  warn "Üçüncü taraf kurulum script'i çalıştırılacak: $script"
  confirm "Çalıştırılsın mı?" n || die "Kullanıcı iptal etti."
  before=$(mktemp); after=$(mktemp)
  _snapshot_user_state "$before"
  if ! ( cd "$REPO_DIR" && bash "$script" ); then
    rm -f "$before" "$after"
    die "Installer başarısız: $script"
  fi
  _snapshot_user_state "$after"
  _snapshot_new_tracked "$before" "$after"
  rm -f "$before" "$after"
  ok "Installer tamamlandı; yeni kullanıcı dosyaları sahipliğe alındı (best-effort)."
}

dots_install_selected() {
  local id=$1 ref=$2 mf mode
  mf=$(dots_manifest_path "$ref") || die "Manifest alınamadı: $ref"
  if [[ $mf =~ ^https?:// ]]; then
    # dry-run: uzak manifesti indirmeden devam
    M=([id]="$id" [name]="$id" [repo]="" [install_mode]="installer" [installer]="install.sh")
    warn "Dry-run: uzak manifest indirilmedi, varsayılan installer modu varsayıldı."
  else
    manifest_parse "$mf"
  fi
  manifest_preview "$id"
  confirm "Kurulum başlasın mı?" y || return 1

  sudo_keepalive
  state_init
  maybe_install_base_stack
  maybe_install_game_pkgs
  maybe_install_dm
  pkg_update

  mode=${M[install_mode]:-manifest}
  if [[ ${M[multilib]:-no} == yes ]]; then
    ensure_multilib || warn "multilib etkin değil; 32-bit paketler sorun çıkarabilir."
  fi
  if [[ -n ${M[repo]:-} ]]; then
    dots_clone_repo "$id" "${M[repo]}" "${M[branch]:-}"
  fi

  case $mode in
    installer) dots_install_installer "$id" ;;
    manifest|*) dots_install_manifest "$id" ;;
  esac

  state_set active_dots "$id"
  state_set active_name "${M[name]:-$id}"
  state_set gpu_mode "${M[gpu_mode]:-${GPU_MODE:-offload}}"
  state_set installed_at "$(date -Is)"
  log "install complete id=$id mode=$mode"

  gpu_apply_managed

  ok "Dots kuruldu: ${M[name]:-$id}"
  ui_hr
  printf '%s\n' "Sonraki adım: oturumu kapatıp Hyprland ile giriş yap (veya 'gpu-doctor' ile kontrol et)."
}

# --- Seçim ----------------------------------------------------------------
dots_prompt_custom() {
  local url f
  url=$(ui_input "Manifest (raw) veya dots repo URL'si")
  [[ -n $url ]] || return 1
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
    printf 'name=Özel dots (%s)\n' "$(basename "$url" .git)"
    printf 'description=Kullanıcı tarafından sağlanan repo\n'
    printf 'repo=%s\n' "$url"
    printf 'install_mode=installer\n'
    printf 'installer=install.sh\n'
  } >"$f"
  printf '%s' "$f"
}

dots_choose() {
  dots_load_registry
  local -a labels=()
  local i
  for ((i=0; i<${#REG_ID[@]}; i++)); do
    labels+=("${REG_NAME[i]}  (${REG_ID[i]})")
  done
  labels+=("Özel manifest / repo URL'si")
  labels+=("Geri")
  ui_menu "Bir dots seç" "${labels[@]}" || return 1
  if (( MENU_RESULT == ${#REG_ID[@]} )); then
    DOTS_SELECTED_ID="custom"
    DOTS_SELECTED_NAME="Özel"
    DOTS_SELECTED_MANIFEST=$(dots_prompt_custom) || return 1
    return 0
  elif (( MENU_RESULT == ${#REG_ID[@]}+1 )); then
    return 1
  fi
  DOTS_SELECTED_ID=${REG_ID[MENU_RESULT]}
  DOTS_SELECTED_NAME=${REG_NAME[MENU_RESULT]}
  DOTS_SELECTED_MANIFEST=${REG_MANIFEST[MENU_RESULT]}
  return 0
}

# --- Kaldırma -------------------------------------------------------------
dots_uninstall() {
  state_init
  local active; active=$(state_active)
  [[ -n $active ]] || { warn "Kurulu dots yok."; return 0; }
  info "Kaldırılıyor: $active ($(state_active_name))"
  backup_begin "uninstall-$active" >/dev/null
  local p
  if [[ -s $OWNED_PATHS ]]; then
    while IFS= read -r p; do
      [[ -n $p ]] || continue
      [[ -e $p || -L $p ]] || continue
      backup_path "$p"
      if (( DRY_RUN )); then
        printf '%s\n' "${C_DIM}[dry-run] sil:${C_RESET} $p"
      else
        rm -f -- "$p"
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
  ok "Eski dots dosyaları kaldırıldı. Kullanıcı dosyalarına dokunulmadı."
}
