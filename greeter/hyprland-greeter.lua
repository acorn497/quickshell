-- Boot-transition trace markers (journal, tag gaia-trace); cheap, safe to leave in.
pcall(function() os.execute("logger -t gaia-trace greeter-hypr-config &") end)

local gaia_handoff = false
pcall(function()
    local plugin = io.open("/usr/local/lib/gaia-greeter/gaia-handoff.so", "rb")
    local wallpaper = io.open("/usr/share/gaia-greeter/handoff-wall.png", "rb")
    if plugin and wallpaper then
        plugin:close()
        wallpaper:close()
        hl.plugin.load("/usr/local/lib/gaia-greeter/gaia-handoff.so")
        gaia_handoff = true
    else
        if plugin then plugin:close() end
        if wallpaper then wallpaper:close() end
    end
end)

hl.monitor({
    output = "eDP-1",
    mode = "1920x1080@60",
    scale = 1,
})
hl.monitor({
    output = "*",
    mode = "preferred",
    scale = 1,
})

hl.config({
    misc = {
        -- The logo wallpaper is enabled only when gaia-handoff is loaded, because Hyprland renders a new monitor's first 5 frames at 2x zoom and the plugin cancels that (and points wall0.png at the handoff image).
        disable_hyprland_logo = not gaia_handoff,
        force_default_wallpaper = 0,
        disable_splash_rendering = true,
        background_color = "rgb(000000)",
    },
    animations = {
        enabled = false,
    },
    -- Full compositor log in /var/cache/gaia-greeter/hyprland.log (stdout is redirected there by greetd).
    debug = {
        enable_stdout_logs = true,
    },
    ecosystem = {
        no_update_news = true,
        no_donation_nag = true,
    },
    input = {
        kb_layout = "us",
        kb_variant = "",
        kb_model = "",
        kb_options = "",
        kb_rules = "",
        touchpad = { natural_scroll = false },
    },
})

hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")
hl.env("XCURSOR_SIZE", "24")
hl.layer_rule({
    match = { namespace = "^gaia-greeter$" },
    no_anim = true,
})

hl.on("hyprland.start", function()
    hl.exec_cmd("logger -t gaia-trace greeter-hypr-start")
    hl.exec_cmd([[sh -c 'QS_DISABLE_CRASH_HANDLER=1 quickshell --log-times -p /usr/share/gaia-greeter >"$XDG_CACHE_HOME/gaia-greeter.log" 2>&1; hyprctl dispatch "hl.dsp.exit()"']])
end)
