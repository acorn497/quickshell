#!/usr/bin/env bash

set -euo pipefail

readonly CONFIG_DIR="$HOME/.config/hypr/configuration"
readonly CATALOG="$CONFIG_DIR/keybindings-catalog.json"
readonly USER_JSON="$CONFIG_DIR/keybindings-user.json"
readonly USER_LUA="$CONFIG_DIR/keybindings-user.lua"

fail() {
    jq -nc --arg message "$1" '{ok:false, message:$message}'
    exit 1
}

ensure_files() {
    [[ -r "$CATALOG" ]] || fail "Keybinding catalog is missing."
    if [[ ! -f "$USER_JSON" ]]; then
        printf '{}\n' >"$USER_JSON"
    fi
}

validate_map() {
    local source="$1"
    jq -e --slurpfile catalog "$CATALOG" '
        type == "object"
        and ((keys | sort) == ($catalog[0] | map(.id) | sort))
        and all(to_entries[];
            (.value | type == "string")
            and (.value | length > 0 and length <= 120)
            and (.value | contains("\r") | not)
            and (.value | contains("\n") | not)
            and (.value | contains("\u0000") | not)
        )
        and ([to_entries[] | .value | gsub("[[:space:]]+"; "") | ascii_upcase]
             | group_by(.) | all(length == 1))
    ' "$source" >/dev/null
}

write_lua_from_json() {
    local source="$1"
    local target="$2"
    {
        printf 'return {\n'
        jq -r 'to_entries | sort_by(.key)[] | "    [" + (.key | @json) + "] = " + (.value | @json) + ","' "$source"
        printf '}\n'
    } >"$target"
    luac -p "$target"
}

reload_hyprland() {
    local output errors
    output="$(hyprctl reload 2>&1)" || return 1
    [[ "$output" == *"ok"* ]] || return 1
    errors="$(hyprctl configerrors 2>&1)" || return 1
    [[ -z "$errors" ]]
}

list_bindings() {
    ensure_files
    jq --slurpfile current "$USER_JSON" '
        map(. + {shortcut: ($current[0][.id] // .default)})
    ' "$CATALOG"
}

save_bindings() {
    local payload="${1:-}"
    local next_json next_lua backup_json backup_lua count
    [[ -n "$payload" ]] || fail "No keybindings were provided."

    next_json="$(mktemp --tmpdir keybindings.XXXXXX.json)"
    next_lua="$(mktemp --tmpdir keybindings.XXXXXX.lua)"
    backup_json="$(mktemp --tmpdir keybindings-backup.XXXXXX.json)"
    backup_lua="$(mktemp --tmpdir keybindings-backup.XXXXXX.lua)"
    trap 'rm -f -- "$next_json" "$next_lua" "$backup_json" "$backup_lua"' RETURN

    printf '%s\n' "$payload" | jq '.' >"$next_json" || fail "The shortcut data is not valid JSON."
    validate_map "$next_json" || fail "Every shortcut must be unique and non-empty."
    write_lua_from_json "$next_json" "$next_lua" || fail "Could not generate the Hyprland key map."

    cp -- "$USER_JSON" "$backup_json"
    cp -- "$USER_LUA" "$backup_lua"
    mv -- "$next_json" "$USER_JSON"
    mv -- "$next_lua" "$USER_LUA"

    if ! reload_hyprland; then
        cp -- "$backup_json" "$USER_JSON"
        cp -- "$backup_lua" "$USER_LUA"
        hyprctl reload >/dev/null 2>&1 || true
        fail "Hyprland rejected the shortcut. Previous bindings were restored."
    fi

    count="$(jq 'length' "$USER_JSON")"
    jq -nc --arg message "Saved $count shortcuts." '{ok:true, message:$message}'
}

reset_bindings() {
    local defaults
    defaults="$(jq 'map({key:.id, value:.default}) | from_entries' "$CATALOG")"
    save_bindings "$defaults"
}

case "${1:-list}" in
    list)
        list_bindings
        ;;
    save)
        ensure_files
        save_bindings "${2:-}"
        ;;
    reset)
        ensure_files
        reset_bindings
        ;;
    *)
        fail "Unknown command."
        ;;
esac
