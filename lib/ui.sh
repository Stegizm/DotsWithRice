#!/usr/bin/env bash
# DWR Launcher - saf bash / ANSI arayüz

ui_clear() { [[ -t 1 ]] && printf '\033[H\033[2J'; }
ui_hr() { printf '%s\n' "${C_DIM}------------------------------------------------------------${C_RESET}"; }

ui_header() {
  ui_clear
  printf '%s\n' "${C_MAG}${C_BOLD}  ____  _        __   _                            ${C_RESET}"
  printf '%s\n' "${C_MAG}${C_BOLD} |  _ \\ \\ \\      / /  | |                           ${C_RESET}"
  printf '%s\n' "${C_MAG}${C_BOLD} | | | | \\ \\ /\\ / /   | |     __ _ _   _ _ __  ___  ${C_RESET}"
  printf '%s\n' "${C_MAG}${C_BOLD} | |_| |  \\ V  V /    | |    / _\` | | | | '_ \\/ __| ${C_RESET}"
  printf '%s\n' "${C_MAG}${C_BOLD} |____/    \\_/\\_/     |_|    \\__,_|\\__,_|_| |_\\___| ${C_RESET}"
  printf '%s\n' "${C_DIM}  Hyprland dots kurucu + hibrit GPU yardımcısı  v$APP_VERSION${C_RESET}"
  printf '\n'
}

ui_title() { printf '%s\n\n' "${C_CYAN}${C_BOLD}$*${C_RESET}"; }

ui_info()   { info "$*"; }
ui_warn()   { warn "$*"; }
ui_ok()     { ok "$*"; }
ui_err()    { err "$*"; }

# ui_menu <başlık> <seçenek...>  -> MENU_RESULT index
ui_menu() {
  local title=$1; shift
  local -a opts=("$@")
  local n=${#opts[@]} sel=0 key rest i choice
  (( n )) || { MENU_RESULT=-1; return 1; }

  if [[ ! -t 0 || ! -t 1 ]]; then
    ui_title "$title"
    for ((i=0; i<n; i++)); do printf '  %d) %s\n' "$((i+1))" "${opts[i]}"; done
    while true; do
      printf 'Seçim [1-%d]: ' "$n" >&2
      read -r choice || return 1
      if [[ $choice =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= n )); then
        MENU_RESULT=$((choice-1)); return 0
      fi
      warn "Geçersiz seçim."
    done
  fi

  printf '\033[?25l'
  while true; do
    printf '\033[H\033[2J'
    ui_title "$title"
    for ((i=0; i<n; i++)); do
      if (( i == sel )); then
        printf '  %s> %s%s\n' "$C_CYAN" "${opts[i]}" "$C_RESET"
      else
        printf '    %s\n' "${opts[i]}"
      fi
    done
    printf '\n%s  ok tuslari veya j/k, Enter: sec, q: iptal%s\n' "$C_DIM" "$C_RESET"
    IFS= read -rsn1 key || { printf '\033[?25h'; return 1; }
    case $key in
      $'\e')
        IFS= read -rsn2 -t 0.05 rest || rest=""
        case $rest in
          '[A') sel=$((sel-1)) ;;
          '[B') sel=$((sel+1)) ;;
        esac
        ;;
      k|K) sel=$((sel-1)) ;;
      j|J) sel=$((sel+1)) ;;
      q|Q) printf '\033[?25h'; return 1 ;;
      ''|$'\n') break ;;
      *)
        if [[ $key =~ ^[0-9]$ ]]; then
          choice=$((key-1))
          if (( choice >= 0 && choice < n )); then
            sel=$choice; break
          fi
        fi
        ;;
    esac
    (( sel < 0 )) && sel=$((n-1))
    (( sel >= n )) && sel=0
  done
  printf '\033[?25h'
  MENU_RESULT=$sel
  return 0
}

ui_pause() {
  [[ -t 0 ]] || return 0
  printf '\n%sDevam etmek için Enter...%s' "$C_DIM" "$C_RESET"
  read -r _ || true
}

ui_confirm() { confirm "$@"; }

ui_input() {
  local prompt=$1 default=${2:-} ans
  if [[ -n $default ]]; then
    printf '%s [%s]: ' "$prompt" "$default" >&2
  else
    printf '%s: ' "$prompt" >&2
  fi
  read -r ans || ans=""
  printf '%s' "${ans:-$default}"
}