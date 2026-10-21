#!/usr/bin/env bash
set -euo pipefail

state_dir=${GAIA_GREETER_STATE_DIR:-/var/lib/gaia-greeter}
if [[ ! -d "$state_dir" ]]; then
    printf 'gaia-greeter: state directory %s is absent; skipping sync\n' "$state_dir" >&2
    exit 0
fi

user=${USER:-$(id -un)}
home_dir=${HOME:-$(getent passwd "$user" | cut -d: -f6)}
settings_file=
shopt -s nullglob
settings=("$home_dir"/.local/state/quickshell/by-shell/*/settings.json)
shopt -u nullglob
if ((${#settings[@]})); then settings_file=${settings[0]}; fi

accent='#8FEA63'
source_path=''
source_mtime=''
if [[ -n "$settings_file" && -r "$settings_file" ]]; then
    enabled=$(jq -r '.dynamicAccentEnabled == true' "$settings_file" 2>/dev/null || printf false)
    candidate=$(jq -r '.dynamicAccentColor // empty' "$settings_file" 2>/dev/null || true)
    if [[ "$enabled" == true && "$candidate" =~ ^#[[:xdigit:]]{6}$ ]]; then accent=${candidate,,}; fi
    source_path=$(jq -r '.lastWallpaperPath // empty' "$settings_file" 2>/dev/null || true)
fi

wallpaper=''
if [[ -n "$source_path" && -f "$source_path" ]]; then
    wallpaper='wallpaper.jpg'
    source_mtime=$(stat -c %Y -- "$source_path")
    previous_source=$(jq -r '.source // empty' "$state_dir/state.json" 2>/dev/null || true)
    previous_mtime=$(jq -r '.sourceMtime // empty' "$state_dir/state.json" 2>/dev/null || true)
    if [[ "$source_path" != "$previous_source" || "$source_mtime" != "$previous_mtime" || ! -s "$state_dir/$wallpaper" ]]; then
        magick "$source_path" -resize '1920x1080^' -gravity center -extent 1920x1080 -quality 85 "$state_dir/$wallpaper"
    fi
else
    source_path=''
    source_mtime=''
fi

updated=$(date +%s)
tmp=$(mktemp "$state_dir/.state.json.XXXXXX")
trap 'rm -f "$tmp"' EXIT
jq -n --arg user "$user" --arg accent "$accent" --arg wallpaper "$wallpaper" \
    --arg source "$source_path" --arg sourceMtime "$source_mtime" --argjson updated "$updated" \
    '{user:$user,accent:$accent,wallpaper:$wallpaper,source:$source,updated:$updated,sourceMtime:$sourceMtime}' > "$tmp"
chmod 0644 "$tmp"
mv -f -- "$tmp" "$state_dir/state.json"
trap - EXIT
