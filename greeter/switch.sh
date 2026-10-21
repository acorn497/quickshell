#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
case "${1:-}" in
  greetd)
    load_state=$(systemctl show -p LoadState --value greetd.service 2>/dev/null || true)
    [[ $load_state != not-found && -n $load_state ]] || { echo 'greetd.service does not exist.' >&2; exit 1; }
    [[ -f /usr/share/gaia-greeter/shell.qml ]] || { echo 'Greeter shell is not installed.' >&2; exit 1; }
    if [[ ! -f /etc/greetd/config.toml ]]; then
      echo 'greetd config is missing the Gaia greeter command.' >&2; exit 1
    fi
    if ! grep -Fq 'start-hyprland -- --config /usr/share/gaia-greeter/hyprland-greeter.lua' /etc/greetd/config.toml; then
      echo 'greetd config is missing the Gaia greeter command.' >&2; exit 1
    fi
    systemctl disable sddm.service
    if ! systemctl enable greetd.service; then
      echo 'Enabling greetd failed; re-enabling sddm.' >&2
      systemctl enable sddm.service
      exit 1
    fi
    printf 'sddm: '; systemctl is-enabled sddm.service 2>/dev/null || true
    printf 'greetd: '; systemctl is-enabled greetd.service 2>/dev/null || true
    ;;
  sddm)
    systemctl disable greetd.service
    if ! systemctl enable sddm.service; then
      echo 'Enabling sddm failed; re-enabling greetd.' >&2
      systemctl enable greetd.service
      exit 1
    fi
    ;;
  status)
    printf 'sddm: '; systemctl is-enabled sddm.service 2>/dev/null || true
    printf 'greetd: '; systemctl is-enabled greetd.service 2>/dev/null || true
    ;;
  *) echo "Usage: $0 {greetd|sddm|status}" >&2; exit 2 ;;
esac
cat <<'MSG'
If the login screen fails: Ctrl+Alt+F3, log in, run
`sudo ~/.config/quickshell/greeter/switch.sh sddm`, then `reboot`.
MSG
