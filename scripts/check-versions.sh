#!/usr/bin/env bash
# Run by quickshell.service before the shell starts (ExecStartPre).
#
# The lock path leans on behaviour that is not part of any stable interface:
# Quickshell restoring a held lock across a reload, Hyprland's lock-restore
# and lock-notify semantics, hypridle's inhibit_sleep modes. A package upgrade
# can change any of it silently, so a version that differs from the verified
# one is reported. It never blocks the start.
#
# Usage: check-versions.sh [expected-versions file]

set -u

here="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
expected="${1:-$here/expected-versions}"

changed=()
while read -r name want; do
    [[ -z "$name" || "$name" == \#* ]] && continue
    have="$(pacman -Q "$name" 2>/dev/null | cut -d' ' -f2)"
    # Epoch and pkgrel are packaging, not upstream behaviour.
    have="${have#*:}"
    have="${have%-*}"
    [[ "$have" == "$want" ]] || changed+=("$name $want -> ${have:-not installed}")
done < "$expected"

(( ${#changed[@]} )) || exit 0

list="$(printf '%s, ' "${changed[@]}")"
message="Lock path not verified for: ${list%, }. Re-run the lock checks in CLAUDE.md."
logger -t quickshell-versions -- "$message" 2>/dev/null || true
# Compositor notification: the shell is not up yet.
hyprctl notify 0 15000 0 "$message" >/dev/null 2>&1 || true
exit 0
