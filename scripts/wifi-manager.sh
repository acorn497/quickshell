#!/usr/bin/env bash
# Wi-Fi helper for the Quickshell side panel.
#
# Everything goes through nmcli, so joining a network never depends on a
# desktop secret agent (plasma-nm / KDE Wallet / gnome-keyring). When a
# network needs a passphrase the panel asks for it and pipes it in on stdin,
# and the secret is stored in the NetworkManager profile itself
# (psk-flags 0) so later reconnects work with no agent running either.
#
# connect --enterprise <ssid> reads identity then password from stdin and uses
# PEAP + MSCHAPv2 without a CA certificate for new 802.1X profiles.
#
# Profiles are created as user-private (connection.permissions user:$USER).
# NetworkManager's polkit rules let an active session edit its own profiles,
# while system-wide ones need an administrator, so this is what keeps the panel
# working without a polkit agent on screen.
#
# Output is tab separated records, one per line:
#   RADIO    <enabled|disabled|unknown>
#   NETWORK  <active> <saved> <secured> <signal-percent> <security> <frequency-MHz> <ssid>
#   OK       <message>
#   NEEDPASS <message>
#   FAIL     <message>
#   ERROR    <message>
# The SSID and the message are always last so a value containing a tab
# survives the round trip.

set -uo pipefail

export LC_ALL=C

readonly WIRELESS_TYPE=802-11-wireless
readonly ACTION_TIMEOUT=45

# uuid of the profile created by the last add_private_profile call
ADDED_UUID=""

record() {
    local IFS=$'\t'
    printf '%s\n' "$*"
}

die() {
    record ERROR "$1"
    exit 1
}

# Turns a multi line nmcli error into the single line the panel shows.
clean_message() {
    local raw="$1" fallback="$2" line
    line=$(printf '%s\n' "$raw" |
        sed -e 's/^Error:[[:space:]]*//' -e 's/^Connection activation failed:[[:space:]]*//' -e 's/^([0-9]\+)[[:space:]]*//' |
        grep -v '^[[:space:]]*$' |
        head -n1)
    printf '%s' "${line:-$fallback}"
}

needs_secret() {
    printf '%s' "$1" | grep -qiE 'secrets were required|secrets are required|no secrets|passwords or encryption keys are required|802-11-wireless-security\.(psk|wep-key0)'
}

needs_enterprise_credentials() {
    needs_secret "$1" || printf '%s' "$1" | grep -qiE 'supplicant|timeout|timed out|\(7\).*secrets|authentication failed|authentication failure|auth-failed|802-1x\.(identity|password)'
}

require_nm() {
    command -v nmcli >/dev/null 2>&1 || die "nmcli is not installed"
    nmcli -t -f STATE general status >/dev/null 2>&1 || die "NetworkManager is not running"
}

wifi_device() {
    nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null |
        awk -F: '$2 == "wifi" && $3 != "unavailable" && $3 != "unmanaged" { print $1; exit }'
}

radio_state() {
    nmcli -t -f WIFI general status 2>/dev/null
}

ensure_radio() {
    local attempt=0

    if [ "$(radio_state)" != enabled ]; then
        if rfkill list wifi 2>/dev/null | grep -qi 'hard blocked:[[:space:]]*yes'; then
            die "Wi-Fi is blocked by a hardware switch"
        fi
        nmcli radio wifi on >/dev/null 2>&1 || die "Could not turn Wi-Fi on"
    fi

    while [ "$attempt" -lt 20 ]; do
        [ -n "$(wifi_device)" ] && return 0
        sleep 0.25
        attempt=$((attempt + 1))
    done

    die "No Wi-Fi device is available"
}

