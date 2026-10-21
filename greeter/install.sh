#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo 'Run with sudo: sudo ./install.sh' >&2; exit 1; }
: "${SUDO_USER:?Run via sudo from the target user (SUDO_USER is required)}"
user=$SUDO_USER
uid=$(id -u "$user")
home_dir=$(getent passwd "$user" | cut -d: -f6)
settings=("$home_dir"/.local/state/quickshell/by-shell/*/settings.json)
settings_file=''
for f in "${settings[@]}"; do [[ -f "$f" ]] && { settings_file=$f; break; }; done
[[ -n "$settings_file" ]] || { echo "No settings.json found below $home_dir/.local/state/quickshell/by-shell" >&2; exit 1; }
pacman -Q greetd >/dev/null 2>&1 || { echo 'Install greetd first: sudo pacman -S greetd' >&2; exit 1; }
[[ -f /etc/greetd/config.toml && -f /etc/pam.d/greetd ]] || { echo 'Expected greetd config and PAM files are missing; install greetd first.' >&2; exit 1; }
rm -rf /usr/share/gaia-greeter
install -d -m 0755 /usr/share/gaia-greeter
source_dir=$(cd "$(dirname "$0")" && pwd)
cp -a "$source_dir"/*.qml "$source_dir"/hyprland-greeter.lua "$source_dir"/sync-state.sh "$source_dir"/session.sh \
  "$source_dir"/switch.sh "$source_dir"/uninstall.sh "$source_dir"/README.md "$source_dir"/CONTRACT.md \
  /usr/share/gaia-greeter/
cp -a "$source_dir/assets" "$source_dir/systemd" /usr/share/gaia-greeter/
cp -a "$source_dir/keepbpc" /usr/share/gaia-greeter/
cp -a "$source_dir/handoff-plugin" /usr/share/gaia-greeter/
chown -R root:root /usr/share/gaia-greeter
chmod -R a+rX /usr/share/gaia-greeter
install -d -m 0755 /usr/local/lib/gaia-greeter
if gcc -std=gnu11 -Wall -Wextra -O2 -fPIC -shared -o /usr/local/lib/gaia-greeter/libkeepbpc.so \
  "$source_dir/keepbpc/keepbpc.c" $(pkg-config --cflags libdrm) -ldl; then
  chown root:root /usr/local/lib/gaia-greeter/libkeepbpc.so
  chmod 0755 /usr/local/lib/gaia-greeter/libkeepbpc.so
else
  echo 'Warning: failed to build keepbpc shim; continuing without it.' >&2
  rm -f /usr/local/lib/gaia-greeter/libkeepbpc.so
fi
if make -C "$source_dir/handoff-plugin" clean all; then
  install -o root -g root -m 0755 "$source_dir/handoff-plugin/gaia-handoff.so" /usr/local/lib/gaia-greeter/gaia-handoff.so
  make -C "$source_dir/handoff-plugin" clean >/dev/null
else
  make -C "$source_dir/handoff-plugin" clean >/dev/null 2>&1 || true
  echo 'Warning: failed to build gaia-handoff plugin; continuing without it.' >&2
  rm -f /usr/local/lib/gaia-greeter/gaia-handoff.so
fi
install -Dm755 "$source_dir/rebuild-plugin.sh" /usr/local/libexec/gaia-greeter-rebuild-plugin
install -Dm644 "$source_dir/pacman/gaia-greeter-plugin.hook" /etc/pacman.d/hooks/gaia-greeter-plugin.hook
if [[ -f /usr/share/plymouth/themes/gaia/logo.png ]] && \
   magick -size 1920x1080 xc:'#000000' /usr/share/plymouth/themes/gaia/logo.png -geometry +912+492 -composite PNG24:/usr/share/gaia-greeter/handoff-wall.png; then
  chown root:root /usr/share/gaia-greeter/handoff-wall.png
  chmod 0644 /usr/share/gaia-greeter/handoff-wall.png
else
  echo 'Warning: failed to render handoff wallpaper (missing Plymouth logo or ImageMagick); continuing without it.' >&2
  rm -f /usr/share/gaia-greeter/handoff-wall.png
fi
install -d -o "$user" -g "$(id -gn "$user")" -m 0755 /var/lib/gaia-greeter
# The greeter user's home is "/" (not writable): give Hyprland/Quickshell their own XDG dirs.
for d in cache state data config; do install -d -o greeter -g greeter -m 0700 "/var/cache/gaia-greeter/$d"; done
chown greeter:greeter /var/cache/gaia-greeter
chmod 0700 /var/cache/gaia-greeter
cp -n /etc/greetd/config.toml /etc/greetd/config.toml.gaia-orig || true
cat > /etc/greetd/config.toml <<'TOML'
[terminal]
vt = 1

[default_session]
command = "env LD_PRELOAD=/usr/local/lib/gaia-greeter/libkeepbpc.so XDG_CACHE_HOME=/var/cache/gaia-greeter/cache XDG_STATE_HOME=/var/cache/gaia-greeter/state XDG_DATA_HOME=/var/cache/gaia-greeter/data XDG_CONFIG_HOME=/var/cache/gaia-greeter/config start-hyprland -- --config /usr/share/gaia-greeter/hyprland-greeter.lua >/var/cache/gaia-greeter/hyprland.log 2>&1"
user = "greeter"
TOML
cp -n /etc/pam.d/greetd /etc/pam.d/greetd.gaia-orig || true
python3 - <<'PY'
p='/etc/pam.d/greetd'
s=open(p).read().splitlines()
def norm(line):
    return ' '.join(line.split())
for line, field in [('-auth optional pam_gnome_keyring.so', 'auth'), ('-auth optional pam_kwallet5.so', 'auth'), ('-session optional pam_gnome_keyring.so auto_start', 'session'), ('-session optional pam_kwallet5.so auto_start', 'session')]:
    if any(norm(x) == norm(line) for x in s):
        continue
    indexes = [i for i, x in enumerate(s) if x.split() and x.split()[0] == field]
    if indexes:
        s.insert(indexes[-1] + 1, line)
open(p,'w').write('\n'.join(s)+'\n')
PY
if [[ ! -f /etc/pam.d/greetd-greeter ]]; then
  { echo '#%PAM-1.0'; echo '# gaia-greeter: PAM service of the greeter user itself (no keyring modules).'
    grep -v '^#%PAM' /etc/pam.d/greetd.gaia-orig; } > /etc/pam.d/greetd-greeter
  chmod 0644 /etc/pam.d/greetd-greeter
fi
user_units="$home_dir/.config/systemd/user"
install -d -o "$user" -g "$(id -gn "$user")" -m 0755 "$user_units"
sed "s|@SETTINGS@|$settings_file|g" /usr/share/gaia-greeter/systemd/gaia-greeter-sync.path > "$user_units/gaia-greeter-sync.path"
cp /usr/share/gaia-greeter/systemd/gaia-greeter-sync.service "$user_units/"
chown "$user:$(id -gn "$user")" "$user_units/gaia-greeter-sync.path" "$user_units/gaia-greeter-sync.service"
runuser -u "$user" -- env XDG_RUNTIME_DIR="/run/user/$uid" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" systemctl --user daemon-reload
runuser -u "$user" -- env XDG_RUNTIME_DIR="/run/user/$uid" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" systemctl --user reset-failed gaia-greeter-sync.service gaia-greeter-sync.path 2>/dev/null || true
runuser -u "$user" -- env XDG_RUNTIME_DIR="/run/user/$uid" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" systemctl --user enable --now gaia-greeter-sync.service gaia-greeter-sync.path
runuser -u "$user" -- env HOME="$home_dir" USER="$user" /usr/share/gaia-greeter/sync-state.sh
printf '\nHyprland config verification (greeter user):\n'
runuser -u greeter -- Hyprland --verify-config --config /usr/share/gaia-greeter/hyprland-greeter.lua
printf '\nNext: sudo ./switch.sh greetd\n'
