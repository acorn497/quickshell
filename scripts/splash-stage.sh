#!/bin/sh
# Report a login-splash stage. The splash process is started a moment before
# quickshell.service, but its IPC socket only answers once its QML has loaded,
# so a call made right at service start would be dropped: retry for up to 2 s
# while a splash process exists. Without one (reloads, restarts) return at once.
stage=${1-}
[ -n "$stage" ] || exit 0
deadline=$(( $(date +%s%N) + 2000000000 ))
# Matches the splash's own command line (".../quickshell/splash" as the last argument), not callers.
while pgrep -u "$(id -u)" -f -- '-p [^ ]*/quickshell/splash$' >/dev/null 2>&1; do
    output=$(quickshell ipc -p "$HOME/.config/quickshell/splash" call splash stage "$stage" 2>&1)
    case "$output" in
        *"No running instances"*|*"Target not found"*) ;;
        *) break ;;
    esac
    [ "$(date +%s%N)" -lt "$deadline" ] || break
    sleep 0.05
done
exit 0
