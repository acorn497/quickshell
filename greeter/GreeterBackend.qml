import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd

Scope {
    id: root

    readonly property bool demo: Quickshell.env("GAIA_GREETER_DEMO") === "1"
    readonly property string stateDir: Quickshell.env("GAIA_GREETER_STATE_DIR") || "/var/lib/gaia-greeter"
    property string phase: "boot"
    property string user: ""
    property string statusText: "Starting system"
    property int attemptsLeft: 3
    property double lockoutUntil: 0
    property double now: Date.now()
    readonly property real lockoutFraction: Math.max(0, Math.min(1, (lockoutUntil - now) / (lockoutDuration * 1000)))
    property bool capsLock: false
    property var sessions: [{ name: "Hyprland", exec: "/usr/bin/start-hyprland" }]
    property int sessionIndex: 0
    property var users: []
    property color accent: "#8FEA63"
    property url wallpaperUrl: ""
    property string pendingPassword: ""
    property bool waitingForPrompt: false
    property bool leavingStarted: false
    property bool stateApplied: false
    property int lockoutDuration: 600

    signal leaving()

    function enterIdle() {
        phase = "idle"
        statusText = "Enter your password"
    }

    function beginLeaving() {
        if (leavingStarted)
            return

        leavingStarted = true
        phase = "success"
        statusText = "Starting session"
        leaving()
        launchTimer.start()
    }

    function beginLockout(seconds) {
        now = Date.now()
        lockoutDuration = seconds
        lockoutUntil = Date.now() + seconds * 1000
        phase = "lockout"
        statusText = lockoutLabel()
        lockoutTimer.start()
    }

    function lockoutLabel() {
        var remaining = Math.max(0, Math.ceil((lockoutUntil - Date.now()) / 1000))
        var minutes = Math.floor(remaining / 60)
        var seconds = remaining % 60
        return "Too many attempts · try again in " + minutes + ":" + (seconds < 10 ? "0" : "") + seconds
    }

    function stripDesktopFields(command) {
        return command.split(/\s+/).filter(function(token) {
            return token.length > 0 && !/^%[fFuUdDnNickvm]$/.test(token)
        })
    }

    function submit(password) {
        if (!password || phase === "lockout" || phase === "authenticating" || phase === "success")
            return

        pendingPassword = password
        phase = "authenticating"
        statusText = "Verifying…"
        if (demo) {
            if (password === "fail") {
                attemptsLeft -= 1
                if (attemptsLeft <= 0)
                    beginLockout(600)
                else
                    showWrongAttempt()
            } else {
                demoSuccessTimer.start()
            }
            return
        }

        waitingForPrompt = true
        if (Greetd.state === GreetdState.Inactive) {
            Greetd.createSession(user)
        } else if (Greetd.state !== GreetdState.Authenticating) {
            Greetd.cancelSession()
            Greetd.createSession(user)
        }
    }

    function showWrongAttempt() {
        phase = "wrong"
        statusText = attemptsLeft === 1 ? "Incorrect password · last attempt" : "Incorrect password · " + attemptsLeft + " attempts left"
    }

    function chooseUser(name) {
        user = name
    }

    function power(action) {
        if (demo) {
            console.log("Demo power action: " + action)
            return
        }
        powerProcess.command = ["systemctl", action]
        powerProcess.running = true
    }

    function refreshCaps() {
        capsProcess.running = true
    }

    function applyState() {
        try {
            var data = JSON.parse(stateFile.text())
            if (data.user)
                user = data.user
            if (/^#[0-9a-fA-F]{6}$/.test(data.accent || ""))
                accent = data.accent
            if (/^[A-Za-z0-9._-]+$/.test(data.wallpaper || "") && data.wallpaper.indexOf("..") < 0)
                wallpaperUrl = "file://" + stateDir + "/" + data.wallpaper
        } catch (error) {
            // Defaults remain usable before the session has synced state.
        }
        stateApplied = true
    }

    FileView {
        id: stateFile
        path: root.stateDir + "/state.json"
        blockLoading: true
        printErrors: false
    }

    Process {
        id: sessionsProcess
        command: ["sh", "-c", "for f in /usr/share/wayland-sessions/*.desktop; do [ -f \"$f\" ] || continue; n=$(sed -n 's/^Name=//p' \"$f\" | head -n1); e=$(sed -n 's/^Exec=//p' \"$f\" | head -n1); [ -n \"$e\" ] && printf '%s\\t%s\\n' \"${n:-${f##*/}}\" \"$e\"; done"]
        stdout: StdioCollector { id: sessionsOutput }
        onExited: function(code) {
            if (code !== 0)
                return
            var parsed = sessionsOutput.text.trim().split("\n").filter(Boolean).map(function(line) {
                var parts = line.split("\t")
                return { name: parts[0], exec: parts.slice(1).join("\t") }
            })
            if (!parsed.length)
                return
            root.sessions = parsed
            var preferred = parsed.findIndex(function(session) { return session.name === "Hyprland" })
            root.sessionIndex = preferred >= 0 ? preferred : 0
        }
    }

    Process {
        id: usersProcess
        command: ["sh", "-c", "getent passwd | awk -F: '$3 >= 1000 && $3 <= 59999 && $7 !~ /(nologin|false)$/ {print $1}'"]
        stdout: StdioCollector { id: usersOutput }
        onExited: function(code) {
            if (code !== 0)
                return
            root.users = usersOutput.text.trim().split("\n").filter(Boolean)
            if (!root.user && root.users.length)
                root.user = root.users[0]
        }
    }

    Process {
        id: capsProcess
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector { id: capsOutput }
        onExited: function() {
            try {
                root.capsLock = JSON.parse(capsOutput.text).keyboards.some(function(keyboard) { return keyboard.capsLock })
            } catch (error) {
                root.capsLock = false
            }
        }
    }

    Process {
        id: powerProcess
        command: ["systemctl", "poweroff"]
    }

    Timer {
        id: bootTimer
        interval: 720
        onTriggered: root.enterIdle()
    }

    Timer {
        id: demoSuccessTimer
        interval: 420
        onTriggered: root.beginLeaving()
    }

    Timer {
        id: launchTimer
        // Matches GreeterScreen leavingDuration + fadeOutDuration; black before the compositor goes away.
        interval: 1250
        onTriggered: {
            if (root.demo) {
                Qt.quit()
                return
            }
            var session = root.sessions[root.sessionIndex]
            if (!session)
                return
            Greetd.launch([Quickshell.shellDir + "/session.sh"].concat(root.stripDesktopFields(session.exec)), ["XDG_SESSION_TYPE=wayland", "XDG_SESSION_DESKTOP=" + session.name, "XDG_CURRENT_DESKTOP=" + session.name], false)
        }
    }

    Timer {
        id: lockoutTimer
        interval: 1000
        repeat: true
        onTriggered: {
            root.now = Date.now()
            if (Date.now() >= root.lockoutUntil) {
                root.attemptsLeft = 3
                root.enterIdle()
                stop()
            } else {
                root.statusText = root.lockoutLabel()
            }
        }
    }

    Timer {
        interval: 90000
        running: root.demo
        onTriggered: Qt.quit()
    }

    Timer {
        interval: 5000
        running: !root.demo && !Greetd.available
        onTriggered: Qt.quit()
    }

    Connections {
        target: Greetd

        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (/locked/i.test(message)) {
                var matched = message.match(/(\d+) minutes? left/i)
                root.beginLockout(matched ? Number(matched[1]) * 60 : 600)
                return
            }
            if (responseRequired && !echoResponse && root.waitingForPrompt) {
                root.waitingForPrompt = false
                Greetd.respond(root.pendingPassword)
                root.pendingPassword = ""
            }
            if (message && (root.phase !== "authenticating" || error))
                root.statusText = message
        }

        function onAuthFailure(message) {
            root.waitingForPrompt = false
            if (root.phase === "lockout")
                return
            root.attemptsLeft -= 1
            if (root.attemptsLeft <= 0)
                root.beginLockout(600)
            else
                root.showWrongAttempt()
        }

        function onReadyToLaunch() {
            root.beginLeaving()
        }

        function onLaunched() {
            if (root.demo)
                return
            // A clean Hyprland exit commits the output off (eDP power cycle, ~1.1 s black before the
            // session can light it again). SIGKILL leaves the pipe running; the watchdog goes first
            // so it can't respawn the compositor. Only this greeter user's processes match.
            Quickshell.execDetached(["sh", "-c", "pkill -KILL -u \"$(id -u)\" -x start-hyprland; pkill -KILL -u \"$(id -u)\" -x Hyprland"])
            handoffFallbackTimer.start()
        }

        function onError(error) {
            root.waitingForPrompt = false
            // A failed attempt already shows its own message; a socket error behind it is noise.
            if (root.phase === "wrong" || root.phase === "lockout") {
                console.warn("greetd error after a failed attempt: " + error)
                return
            }
            root.phase = "error"
            root.statusText = error
        }
    }

    Timer {
        id: handoffFallbackTimer
        interval: 3000
        repeat: false
        onTriggered: Qt.quit()
    }

    Component.onCompleted: {
        root.applyState()
        sessionsProcess.running = true
        usersProcess.running = true
        refreshCaps()
        if (!demo && !Greetd.available) {
            phase = "error"
            statusText = "greetd is not available"
        } else {
            bootTimer.start()
        }
    }
}