# uuid<TAB>private<TAB>ssid for every saved wireless profile, in one nmcli call.
# "private" marks profiles owned by this user: without a polkit agent running,
# NetworkManager only lets us edit those (settings.modify.own is allowed for an
# active session, settings.modify.system needs an administrator).
saved_profiles() {
    local uuids=() args=() uuid

    mapfile -t uuids < <(nmcli -g UUID connection show 2>/dev/null)
    for uuid in "${uuids[@]}"; do
        [ -n "$uuid" ] && args+=(uuid "$uuid")
    done
    [ "${#args[@]}" -gt 0 ] || return 0

    nmcli -t -m multiline --escape no -f connection.uuid,connection.permissions,802-11-wireless.ssid connection show "${args[@]}" 2>/dev/null |
        awk -v user="$(id -un)" '
            function value(line) { return substr(line, index(line, ":") + 1) }
            /^connection\.uuid:/        { uuid = value($0); permissions = ""; next }
            /^connection\.permissions:/ { permissions = value($0); next }
            /^802-11-wireless\.ssid:/ {
                ssid = value($0)
                if (uuid != "" && ssid != "")
                    printf "%s\t%s\t%s\n", uuid, (index(permissions, user) ? "yes" : "no"), ssid
                uuid = ""
            }
        '
}

# Matching profiles, the ones this user can edit first.
profiles_for_ssid() {
    saved_profiles |
        awk -F'\t' -v target="$1" '$3 == target { print $2 "\t" $1 }' |
        sort -r |
        cut -f2
}

# Security of an access point as advertised in the last scan.
ap_security() {
    nmcli -t -m multiline --escape no -f SSID,SECURITY device wifi list --rescan no 2>/dev/null |
        awk -v target="$1" '
            function value(line) { return substr(line, index(line, ":") + 1) }
            /^SSID:/     { ssid = value($0); next }
            /^SECURITY:/ { if (ssid == target) { print value($0); exit } }
        '
}

strongest_band() {
    nmcli -t -m multiline --escape no -f SSID,SIGNAL,FREQ device wifi list --rescan no 2>/dev/null |
        awk -v target="$1" '
            function value(line) { return substr(line, index(line, ":") + 1) }
            function flush() {
                if (ssid == target && signal + 0 > best) {
                    best = signal + 0
                    bestBand = (frequency >= 2400 && frequency <= 2500 ? "bg" : "a")
                }
                ssid = ""; signal = "0"; frequency = 0
            }
            BEGIN { best = -1; bestBand = "a"; flush() }
            /^SSID:/ { flush(); ssid = value($0); next }
            /^SIGNAL:/ { signal = value($0); next }
            /^FREQ:/ { frequency = value($0); sub(/[^0-9].*$/, "", frequency); next }
            END { flush(); print bestBand }
        '
}

# Device currently carrying $1, empty when that SSID is not up.
device_for_ssid() {
    local target="$1" saved
    saved=$(saved_profiles)

    nmcli -t -f UUID,TYPE,DEVICE connection show --active 2>/dev/null |
        awk -F: -v type="$WIRELESS_TYPE" -v target="$target" -v saved="$saved" '
            BEGIN {
                count = split(saved, lines, "\n")
                for (i = 1; i <= count; i++) {
                    if (split(lines[i], parts, "\t") >= 3)
                        ssid[parts[1]] = parts[3]
                }
            }
            $2 == type && $3 != "" && ssid[$1] == target { print $3; exit }
        '
}

not_permitted() {
    printf '%s' "$1" | grep -qiE 'insufficient privileges|not authorized|permission denied'
}

# Stores the passphrase in the profile so no secret agent is ever consulted.
# Returns 2 when the profile belongs to the system and cannot be edited without
# an administrator, which is the caller's cue to build its own profile instead.
apply_password() {
    local uuid="$1" password="$2" keymgmt output status

    keymgmt=$(nmcli -g 802-11-wireless-security.key-mgmt connection show uuid "$uuid" 2>/dev/null)
    case "$keymgmt" in
    wpa-eap | wpa-eap-suite-b-192 | ieee8021x)
        record FAIL "Enterprise networks need a full 802.1X profile"
        return 1
        ;;
    none)
        output=$(nmcli connection modify uuid "$uuid" \
            802-11-wireless-security.wep-key0 "$password" \
            802-11-wireless-security.wep-key-flags 0 2>&1)
        ;;
    "")
        output=$(nmcli connection modify uuid "$uuid" \
            802-11-wireless-security.key-mgmt wpa-psk \
            802-11-wireless-security.psk "$password" \
            802-11-wireless-security.psk-flags 0 2>&1)
        ;;
    *)
        output=$(nmcli connection modify uuid "$uuid" \
            802-11-wireless-security.psk "$password" \
            802-11-wireless-security.psk-flags 0 2>&1)
        ;;
    esac
    status=$?

    [ "$status" -eq 0 ] && return 0
    not_permitted "$output" && return 2
    record FAIL "$(clean_message "$output" "Could not save the password")"
    return 1
}

