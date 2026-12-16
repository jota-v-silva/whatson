# whatson

Identify the song playing on internet radio in
[cliamp](https://github.com/bjarneo/cliamp), for stations whose stream sends
no song titles, and show it in the [Omarchy](https://omarchy.org) bar.

![The whatson card open below its bar icon: the current song with an equalizer, copy and identify buttons, the last three songs played, a Show history button, and switches for Automatic detection and Notifications](docs/widget.png)

While cliamp plays, a small background service records ~12 s of cliamp's
own audio about every 30 s and asks Shazam via
[songrec](https://github.com/marin-m/SongRec). When the answer is a different
song, it becomes "now playing" and goes in the history. Talk, jingles and ads
get no match from Shazam and are ignored: the current song stays until the
next song is recognised.

## The bar widget

A music icon next to the clock, shown while cliamp is running. It works like
the world clock:

- **hover**: the song playing now (or the last one heard)
- **left click**: a card with the current song, the last three played, and
  **Show history** for the last 20 (H does the same, Esc closes)
- **right click**, or ▶ in the card: identify right now
- **copy** (beside ▶ for the current song, or in place of the time when you
  hover over a song in the list; C copies the current one): puts
  "Artist - Title" on the clipboard, ready to paste into Spotify's search
- **middle click**, or the Notifications switch in the card: turn
  notifications on or off
- **Automatic detection** switch in the card: pause identifying, for example
  during a call or a film. The widget stays; nothing is recorded or sent to
  Shazam until you turn it back on, and right click or ▶ still identifies on
  demand. A sample being recorded when you switch it off is thrown away.

The icon dims while a manual identify is listening. The small equalizer
beside the song moves while a song is playing. It stops as soon as cliamp is
paused or stopped (read from cliamp's MPRIS status), when automatic detection is
paused, after two samples in a row without a match (about a minute of talk,
jingles or ads), or when the song hasn't been heard for 5 minutes.

## Commands

```
whatson watch      # what the service runs: identify continuously while cliamp plays
whatson identify   # identify what's playing right now, once
whatson status     # the widget's state as JSON
whatson history [N]                     # last N different songs (default 20)
whatson detection [on|off|toggle]       # pause or resume automatic detection
whatson notifications [on|off|toggle]   # song-change popups; no argument prints the state
```

- History: `~/.local/share/whatson/history.tsv`, one line per song (last
  played, artist, title, times heard). A song that comes back moves to the
  top with its count raised; case, "(Remastered)", "- Radio Edit" and "feat."
  don't make a new entry.
- State: `$XDG_RUNTIME_DIR/whatson/` (cleared at logout).
- Service: `systemctl --user status whatson-watch`,
  `journalctl --user -u whatson-watch` (logs each new song).
- Tuning, via environment variables on the service (`systemctl --user edit
  whatson-watch`): `WHATSON_SECONDS` (sample length, 12),
  `WHATSON_INTERVAL` (pause between samples, 18), `WHATSON_FRESH_SECONDS`
  (how long a song counts as "now", 300), `WHATSON_MISSES` (samples without a
  match before the equalizer stops, 2).

### Notifications

A new song pops up a notification by default. Use the switch in the card,
middle-click the widget, or run
`whatson notifications off` to silence them. Songs are still recorded and
shown in the widget. The setting is kept in `~/.config/whatson/notifications-off`,
and `WHATSON_NOTIFY=0` or `WHATSON_NOTIFY=1` overrides it for one run.

## Setup

```bash
git clone https://github.com/jota-v-silva/whatson.git ~/repos/whatson   # or wherever
~/repos/whatson/install.sh
```

`install.sh`:

1. installs `songrec`, `jq`, `libpulse` and `libnotify` if missing (asks for sudo)
2. symlinks `whatson` into `~/.local/bin`
3. installs and starts `whatson-watch.service` (systemd user unit)
4. copies `plugin/` to `~/.config/omarchy/plugins/jota-silva.whatson`
   (plugins can't be symlinks)
5. puts the widget next to the clock if it isn't on the bar, backing up
   `~/.config/omarchy/shell.json` first
6. restarts the Omarchy shell, which caches plugin files and won't show an
   edited widget otherwise

Re-run it after editing `plugin/` or `whatson`.

Optional keybind (Super+Alt+I identifies now), in `~/.config/hypr/bindings.lua`:

```lua
-- whatson: identify the song playing (e.g. radio in cliamp). ~/repos/whatson
o.bind("SUPER + ALT + I", "Identify playing song", "whatson identify")
```

then `hyprctl reload && hyprctl configerrors`.

## Uninstall

```bash
~/repos/whatson/uninstall.sh
```

It stops and removes the service, takes the widget off the bar (backing up
`shell.json`), deletes the plugin folder, the `~/.local/bin/whatson` link,
the runtime state, the notifications and detection settings and any `whatson` lines in
`bindings.lua` (backed up first). It keeps the history and the packages;
remove those with `rm -r ~/.local/share/whatson` and `sudo pacman -Rs songrec`.

## Notes

- It records only cliamp's audio stream, so other sounds don't get in the
  way. If cliamp's stream can't be found it falls back to everything on the
  default output.
- It pauses while cliamp is closed, stopped or paused, and doesn't contact
  Shazam then. Paused is read from cliamp's MPRIS status: its audio stream
  stays open while paused, so the stream alone can't tell. While playing it sends about two requests a minute.
- Speech is filtered by Shazam not matching it. A DJ talking over the start of
  a song can still be recognised as that song, which is right.
