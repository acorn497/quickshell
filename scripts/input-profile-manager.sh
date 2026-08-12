#!/usr/bin/env bash

set -euo pipefail

readonly STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell"
readonly STATE_FILE="$STATE_DIR/input-profile"

fail() {
    jq -nc --arg message "$1" '{ok:false, message:$message}'
    exit 1
}

load_profile_metadata() {
    local profile="$1"

    case "$profile" in
        balanced)
            PROFILE_TITLE="Balanced"
            PROFILE_DESCRIPTION="Adaptive pointer response with standard touchpad scrolling."
            PROFILE_SENSITIVITY="0"
            PROFILE_ACCEL="adaptive"
            PROFILE_NATURAL_SCROLL="false"
            ;;
        precision)
            PROFILE_TITLE="Precision"
            PROFILE_DESCRIPTION="Slower linear pointer motion with natural touchpad scrolling."
            PROFILE_SENSITIVITY="-0.35"
            PROFILE_ACCEL="flat"
            PROFILE_NATURAL_SCROLL="true"
            ;;
        gaming)
            PROFILE_TITLE="Gaming"
            PROFILE_DESCRIPTION="Faster linear pointer motion with standard touchpad scrolling."
            PROFILE_SENSITIVITY="0.20"
            PROFILE_ACCEL="flat"
            PROFILE_NATURAL_SCROLL="false"
            ;;
        *)
            return 1
            ;;
    esac
}

emit_profile() {
    local profile="$1"
    local message="$2"

    jq -nc \
        --arg profile "$profile" \
        --arg title "$PROFILE_TITLE" \
        --arg description "$PROFILE_DESCRIPTION" \
        --arg sensitivity "$PROFILE_SENSITIVITY" \
        --arg accelProfile "$PROFILE_ACCEL" \
        --argjson naturalScroll "$PROFILE_NATURAL_SCROLL" \
        --arg message "$message" \
        '{
            ok:true,
            profile:$profile,
            title:$title,
            description:$description,
            sensitivity:$sensitivity,
            accelProfile:$accelProfile,
            naturalScroll:$naturalScroll,
            message:$message
        }'
}

saved_profile() {
    local profile="balanced"

    if [[ -e "$STATE_FILE" ]]; then
        IFS= read -r profile <"$STATE_FILE" || true
    fi
    [[ -n "$profile" ]] || return 1
    printf '%s\n' "$profile"
}

write_profile() {
    local profile="$1"
    local next_state

    mkdir -p -- "$STATE_DIR" || return 1
    next_state="$(mktemp "$STATE_DIR/.input-profile.XXXXXX")" || return 1
    trap 'rm -f -- "$next_state"' RETURN
    printf '%s\n' "$profile" >"$next_state" || return 1
    chmod 600 "$next_state" || return 1
    mv -- "$next_state" "$STATE_FILE" || return 1
    trap - RETURN
}

show_status() {
    local profile

    profile="$(saved_profile)" || fail "The saved input profile is invalid."
    load_profile_metadata "$profile" || fail "The saved input profile is not supported."
    emit_profile "$profile" "$PROFILE_TITLE input profile is saved."
}

apply_profile() {
    local profile="$1"
    local restoring="$2"
    local expression

    load_profile_metadata "$profile" || fail "Unknown input profile. Choose balanced, precision, or gaming."
    command -v hyprctl >/dev/null 2>&1 || fail "Hyprland control is unavailable."

    expression="hl.config({ input = { sensitivity = $PROFILE_SENSITIVITY, accel_profile = \"$PROFILE_ACCEL\", touchpad = { natural_scroll = $PROFILE_NATURAL_SCROLL } } })"
    hyprctl eval "$expression" >/dev/null 2>&1 || fail "Hyprland could not apply the input profile."

    write_profile "$profile" || fail "The input profile was applied but could not be saved."
    if [[ "$restoring" == "true" ]]; then
        emit_profile "$profile" "Restored $PROFILE_TITLE input profile."
    else
        emit_profile "$profile" "$PROFILE_TITLE input profile applied."
    fi
}

case "${1:-status}" in
    status)
        (($# <= 1)) || fail "Status does not accept additional arguments."
        show_status
        ;;
    apply)
        if (($# == 1)); then
            profile="$(saved_profile)" || fail "The saved input profile is invalid."
            apply_profile "$profile" true
        elif (($# == 2)); then
            [[ -n "$2" ]] || fail "An input profile name is required."
            apply_profile "$2" false
        else
            fail "Apply accepts at most one profile name."
        fi
        ;;
    *)
        fail "Unknown command. Use status or apply."
        ;;
esac