# Builds a profile owned by this user, used when a system profile for the same
# SSID exists but cannot be corrected without administrator rights.
add_private_profile() {
    local ssid="$1" password="$2" band="${3:-}" security args=() output status

    security=$(ap_security "$ssid")
    args=(connection add type wifi con-name "$ssid" ifname '*' ssid "$ssid"
        connection.permissions "user:$(id -un)")
    [ -n "$band" ] && args+=(802-11-wireless.band "$band")

    if [ -n "$password" ]; then
        case "$security" in
        *WPA1* | *WPA2*)
            args+=(802-11-wireless-security.key-mgmt wpa-psk
                802-11-wireless-security.psk "$password"
                802-11-wireless-security.psk-flags 0)
            ;;
        *WPA3* | *SAE*)
            args+=(802-11-wireless-security.key-mgmt sae
                802-11-wireless-security.psk "$password"
                802-11-wireless-security.psk-flags 0)
            ;;
        *WEP*)
            args+=(802-11-wireless-security.key-mgmt none
                802-11-wireless-security.wep-key0 "$password"
                802-11-wireless-security.wep-key-flags 0)
            ;;
        *)
            args+=(802-11-wireless-security.key-mgmt wpa-psk
                802-11-wireless-security.psk "$password"
                802-11-wireless-security.psk-flags 0)
            ;;
        esac
    fi

    output=$(nmcli "${args[@]}" 2>&1)
    status=$?
    if [ "$status" -ne 0 ]; then
        record FAIL "$(clean_message "$output" "Could not create a profile for $ssid")"
        return 1
    fi

    # Profile names are not unique, so take the uuid straight out of the
    # "Connection 'name' (uuid) successfully added." confirmation.
    ADDED_UUID=$(printf '%s' "$output" | sed -n 's/.*(\([0-9a-fA-F-]\{36\}\)).*/\1/p' | head -n1)
    [ -n "$ADDED_UUID" ] || {
        record FAIL "Could not create a profile for $ssid"
        return 1
    }
}

# The caller writes the passphrase to stdin and closes it. The timeout keeps a
# caller that never writes from leaving this script running forever.
read_password() {
    local password=""

    IFS= read -r -t 15 password
    printf '%s' "$password"
}

cmd_list() {
    local rescan="${1:-no}" state saved

    require_nm
    state=$(radio_state)
    record RADIO "${state:-unknown}"
    [ "$state" = enabled ] || return 0

    [ "$rescan" = yes ] && nmcli --wait 10 device wifi rescan >/dev/null 2>&1

    saved=$(saved_profiles)

    nmcli -t -m multiline --escape no -f ACTIVE,SSID,SIGNAL,SECURITY,FREQ device wifi list --rescan no 2>/dev/null |
        awk -v saved="$saved" '
            function value(line) { return substr(line, index(line, ":") + 1) }
            function reset() { active = ""; ssid = ""; signal = "0"; security = ""; frequency = "" }
            function flush() {
                if (ssid == "") { reset(); return }
                band = (frequency >= 2400 && frequency <= 2500 ? "2.4" : "5")
                key = ssid SUBSEP band
                if (!(key in seen)) {
                    seen[key] = 1
                    order[++count] = key
                    rowSsid[key] = ssid
                    rowActive[key] = (active == "yes")
                    rowSignal[key] = signal + 0
                    rowSecurity[key] = security
                    rowFrequency[key] = frequency
                } else {
                    if (signal + 0 > rowSignal[key]) {
                        rowSignal[key] = signal + 0
                        rowSecurity[key] = security
                        rowFrequency[key] = frequency
                    }
                    if (active == "yes") rowActive[key] = 1
                }
                reset()
            }
            BEGIN {
                count = split(saved, lines, "\n")
                for (i = 1; i <= count; i++) {
                    if (split(lines[i], parts, "\t") >= 3)
                        savedSsid[parts[3]] = 1
                }
                count = 0
                reset()
            }
            /^ACTIVE:/   { flush(); active = value($0); next }
            /^SSID:/     { ssid = value($0); next }
            /^SIGNAL:/   { signal = value($0); next }
            /^SECURITY:/ { security = value($0); next }
            /^FREQ:/     { frequency = value($0); sub(/[^0-9].*$/, "", frequency); next }
            END {
                flush()
                for (i = 1; i <= count; i++) {
                    key = order[i]
                    security = rowSecurity[key]
                    if (security == "" || security == "--") security = "Open"
                    printf "NETWORK\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n",
                        (rowActive[key] ? "yes" : "no"),
                        (rowSsid[key] in savedSsid ? "yes" : "no"),
                        (security == "Open" ? "no" : "yes"),
                        rowSignal[key], security, rowFrequency[key], rowSsid[key]
                }
            }
        '
}

