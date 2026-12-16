#!/bin/bash
# Remove whatson's command, watcher service, bar widget and keybind. Leaves
# the packages and the history (~/.local/share/whatson) in place.
set -euo pipefail
plugin_id=jota-silva.whatson
shell_json=$HOME/.config/omarchy/shell.json
unit=$HOME/.config/systemd/user/whatson-watch.service

if [[ -f $unit ]]; then
  systemctl --user disable --now whatson-watch.service || true
  rm -f "$unit"
  systemctl --user daemon-reload
fi

if jq -e --arg id "$plugin_id" '[.. | objects | select(.id? == $id)] | length > 0' "$shell_json" >/dev/null; then
  cp "$shell_json" "$shell_json.bak.$(date +%s)"
  tmp=$(mktemp)
  jq --arg id "$plugin_id" '.bar.layout |= map_values(if type == "array" then map(select(.id? != $id)) else . end)' \
    "$shell_json" >"$tmp" && mv "$tmp" "$shell_json"
fi

rm -rf "$HOME/.config/omarchy/plugins/$plugin_id"
[[ -L $HOME/.local/bin/whatson ]] && rm "$HOME/.local/bin/whatson"
rm -rf "${XDG_RUNTIME_DIR:-/run/user/$UID}/whatson" "${XDG_CONFIG_HOME:-$HOME/.config}/whatson"

bindings=$HOME/.config/hypr/bindings.lua
if grep -q 'whatson' "$bindings" 2>/dev/null; then
  cp "$bindings" "$bindings.bak.$(date +%s)"
  sed -i '/whatson/d' "$bindings"
  hyprctl reload >/dev/null && hyprctl configerrors
fi

echo "Uninstalled. History kept in ~/.local/share/whatson; remove it with: rm -r ~/.local/share/whatson"
echo "Packages kept; remove with: sudo pacman -Rs songrec"
