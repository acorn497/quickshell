#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

SOURCE_DIR=$(cd -- "$(dirname -- "$0")" && pwd)
DESTDIR=${DESTDIR:-}
PREFIX=${WIFI_AP_PREFIX:-/usr/local}
POLICY_ROOT=${WIFI_AP_POLICY_ROOT:-/usr/share}
IWD_DROPIN_DIR="$DESTDIR/etc/systemd/system/iwd.service.d"
IWD_DROPIN="$IWD_DROPIN_DIR/quickshell-ap.conf"
NM_CONF="$DESTDIR/etc/NetworkManager/conf.d/99-quickshell-ap.conf"
UNINSTALL=no
WITH_NM_UNMANAGED=no
usage() { printf '%s\n' 'Usage: install-wifi-ap.sh [--prefix DIR] [--with-nm-unmanaged] [--uninstall]'; }
while [ "$#" -gt 0 ]; do
    case "$1" in
        --uninstall) UNINSTALL=yes; shift;;
        --with-nm-unmanaged) WITH_NM_UNMANAGED=yes; shift;;
        --help) usage; exit 0;;
        --prefix) [ "$#" -ge 2 ] || { printf '%s\n' $'FAIL\t--prefix needs a directory'; exit 1; }; PREFIX=$2; shift 2;;
        *) printf '%s\n' $'FAIL\tUnknown option'; usage; exit 1;;
    esac
done

record() { printf '%s\n' "$*"; }
if [ "${WIFI_AP_TEST_ROOT:-0}" != 1 ] && [ "$(id -u)" != 0 ]; then record $'FAIL\tRun this installer as root: sudo scripts/install-wifi-ap.sh'; exit 1; fi

HELPER_RUNTIME="$PREFIX/libexec/quickshell-wifi-ap/wifi-ap-root"
HELPER_DIR="$DESTDIR$PREFIX/libexec/quickshell-wifi-ap"
POLICY_DIR="$DESTDIR$POLICY_ROOT/polkit-1/actions"
HELPER="$DESTDIR$HELPER_RUNTIME"
POLICY="$POLICY_DIR/dev.quickshell.wifi-ap.policy"
if [ "$UNINSTALL" = yes ]; then
    rm -f "$HELPER" "$POLICY"; rmdir "$HELPER_DIR" 2>/dev/null || true
    removed_iwd=no removed_nm=no
    if [ -f "$IWD_DROPIN" ]; then rm -f "$IWD_DROPIN"; removed_iwd=yes; fi
    if [ -f "$NM_CONF" ]; then rm -f "$NM_CONF"; removed_nm=yes; fi
    rmdir "$IWD_DROPIN_DIR" 2>/dev/null || true
    if [ "${WIFI_AP_TEST_ROOT:-0}" != 1 ]; then
        if [ "$removed_iwd" = yes ]; then
            if command -v systemctl >/dev/null 2>&1; then systemctl daemon-reload || record $'WARN\tsystemctl daemon-reload failed'; fi
        fi
        if [ "$removed_nm" = yes ]; then
            if command -v nmcli >/dev/null 2>&1 && [ "$(nmcli -t -f RUNNING general 2>/dev/null)" = running ]; then
                if nmcli general reload conf; then record $'NOTE\tNetworkManager configuration reloaded'; else record $'WARN\tNetworkManager configuration reload failed'; fi
            fi
        fi
    fi
    if [ "$removed_iwd" = yes ] || [ "$removed_nm" = yes ]; then
        record $'NOTE\tRemoved legacy iwd/NetworkManager settings; iwd keeps running with its old command line until it is restarted.'
    fi
    record $'OK\tWi-Fi AP helper, polkit policy, and daemon configuration removed'; exit 0
fi

missing=()
for t in hostapd dnsmasq nft iw ip; do command -v "$t" >/dev/null 2>&1 || missing+=("$t"); done
if [ "${#missing[@]}" -gt 0 ]; then printf 'NOTE\tMissing dependencies: %s\n' "${missing[*]}"; record $'NOTE\tInstall hostapd and dnsmasq with: pacman -S hostapd dnsmasq'; fi
install -d -m 755 "$HELPER_DIR" "$POLICY_DIR"
if [ "${WIFI_AP_TEST_ROOT:-0}" = 1 ]; then install -m 755 "$SOURCE_DIR/wifi-ap-root.sh" "$HELPER"; else install -o root -g root -m 755 "$SOURCE_DIR/wifi-ap-root.sh" "$HELPER"; fi
cat > "$POLICY" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE policyconfig PUBLIC
 "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/PolicyKit/1/policyconfig.dtd">
<policyconfig>
  <action id="dev.quickshell.wifi-ap">
    <description>Manage the Quickshell Wi-Fi access point</description>
    <message>Authentication is required to manage the Quickshell Wi-Fi access point</message>
    <defaults>
      <allow_any>no</allow_any>
      <allow_inactive>no</allow_inactive>
      <allow_active>auth_admin_keep</allow_active>
    </defaults>
    <annotate key="org.freedesktop.policykit.exec.path">$HELPER_RUNTIME</annotate>
  </action>
</policyconfig>
EOF
chmod 644 "$POLICY"
printf 'OK\tInstalled privileged helper at %s\n' "$HELPER"
printf 'OK\tInstalled polkit policy at %s\n' "$POLICY"
if [ "$WITH_NM_UNMANAGED" = yes ]; then
    install -d -m 755 "$DESTDIR/etc/NetworkManager/conf.d"
    printf '[keyfile]\nunmanaged-devices=interface-name:qsap0\n' > "$NM_CONF"
    if [ "${WIFI_AP_TEST_ROOT:-0}" = 1 ]; then
        chmod 644 "$NM_CONF"
        record "OK\tInstalled NetworkManager drop-in at $NM_CONF"
    else
        chown root:root "$NM_CONF"
        chmod 644 "$NM_CONF"
        if command -v nmcli >/dev/null 2>&1 && [ "$(nmcli -t -f RUNNING general 2>/dev/null)" = running ]; then
            if nmcli general reload conf; then record $'OK\tNetworkManager will ignore qsap0 (reloaded)'; else record $'WARN\tNetworkManager configuration reload failed'; fi
        else
            record $'OK\tNetworkManager will ignore qsap0'
        fi
    fi
else
    record $'NOTE\tOptional: rerun with --with-nm-unmanaged so NetworkManager ignores qsap0 (removes a startup race).'
fi