connect_enterprise() {
    local ssid="$1" identity="$2" password="$3" device="$4" band="${5:-}"
    shift 5
    local uuid permissions keymgmt eap output status target="" created=no args=()

    for uuid in "$@"; do
        permissions=$(nmcli --escape no -g connection.permissions connection show uuid "$uuid" 2>/dev/null)
        case ",$permissions," in
        *",user:$(id -un),"* | *",user:$(id -un):,"*) ;;
        *) continue ;;
        esac
        keymgmt=$(nmcli -g 802-11-wireless-security.key-mgmt connection show uuid "$uuid" 2>/dev/null)
        [ "$keymgmt" = wpa-eap ] || continue
        eap=$(nmcli -g 802-1x.eap connection show uuid "$uuid" 2>/dev/null)
        args=(connection modify uuid "$uuid" 802-1x.identity "$identity"
            802-1x.password "$password" 802-1x.password-flags 0)
        args+=(802-11-wireless.band "$band")
        if [ -z "$eap" ]; then
            args+=(802-1x.eap peap 802-1x.phase2-auth mschapv2)
        fi
        # As with PSK, secrets briefly sit on nmcli's argv; NM has no stdin path.
        output=$(nmcli "${args[@]}" 2>&1)
        status=$?
        if [ "$status" -eq 0 ]; then
            target="$uuid"
            break
        fi
        not_permitted "$output" && continue
        record FAIL "$(clean_message "$output" "Could not save sign-in details")"
        return 1
    done

    if [ -z "$target" ]; then
        output=$(nmcli connection add type wifi con-name "$ssid" ifname '*' ssid "$ssid" \
            connection.permissions "user:$(id -un)" \
            802-11-wireless-security.key-mgmt wpa-eap \
            802-11-wireless.band "$band" \
            802-1x.eap peap 802-1x.phase2-auth mschapv2 \
            802-1x.identity "$identity" 802-1x.password "$password" 802-1x.password-flags 0 2>&1)
        if [ $? -ne 0 ]; then
            record FAIL "$(clean_message "$output" "Could not create a profile for $ssid")"
            return 1
        fi
        target=$(printf '%s' "$output" | sed -n 's/.*(\([0-9a-fA-F-]\{36\}\)).*/\1/p' | head -n1)
        [ -n "$target" ] || {
            record FAIL "Could not create a profile for $ssid"
            return 1
        }
        created=yes
    fi

    output=$(nmcli --wait "$ACTION_TIMEOUT" connection up uuid "$target" ifname "$device" 2>&1)
    if [ $? -eq 0 ]; then
        record OK "Connected to $ssid"
        return 0
    fi

    [ "$created" = yes ] && nmcli connection delete uuid "$target" >/dev/null 2>&1
    if needs_enterprise_credentials "$output"; then
        record NEEDPASS "$ssid needs sign-in"
    else
        record FAIL "$(clean_message "$output" "Could not connect to $ssid")"
    fi
}

