#!/usr/bin/env bash

set -euo pipefail

size="${1:-}"
if [[ ! "$size" =~ ^[0-9]+$ ]] || (( size < 16 || size > 48 || size % 2 != 0 )); then
    echo "cursor size must be an even number from 16 to 48" >&2
    exit 2
fi

hypr_env="$HOME/.config/hypr/configuration/environment.lua"
gtk3="$HOME/.config/gtk-3.0/settings.ini"
gtk4="$HOME/.config/gtk-4.0/settings.ini"
xsettings="$HOME/.config/xsettingsd/xsettingsd.conf"

if [[ -f "$hypr_env" ]]; then
    sed -i -E 's/(hl\.env\("XCURSOR_SIZE", ")[0-9]+("\))/\1'"$size"'\2/' "$hypr_env"
    sed -i -E 's/(hl\.env\("HYPRCURSOR_SIZE", ")[0-9]+("\))/\1'"$size"'\2/' "$hypr_env"
fi

for gtk_settings in "$gtk3" "$gtk4"; do
    if [[ -f "$gtk_settings" ]]; then
        sed -i -E 's/^(gtk-cursor-theme-size=).*/\1'"$size"'/' "$gtk_settings"
    fi
done

if [[ -f "$xsettings" ]]; then
    sed -i -E 's/^(Gtk\/CursorThemeSize ).*/\1'"$size"'/' "$xsettings"
fi

theme="Bibata-Modern-Classic"
if [[ -f "$gtk3" ]]; then
    configured_theme="$(sed -n 's/^gtk-cursor-theme-name=//p' "$gtk3" | head -n 1)"
    if [[ "$configured_theme" =~ ^[A-Za-z0-9._+-]+$ ]]; then
        theme="$configured_theme"
    fi
fi

hyprctl setcursor "$theme" "$size" >/dev/null
gsettings set org.gnome.desktop.interface cursor-theme "$theme" >/dev/null 2>&1 || true
gsettings set org.gnome.desktop.interface cursor-size "$size" >/dev/null 2>&1 || true
