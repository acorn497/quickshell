#!/usr/bin/env bash
# Run by quickshell.service as its launcher. Hyprland can overwrite the user
# manager's display environment from a TTY session; after it exits, Quickshell
# may inherit a stale Wayland socket and fail to start. This wrapper finds the
# live logind session and repairs the manager environment before launching.
# Test hooks: QS_LAUNCH_EXEC, QS_LAUNCH_HYPRCTL, QS_LAUNCH_LOGINCTL,
# QS_LAUNCH_ENV_UPDATE, QS_LAUNCH_PROC_ROOT, and QS_LAUNCH_PS.

set -u

hyprctl_cmd="${QS_LAUNCH_HYPRCTL:-hyprctl}"
loginctl_cmd="${QS_LAUNCH_LOGINCTL:-loginctl}"
update_cmd="${QS_LAUNCH_ENV_UPDATE:-dbus-update-activation-environment}"
ps_cmd="${QS_LAUNCH_PS:-ps}"
proc_root="${QS_LAUNCH_PROC_ROOT:-/proc}"
runtime_dir="${XDG_RUNTIME_DIR:-}"
instance_json=""
selected_sig=""
selected_socket=""
selected_display=""
selected_type=""
selected_time=""

if [[ -n "$runtime_dir" ]]; then
    instance_json="$(timeout 2 "$hyprctl_cmd" instances -j 2>/dev/null)" || instance_json=""
    candidates="$(timeout 2 python3 -I -c 'import json,sys
try:
 data=json.load(sys.stdin)
 for x in data:
  if all(k in x for k in ("instance","time","pid","wl_socket")):
   print(str(x["instance"])+"\t"+str(x["time"])+"\t"+str(x["pid"])+"\t"+str(x["wl_socket"]))
except Exception: pass' <<<"$instance_json" 2>/dev/null)" || candidates=""

    while IFS=$'\t' read -r sig start pid socket; do
        [[ -n "${sig:-}" && "$pid" =~ ^[0-9]+$ && -n "$socket" ]] || continue
        session_id=""
        IFS= read -r session_id < "$proc_root/$pid/sessionid" 2>/dev/null || true
        [[ "$session_id" =~ ^[0-9]+$ ]] || continue
        active="$(timeout 2 "$loginctl_cmd" show-session "$session_id" -p Active --value 2>/dev/null)" || continue
        [[ "$active" == yes ]] || continue
        type="$(timeout 2 "$loginctl_cmd" show-session "$session_id" -p Type --value 2>/dev/null)" || type=""
        if [[ -z "$selected_sig" || ( "$type" == wayland && "$selected_type" != wayland ) || ( "$type" == "$selected_type" && "$start" =~ ^[0-9]+$ && "$selected_time" =~ ^[0-9]+$ && "$start" -lt "$selected_time" ) ]]; then
            selected_sig="$sig"; selected_socket="$socket"; selected_type="$type"; selected_time="$start"
            selected_display="$(timeout 2 "$ps_cmd" -o args= --ppid "$pid" 2>/dev/null | timeout 2 python3 -I -c 'import sys
for line in sys.stdin:
 a=line.split()
 if a and a[0].endswith("Xwayland"):
  print(next((x for x in a[1:] if x.startswith(":")), "")); break' 2>/dev/null)" || selected_display=""
        fi
    done <<< "$candidates"

    socket_ok="$(timeout 2 python3 -I -c 'import os,socket,stat,sys
try: print(int(stat.S_ISSOCK(os.stat(sys.argv[1]).st_mode)))
except OSError: print(0)' "$runtime_dir/$selected_socket" 2>/dev/null)" || socket_ok=0
    [[ "$socket_ok" == 1 ]] || selected_sig=""
fi

if [[ -z "$selected_sig" ]]; then
    printf 'quickshell-launch: could not detect a live Hyprland session; using inherited environment\n' >&2
else
    old_wayland="${WAYLAND_DISPLAY-}"; old_sig="${HYPRLAND_INSTANCE_SIGNATURE-}"; old_display="${DISPLAY-}"
    changed=0
    [[ "$old_wayland" == "$selected_socket" ]] || changed=1
    [[ "$old_sig" == "$selected_sig" ]] || changed=1
    [[ -z "$selected_display" || "$old_display" == "$selected_display" ]] || changed=1
    if (( changed )); then
        changes=""
        if [[ "$old_wayland" != "$selected_socket" ]]; then changes="WAYLAND_DISPLAY ${old_wayland:-<unset>} → $selected_socket"; fi
        if [[ "$old_sig" != "$selected_sig" ]]; then changes="${changes:+$changes; }HYPRLAND_INSTANCE_SIGNATURE ${old_sig:-<unset>} → $selected_sig"; fi
        if [[ -n "$selected_display" && "$old_display" != "$selected_display" ]]; then changes="${changes:+$changes; }DISPLAY ${old_display:-<unset>} → $selected_display"; fi
        printf 'quickshell-launch: repairing display environment: %s\n' "$changes" >&2
        export WAYLAND_DISPLAY="$selected_socket" HYPRLAND_INSTANCE_SIGNATURE="$selected_sig"
        names=(WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE)
        if [[ -n "$selected_display" ]]; then export DISPLAY="$selected_display"; names+=(DISPLAY); fi
        timeout 2 "$update_cmd" --systemd "${names[@]}" >/dev/null 2>&1 || true
    fi
fi

exec "${QS_LAUNCH_EXEC:-/usr/bin/quickshell}" "$@"
