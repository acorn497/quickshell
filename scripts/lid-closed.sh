#!/usr/bin/env bash
# Run by Hyprland when the lid closes, next to the quickshell:lid-close global.
#
# Locks through the broker, so a dead or hung shell cannot leave a closed lid
# unlocked. Suspending is logind's job (HandleLidSwitch) and turning the
# display off is the shell's; this only makes sure the session is locked.

set -u

here="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
config="$(dirname "$here")"

# Quickshell keys its state directory by the md5 of the root file's path.
shell_id="$(printf '%s' "$config/shell.qml" | md5sum | cut -d' ' -f1)"
settings="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/by-shell/$shell_id/settings.json"

# "none" is the only setting that means "do not lock". A settings file that
# cannot be read locks.
action="$(jq -r '.lidCloseAction // empty' "$settings" 2>/dev/null)"
[[ "$action" == "none" ]] && exit 0

exec "$here/session-lock.sh" lid
