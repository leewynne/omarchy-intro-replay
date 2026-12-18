#!/bin/bash

# Play the current background's theme intro once, the way Omarchy does at login
# and on a background switch. Does nothing when the background has no intro,
# when it is itself a video, or when intros or animations are turned off.
#
# When animations are off and an intro would otherwise have played, it offers
# to turn them on, once per login, with a notification button. It never changes
# the setting by itself: the same toggle also controls blur and shadows, which
# people switch off on slow GPUs.
#
#   replay-intro.sh                       replay the intro (what the plugin runs)
#   replay-intro.sh --enable-animations   the button: turn animations on, then replay

set -uo pipefail

state="$HOME/.local/state/omarchy"
script="$(realpath "$0")"
offer_marker="${XDG_RUNTIME_DIR:-/tmp}/leewynne.intro-replay.animations-offered"

animations_off() {
  if command -v omarchy-hyprland-animations-off >/dev/null 2>&1; then
    omarchy-hyprland-animations-off
    return
  fi
  [[ $(hyprctl -j getoption animations:enabled 2>/dev/null | jq -r '.bool' 2>/dev/null) == "false" ]]
}

intros_off() {
  [[ -f $state/toggles/background-intros-off ]]
}

# The intro paired with the current background, ignoring the toggles.
find_intro() {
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

resolve_intro() {
  # Omarchy's own resolver applies its rules (intros toggle, animations,
  # stills only). It is a hidden command, so fall back to the same rules if a
  # future release renames it.
  if command -v omarchy-theme-bg-boot-intro >/dev/null 2>&1; then
    omarchy-theme-bg-boot-intro --resolve-enabled 2>/dev/null
    return
  fi

  intros_off && return
  animations_off && return
  find_intro
}

# Ask once per login, and only when animations are the one thing in the way.
offer_animations() {
  [[ -e $offer_marker ]] && return
  intros_off && return
  animations_off || return
  [[ -n $(find_intro) ]] || return
  command -v omarchy-notification-send >/dev/null 2>&1 || return

  : >"$offer_marker"
  omarchy-notification-send -g 󰗘 \
    "Intro Replay needs animations" \
    "Your theme has an intro to replay, but Omarchy animations are off. Turning them on also brings back blur and shadows." \
    --action "Turn on animations" bash "$script" --enable-animations
}

if [[ ${1:-} == "--enable-animations" ]]; then
  if command -v omarchy-toggle-animations >/dev/null 2>&1; then
    omarchy-toggle-animations on
  else
    omarchy toggle animations on
  fi
  # Give Hyprland a moment to apply the reload before resolving again.
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    animations_off || break
    sleep 0.2
  done
fi

intro=$(resolve_intro | head -n 1)
# An absolute path, so owe cannot read it as an option.
if [[ ! ($intro == /* && -f $intro) ]]; then
  offer_animations
  exit 0
fi
command -v owe >/dev/null 2>&1 || exit 0

exec owe intro "$intro"
