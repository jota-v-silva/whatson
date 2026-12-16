#!/bin/bash
# Install whatson: dependencies, the command, the watcher service and the
# Omarchy bar widget. Safe to re-run (e.g. after editing plugin/).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
plugin_id=jota-silva.whatson
plugins=$HOME/.config/omarchy/plugins
units=$HOME/.config/systemd/user

omarchy pkg add songrec jq libpulse libnotify   # parec/pactl: libpulse, notify-send: libnotify

mkdir -p "$HOME/.local/bin"
ln -sfn "$here/whatson" "$HOME/.local/bin/whatson"

# Automatic detection while cliamp plays.
mkdir -p "$units"
cp "$here/systemd/whatson-watch.service" "$units/"
systemctl --user daemon-reload
systemctl --user enable whatson-watch.service
systemctl --user restart whatson-watch.service   # picks up an edited script

# Shell plugins can't be symlinks, so copy.
mkdir -p "$plugins"
rm -rf "${plugins:?}/$plugin_id"
cp -r "$here/plugin" "$plugins/$plugin_id"
omarchy plugin validate "$plugins/$plugin_id"

shell_json=$HOME/.config/omarchy/shell.json
if ! jq -e --arg id "$plugin_id" '[.. | objects | select(.id? == $id)] | length > 0' "$shell_json" >/dev/null; then
  cp "$shell_json" "$shell_json.bak.$(date +%s)"
  omarchy bar put "$plugin_id" --section centerEnd
fi

# The shell caches plugin QML by file name, so a changed widget only shows
# after a restart (the bar redraws for a moment).
omarchy restart shell

echo "Installed. Optional keybind: see README."
