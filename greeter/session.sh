#!/bin/sh
# Runs the chosen desktop session with its stdout/stderr off the VT: greetd starts sessions on the
# console, and start-hyprland prints a banner there that flashes before the compositor takes over.
log_dir=${XDG_RUNTIME_DIR:-/tmp}
# Aquamarine #423: max bpc writes trigger a full modeset; remove the .so to disable.
if [ -f /usr/local/lib/gaia-greeter/libkeepbpc.so ]; then
  export LD_PRELOAD=/usr/local/lib/gaia-greeter/libkeepbpc.so${LD_PRELOAD:+:$LD_PRELOAD}
fi
exec "$@" >"$log_dir/gaia-session.log" 2>&1
