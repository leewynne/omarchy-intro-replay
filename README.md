# Intro Replay

![Intro Replay: unlock, the intro plays, then back to your wallpaper](preview.png)

An [Omarchy](https://omarchy.org/) shell plugin that replays your theme's intro video when you come back to the desktop: after you **unlock**, and after you **dismiss the screensaver**.

Omarchy themes such as Last Horizon ship an intro clip next to a background (`backgrounds/intros/<name>.mp4` beside `backgrounds/<name>.webp`). Omarchy plays it once per login and when you switch to that background. This plugin adds unlock and screensaver exit to that list. See the upstream request, [omacom/omarchy#17936](https://github.com/omacom/omarchy/discussions/17936).

## Install

```bash
omarchy plugin add https://github.com/leewynne/omarchy-intro-replay --enable
```

It is a background service with no bar widget, so there is nothing to place.

## What it respects

It plays exactly the clip Omarchy itself would, under the same rules:

- **Intros turned off** (`omarchy theme bg intro disable`): nothing plays.
- **Animations turned off** (`omarchy toggle animations off`): nothing plays. The first time this skips an intro after you log in, a notification offers a **Turn on animations** button, which turns them on and plays the intro. The plugin never turns animations on by itself, because the same toggle also controls blur and shadows.
- **A background without an intro**, or a video background: nothing plays.

At most one intro plays per return. Dismissing the screensaver at the lock screen waits for the unlock instead of playing behind the lock.

## How it works

Omarchy keeps the lock screen from third-party plugins, and its lock does not tell logind, so the plugin reads both moments from Hyprland:

- **Screensaver.** The screensaver is a layer surface (`org.omarchy.screensaver`), and Hyprland's event socket announces when it closes.
- **Lock.** A held session lock appears as `LOCK` in each monitor's `solitaryBlockedBy` list, the same signal Omarchy's wallpaper engine (OWE) uses. Once a second the plugin has Quickshell refresh its list of Hyprland's monitors and reads the lock from it. It runs in process and spawns no command; Hyprland answers in about a millisecond.

Playback goes through `replay-intro.sh`, which resolves the clip with Omarchy's own `omarchy-theme-bg-boot-intro --resolve-enabled` and hands it to `owe intro`. If a future release renames that command, the script applies the same rules itself.

## Requirements

Tested on Omarchy 4.6.1 with owe 0.2.20 and Hyprland 0.57.2. It needs the Omarchy shell (Quickshell), `owe`, and a theme whose backgrounds have intros.

## Troubleshooting

The plugin logs to the shell's log:

```bash
grep intro-replay "$(ls -t /run/user/$UID/quickshell/by-pid/*/log.log | head -1)"
```

You should see `watching, session unlocked` at startup, then a `replaying intro after unlock` or `replaying intro after screensaver` line for each return.

If you edit the plugin's files, run `omarchy restart shell` afterwards. A running service plugin is not always replaced on hot reload.

## Remove

```bash
omarchy plugin remove leewynne.intro-replay
```

## License

MIT

The preview image uses frames from the intro of the [Phonk theme](https://github.com/OldJobobo/omarchy-phonk-theme) by OldJobobo, MIT licensed.
