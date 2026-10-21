#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
script_dir=$(dirname "$(readlink -f "$0")")
"$script_dir/switch.sh" sddm
if [[ -n ${SUDO_USER:-} ]]; then
  user=$SUDO_USER; uid=$(id -u "$user"); home_dir=$(getent passwd "$user" | cut -d: -f6)
  runuser -u "$user" -- env XDG_RUNTIME_DIR="/run/user/$uid" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" systemctl --user disable --now gaia-greeter-sync.path gaia-greeter-sync.service 2>/dev/null || true
  rm -f "$home_dir/.config/systemd/user/gaia-greeter-sync.path" "$home_dir/.config/systemd/user/gaia-greeter-sync.service"
  runuser -u "$user" -- env XDG_RUNTIME_DIR="/run/user/$uid" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" systemctl --user daemon-reload 2>/dev/null || true
fi
[[ -f /etc/greetd/config.toml.gaia-orig ]] && cp -f /etc/greetd/config.toml.gaia-orig /etc/greetd/config.toml
if grep -q "gaia-greeter: PAM service" /etc/pam.d/greetd-greeter 2>/dev/null; then rm -f /etc/pam.d/greetd-greeter; fi
[[ -f /etc/pam.d/greetd.gaia-orig ]] && cp -f /etc/pam.d/greetd.gaia-orig /etc/pam.d/greetd
rm -rf /usr/share/gaia-greeter /var/lib/gaia-greeter /var/cache/gaia-greeter
rm -f /usr/local/libexec/gaia-greeter-rebuild-plugin /etc/pacman.d/hooks/gaia-greeter-plugin.hook /usr/local/lib/gaia-greeter/gaia-handoff.so