cmd_connect() {
    local with_password=no enterprise=no requested_band="" ssid identity="" password="" device uuids=() uuid target output status security strongest selected_band profile_band band_output band_output_cmd band_status fallback_private=no

    while [ "$#" -gt 0 ]; do
        case "$1" in
        --enterprise) enterprise=yes; shift ;;
        --password) with_password=yes; shift ;;
        --band)
            [ "$#" -ge 2 ] || die "Missing Wi-Fi band"
            case "$2" in bg | a) requested_band="$2" ;; *) die "Unknown Wi-Fi band" ;; esac
            shift 2
            ;;
        *) break ;;
        esac
    done

    ssid="${1:-}"
    [ -n "$ssid" ] || die "No network selected"
    if [ "$enterprise" = yes ]; then
        identity=$(read_password)
        password=$(read_password)
    elif [ "$with_password" = yes ]; then
        password=$(read_password)
    fi

    require_nm
    ensure_radio
    device=$(wifi_device)

    strongest=$(strongest_band "$ssid")
    selected_band="$strongest"
    [ -n "$requested_band" ] && selected_band="$requested_band"
    if [ "$selected_band" = "$strongest" ]; then
        band_output=""
    else
        band_output="$selected_band"
    fi

    mapfile -t uuids < <(profiles_for_ssid "$ssid")

    if [ "$enterprise" = yes ]; then
        connect_enterprise "$ssid" "$identity" "$password" "$device" "$band_output" "${uuids[@]}"
        return $?
    fi

    security=$(ap_security "$ssid")
    if [[ "$security" == *802.1X* ]]; then
        if [ "$with_password" = yes ]; then
            record FAIL "$ssid needs a username — use enterprise sign-in"
            return 0
        elif [ "${#uuids[@]}" -eq 0 ]; then
            record NEEDPASS "$ssid needs sign-in"
            return 0
        fi
    fi

    target=""
    if [ "${#uuids[@]}" -gt 0 ]; then
        target="${uuids[0]}"
        if [ "$enterprise" != yes ]; then
            for uuid in "${uuids[@]}"; do
                profile_band=$(nmcli -g 802-11-wireless.band connection show uuid "$uuid" 2>/dev/null)
                if [ "$profile_band" = "$band_output" ]; then
                    if [ -z "$target" ]; then
                        target="$uuid"
                        fallback_private=no
                    fi
                    break
                fi
                band_status=0
                band_output_cmd=$(nmcli connection modify uuid "$uuid" 802-11-wireless.band "$band_output" 2>&1) || band_status=$?
                if [ "$band_status" -eq 0 ]; then
                    if [ -z "$target" ]; then
                        target="$uuid"
                        fallback_private=no
                    fi
                    break
                elif not_permitted "$band_output_cmd"; then
                    if [ "$uuid" = "$target" ]; then
                        target=""
                        fallback_private=yes
                    fi
                else
                    record FAIL "$(clean_message "$band_output_cmd" "Could not select the Wi-Fi band")"
                    return 1
                fi
            done
        fi
        if [ -n "$password" ]; then
            # Duplicate profiles for one SSID are common; updating every one we
            # own stops a stale copy from winning the next autoconnect.
            for uuid in "${uuids[@]}"; do
                apply_password "$uuid" "$password"
                case $? in
                0) ;;
                2)
                    # System profile we may not touch. Our own profile wins the
                    # activation we are about to run either way.
                    [ "$uuid" = "$target" ] && target=""
                    ;;
                *) return 1 ;;
                esac
            done
            if [ -z "$target" ]; then
                add_private_profile "$ssid" "$password" "$band_output" || return 1
                target="$ADDED_UUID"
            fi
        fi
    fi

    if [ -n "$target" ]; then
        output=$(nmcli --wait "$ACTION_TIMEOUT" connection up uuid "$target" ifname "$device" 2>&1)
        status=$?
    elif [ -n "$band_output" ] || [ "$fallback_private" = yes ]; then
        if [ "$fallback_private" != yes ] && [ -z "$password" ] && [[ "$security" == *WPA* || "$security" == *WEP* || "$security" == *SAE* ]]; then
            record NEEDPASS "$ssid needs a password"
            return 0
        fi
        add_private_profile "$ssid" "$password" "$band_output" || return 1
        target="$ADDED_UUID"
        output=$(nmcli --wait "$ACTION_TIMEOUT" connection up uuid "$target" ifname "$device" 2>&1)
        status=$?
    elif [ -n "$password" ]; then
        # The passphrase sits on the nmcli command line for the moment it runs;
        # NetworkManager offers no way to hand a secret over on stdin. "private
        # yes" keeps the new profile owned by this user so no polkit agent or
        # administrator password is needed to save it.
        output=$(nmcli --wait "$ACTION_TIMEOUT" device wifi connect "$ssid" password "$password" ifname "$device" private yes 2>&1)
        status=$?
    else
        output=$(nmcli --wait "$ACTION_TIMEOUT" device wifi connect "$ssid" ifname "$device" private yes 2>&1)
        status=$?
    fi

    if [ "$status" -eq 0 ]; then
        record OK "Connected to $ssid"
        return 0
    fi

    # No agent is running to answer a secret request, so bounce it to the panel.
    if needs_secret "$output" || { [[ "$security" == *802.1X* ]] && needs_enterprise_credentials "$output"; }; then
        record NEEDPASS "$ssid needs a password"
        return 0
    fi

    record FAIL "$(clean_message "$output" "Could not connect to $ssid")"
    return 0
}

