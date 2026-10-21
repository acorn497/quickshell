#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo 'gaia-greeter: plugin rebuild must run as root.' >&2; exit 1; }

source_dir=/usr/share/gaia-greeter/handoff-plugin
if [[ ! -d $source_dir ]]; then
  echo 'gaia-greeter: handoff plugin source is missing; skipping rebuild.' >&2
  exit 0
fi

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
if cp -a "$source_dir"/. "$tmp_dir"/ && make -C "$tmp_dir" all && \
   install -o root -g root -m 0755 "$tmp_dir/gaia-handoff.so" /usr/local/lib/gaia-greeter/gaia-handoff.so; then
  version=$(pacman -Q hyprland 2>/dev/null | awk '{print $2}') || version=
  echo "gaia-greeter: rebuilt gaia-handoff.so for Hyprland ${version:-unknown}"
else
  rm -f /usr/local/lib/gaia-greeter/gaia-handoff.so
  echo 'gaia-greeter: plugin rebuild failed; the login screen will run without the handoff plugin. Run sudo ~/.config/quickshell/greeter/install.sh after fixing.' >&2
fi
