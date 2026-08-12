#!/usr/bin/env bash
set -euo pipefail

target="keyboard-us"

current_input="$(fcitx5-remote -n)"

if [[ "$current_input" == "$target" ]]; then
    printf '%s\n' "unchanged"
    exit 0
fi

# Deactivate first: this resets the engine so a half-composed syllable is
# dropped instead of being committed into whatever gains focus next.
fcitx5-remote -c >/dev/null
fcitx5-remote -s "$target" >/dev/null

if [[ "$(fcitx5-remote -n)" != "$target" ]]; then
    printf '%s\n' "failed"
    exit 1
fi

printf '%s\n' "changed"
