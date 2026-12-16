#!/bin/bash
# Install whatson: dependencies, the command, and the Omarchy bar widget.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
plugin_id=jota-silva.whatson
plugins=$HOME/.config/omarchy/plugins

omarchy pkg add songrec jq libpulse libnotify   # parec is in libpulse, notify-send in libnotify

mkdir -p "$HOME/.local/bin"
ln -sfn "$here/whatson" "$HOME/.local/bin/whatson"

# Shell plugins can't be symlinks, so copy (re-run after editing plugin/).
mkdir -p "$plugins"
rm -rf "${plugins:?}/$plugin_id"
cp -r "$here/plugin" "$plugins/$plugin_id"
omarchy plugin validate "$plugins/$plugin_id"

cp ~/.config/omarchy/shell.json ~/.config/omarchy/shell.json.bak.$(date +%s)
omarchy bar put "$plugin_id" --section centerEnd

echo "Installed. Optional keybind: see README."
