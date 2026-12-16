# whatson

Identify the song playing on internet radio (e.g. a station in
[cliamp](https://github.com/bjarneo/cliamp), whose stream sends no titles) and
show it in a notification and in the Omarchy bar.

It records ~12 s of whatever your speakers are playing (`parec` on the default
sink's monitor), asks Shazam via [songrec](https://github.com/marin-m/SongRec),
and shows the artist and title.

```
whatson identify   # record, recognise, notify, remember
whatson status     # JSON for the bar: text, tooltip, class (listening|idle), last, player
whatson history    # notification with the last 10 songs
whatson notifications [on|off|toggle]   # identify's popups; no argument prints the state
```

- Last song: `$XDG_RUNTIME_DIR/whatson/last` (cleared at logout)
- History: `~/.local/share/whatson/history.log` (tab-separated timestamp and song)
- A busy-lock (`flock`) ignores clicks while one identification is running.
- `WHATSON_SECONDS=20 whatson identify` records for longer.

### Turning notifications off

`whatson notifications off` (or middle-click the bar widget) silences
identify's popups: "Listening…", the result and "No match". Songs are still
saved, shown in the widget's tooltip and printed by `whatson identify`.
`whatson history` still notifies, because you asked for it. The setting
persists as the file `~/.config/whatson/notifications-off`.
`WHATSON_NOTIFY=0` or `WHATSON_NOTIFY=1` overrides it for one run, for example
`WHATSON_NOTIFY=0 whatson identify`.

## Bar widget

Current Omarchy's top bar is the Omarchy shell (Quickshell), not Waybar, so the
widget is a shell plugin in `plugin/` (id `jota-silva.whatson`):

- shown only while `cliamp` is running (polls `whatson status` every 5 s)
- left click: `whatson identify`; right click: `whatson history`;
  middle click: turn notifications on/off (the tooltip shows which)
- dims while listening, using the theme's bar colours

## Setup

```bash
git clone <this repo> ~/repos/whatson   # or wherever
~/repos/whatson/install.sh
```

`install.sh` installs `songrec`, `jq`, `libpulse` and `libnotify` if missing
(`omarchy pkg add`, asks for sudo), symlinks `whatson` into `~/.local/bin`,
copies `plugin/` to `~/.config/omarchy/plugins/jota-silva.whatson` (plugins
can't be symlinks: re-run after editing it), backs up
`~/.config/omarchy/shell.json` and puts the widget next to the clock.

Optional keybind (Super+Alt+I), in `~/.config/hypr/bindings.lua`:

```lua
-- whatson: identify the song playing (e.g. radio in cliamp). ~/repos/whatson
o.bind("SUPER + ALT + I", "Identify playing song", "whatson identify")
```

then `hyprctl reload && hyprctl configerrors`.

## Uninstall

```bash
~/repos/whatson/uninstall.sh
```

It takes the widget off the bar (backing up `shell.json`), deletes the plugin
folder, the `~/.local/bin/whatson` link, the runtime state, the
notifications setting (`~/.config/whatson`) and any `whatson`
lines in `bindings.lua` (backed up first). It keeps the history and the
packages; remove those with `rm -r ~/.local/share/whatson` and
`sudo pacman -Rs songrec`.

## Notes

- "No match" is normal during talk, jingles, ads, or tracks Shazam doesn't know.
- It listens to everything on the default output, not only cliamp, so other
  sounds playing at the same time can spoil the match.
- Song titles come from the network: notifications escape markup, and the
  widget strips `<>&` before showing them.