cmd_disconnect() {
    local ssid="${1:-}" device output

    require_nm
    device=$(device_for_ssid "$ssid")
    if [ -z "$device" ]; then
        device=$(nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null |
            awk -F: '$2 == "wifi" && $3 == "connected" { print $1; exit }')
    fi
    [ -n "$device" ] || die "No connected Wi-Fi device found"

    # device disconnect, not connection down, so NetworkManager does not
    # immediately autoconnect the same profile again.
    output=$(nmcli device disconnect "$device" 2>&1)
    if [ $? -eq 0 ]; then
        record OK "Disconnected from ${ssid:-Wi-Fi}"
        return 0
    fi

    record FAIL "$(clean_message "$output" "Could not disconnect")"
}

cmd_forget() {
    local ssid="${1:-}" uuids=() uuid output failure=""

    [ -n "$ssid" ] || die "No network selected"
    require_nm
    mapfile -t uuids < <(profiles_for_ssid "$ssid")
    [ "${#uuids[@]}" -gt 0 ] || die "No saved profile for $ssid"

    for uuid in "${uuids[@]}"; do
        output=$(nmcli connection delete uuid "$uuid" 2>&1)
        [ $? -eq 0 ] && continue
        if not_permitted "$output"; then
            failure="$ssid was saved for every user, so removing it needs an administrator"
        else
            failure="$(clean_message "$output" "Could not remove the saved profile for $ssid")"
        fi
    done

    [ -z "$failure" ] || die "$failure"
    record OK "Forgot $ssid"
}

cmd_radio() {
    local action="${1:-}" output

    case "$action" in
    on | off) ;;
    *) die "Unknown radio action" ;;
    esac

    require_nm
    if [ "$action" = on ] && rfkill list wifi 2>/dev/null | grep -qi 'hard blocked:[[:space:]]*yes'; then
        die "Wi-Fi is blocked by a hardware switch"
    fi

    output=$(nmcli radio wifi "$action" 2>&1)
    if [ $? -eq 0 ]; then
        record OK "Wi-Fi turned $action"
        return 0
    fi

    record FAIL "$(clean_message "$output" "Could not turn Wi-Fi $action")"
}

main() {
    local command="${1:-}"
    [ "$#" -gt 0 ] && shift

    case "$command" in
    list) cmd_list "$@" ;;
    connect) cmd_connect "$@" ;;
    disconnect) cmd_disconnect "$@" ;;
    forget) cmd_forget "$@" ;;
    radio) cmd_radio "$@" ;;
    *) die "Usage: wifi-manager.sh list|connect|disconnect|forget|radio" ;;
    esac
}

main "$@"
