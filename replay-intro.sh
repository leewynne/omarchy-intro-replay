#!/bin/bash

# Play the current background's theme intro once, the way Omarchy does at login
# and on a background switch. Does nothing when the background has no intro,
# when it is itself a video, or when intros or animations are turned off.

set -uo pipefail

resolve_intro() {
  # Omarchy's own resolver applies its rules (intros toggle, animations,
  # stills only). It is a hidden command, so fall back to the same rules if a
  # future release renames it.
  if command -v omarchy-theme-bg-boot-intro >/dev/null 2>&1; then
    omarchy-theme-bg-boot-intro --resolve-enabled 2>/dev/null
    return
  fi

  local state="$HOME/.local/state/omarchy"
  [[ -f $state/toggles/background-intros-off ]] && return
  [[ $(hyprctl -j getoption animations:enabled 2>/dev/null | jq -r '.bool' 2>/dev/null) == "false" ]] && return

  local background stem extension
  background=$(readlink -f "$state/current/background" 2>/dev/null) || return
  case ${background,,} in
  *.jpg | *.jpeg | *.png | *.bmp | *.webp) ;;
  *) return ;;
  esac
  stem=${background##*/}
  stem=${stem%.*}
  for extension in mp4 m4v mov webm mkv avi; do
    if [[ -f ${background%/*}/intros/$stem.$extension ]]; then
      printf '%s\n' "${background%/*}/intros/$stem.$extension"
      return
    fi
  done
}

intro=$(resolve_intro | head -n 1)
# An absolute path, so owe cannot read it as an option.
[[ $intro == /* && -f $intro ]] || exit 0
command -v owe >/dev/null 2>&1 || exit 0

exec owe intro "$intro"
