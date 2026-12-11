#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# DWR Launcher - pure bash / ANSI interface

ui_clear() { [[ -t 1 ]] && printf '\033[H\033[2J'; }
ui_hr() { printf '%s\n' "${C_DIM}------------------------------------------------------------${C_RESET}"; }

ui_banner() {
  local cols left right pad
  printf '%s\n' "${C_MAG}${C_BOLD}"
  printf '%s\n' "  ╔╦╗╦ ╦╦═╗   ╦  ╔═╗╦ ╦╔╗╔╔═╗╦ ╦╔═╗╦═╗"
  printf '%s\n' "   ║║║║║╠╦╝   ║  ╠═╣║ ║║║║║  ╠═╣║╣ ╠╦╝"
  printf '%s\n' "  ═╩╝╚╩╝╩╚═   ╩═╝╩ ╩╚═╝╝╚╝╚═╝╩ ╩╚═╝╩╚═${C_RESET}"
  printf '%s\n' "${C_DIM}  Hyprland dots installer + hybrid GPU helper${C_RESET}"
  cols=$(tput cols 2>/dev/null || echo 80)
  [[ $cols =~ ^[0-9]+$ ]] || cols=80
  left="Arch • Arch-based distros"
  right="|  v$APP_VERSION"
  pad=$(( cols - 2 - ${#left} - ${#right} - 2 ))
  if (( cols >= 50 && pad > 1 )); then
    printf '%s\n' "${C_DIM}  ${left}$(printf '%*s' "$pad" '')${right}${C_RESET}"
  else
    printf '%s\n' "${C_DIM}  ${left}    |    v$APP_VERSION${C_RESET}"
  fi
  printf '\n'
}

ui_header() {
  ui_clear
  ui_banner
}

ui_title() { printf '%s\n\n' "${C_CYAN}${C_BOLD}$*${C_RESET}"; }

# Wrap a paragraph to the terminal width and indent each line.
# Usage: _wrap <text> [indent] [max_width]
_wrap() {
  local text=$1 indent=${2:-"    "} width=${3:-76} cols
  [[ -n $text ]] || return 0
  if [[ -t 1 ]] && have tput; then
    cols=$(tput cols 2>/dev/null || echo 0)
    if [[ $cols =~ ^[0-9]+$ ]] && (( cols > 24 && cols - 4 < width )); then
      width=$((cols - 4))
    fi
  fi
  printf '%s' "$text" | fold -s -w "$width" | sed "s/^/${indent}/"
}

ui_info()   { info "$*"; }
ui_warn()   { warn "$*"; }
ui_ok()     { ok "$*"; }
ui_err()    { err "$*"; }

# Draw the menu in place, without clearing the rest of the screen.
_ui_menu_draw() {
  local title=$1 sel=$2
  shift 2
  local -a opts=("$@")
  local n=${#opts[@]} i
  ui_title "$title"
  ui_hr
  printf '\n'
  for ((i=0; i<n; i++)); do
    if (( i == sel )); then
      printf '  %s▶%s %s%d)%s %s%s%s\n' \
        "$C_CYAN" "$C_RESET" "$C_CYAN" "$((i+1))" "$C_RESET" "$C_BOLD" "${opts[i]}" "$C_RESET"
    else
      printf '    %s%d)%s %s\n' "$C_DIM" "$((i+1))" "$C_RESET" "${opts[i]}"
    fi
  done
  printf '\n%s  ↑/↓ or j/k • Enter: select • 1-9: quick select • q: cancel%s\n' "$C_DIM" "$C_RESET"
}

# ui_menu <title> <option...> -> MENU_RESULT index
# The menu is anchored at the current cursor position; anything already on
# screen above it (header, status, banner) is preserved.
ui_menu() {
  local title=$1; shift
  local -a opts=("$@")
  local n=${#opts[@]} sel=0 key rest i choice
  (( n )) || { MENU_RESULT=-1; return 1; }

  if [[ ! -t 0 || ! -t 1 ]]; then
    ui_title "$title"
    for ((i=0; i<n; i++)); do printf '  %d) %s\n' "$((i+1))" "${opts[i]}"; done
    while true; do
      printf 'Select [1-%d]: ' "$n" >&2
      read -r choice || return 1
      if [[ $choice =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= n )); then
        MENU_RESULT=$((choice-1)); return 0
      fi
      warn "Invalid selection."
    done
  fi

  local menu_lines=$((n + 6))
  printf '\033[?25l'
  _ui_menu_draw "$title" "$sel" "${opts[@]}"
  while true; do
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
    printf '\033[%dA' "$menu_lines"
    printf '\033[J'
    _ui_menu_draw "$title" "$sel" "${opts[@]}"
  done
  printf '\033[?25h'
  MENU_RESULT=$sel
  return 0
}

# ui_multiselect <title> <option...>
# Selected indexes are returned in the MULTI_RESULT array.
ui_multiselect() {
  local title=$1; shift
  local -a opts=("$@")
  local -a selected=()
  local n=${#opts[@]} sel=0 key rest i choice any
  (( n )) || { MULTI_RESULT=(); return 1; }
  for ((i=0; i<n; i++)); do selected[i]=0; done

  if [[ ! -t 0 || ! -t 1 ]]; then
    ui_title "$title"
    for ((i=0; i<n; i++)); do printf '  %d) %s\n' "$((i+1))" "${opts[i]}"; done
    printf 'Enter numbers separated by spaces (empty = none): ' >&2
    read -r choice || return 1
    MULTI_RESULT=()
    for i in $choice; do
      if [[ $i =~ ^[0-9]+$ ]] && (( i >= 1 && i <= n )); then
        MULTI_RESULT+=("$((i-1))")
      fi
    done
    return 0
  fi

  printf '\033[?25l'
  while true; do
    ui_clear
    ui_title "$title"
    ui_hr
    printf '\n'
    for ((i=0; i<n; i++)); do
      local mark=" "
      (( selected[i] )) && mark="x"
      if (( i == sel )); then
        printf '  %s▶%s [%s] %s%s%s\n' "$C_CYAN" "$C_RESET" "$mark" "$C_BOLD" "${opts[i]}" "$C_RESET"
      else
        printf '    [%s] %s\n' "$mark" "${opts[i]}"
      fi
    done
    printf '\n%s  ↑/↓ or j/k • Space: toggle • Enter: confirm • a: all/none • q: cancel%s\n' "$C_DIM" "$C_RESET"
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
      ' ') selected[sel]=$((1-selected[sel])) ;;
      a|A)
        any=0
        for ((i=0; i<n; i++)); do (( selected[i] )) || any=1; done
        for ((i=0; i<n; i++)); do selected[i]=$any; done
        ;;
      ''|$'\n') break ;;
      q|Q) printf '\033[?25h'; return 1 ;;
      *)
        if [[ $key =~ ^[1-9]$ ]]; then
          choice=$((key-1))
          if (( choice < n )); then sel=$choice; selected[sel]=$((1-selected[sel])); fi
        fi
        ;;
    esac
    (( sel < 0 )) && sel=$((n-1))
    (( sel >= n )) && sel=0
  done
  printf '\033[?25h'
  MULTI_RESULT=()
  for ((i=0; i<n; i++)); do (( selected[i] )) && MULTI_RESULT+=("$i"); done
  return 0
}

ui_pause() {
  [[ -t 0 ]] || return 0
  printf '\n%sPress Enter to continue...%s' "$C_DIM" "$C_RESET"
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