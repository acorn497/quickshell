pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Privacy mode: one switch for "someone else can see this screen".
//
// The shell's own surfaces read `enabled` and stop naming things - what a
// notification says, what is on the clipboard, what is playing. Another
// program's window is opaque to the shell, so for those the user marks parts
// of a window (`covers`) and PrivacyCovers hides them while the mode is on:
// always from screen shares and screenshots, and with `coversOnScreen` on the
// screen itself too. PrivacyService is the unrelated capture indicator.
//
// A cover is tied to the edges of the window it was drawn on, not to the
// screen, so it follows the window around:
//   { appClass, title, left, right, width, top, bottom, height }
// Per axis two of the three are set and the third is -1: both insets for a
// part that stretches with the window, one inset and a size for a strip that
// stays as wide as it was (a sidebar). `title` narrows the cover to windows
// whose title contains it, which is how one page of a program is told from
// another; empty matches every window of the class.
Singleton {
    id: service

    property bool enabled: false
    property var covers: []
    // Off, a cover is a black box in captures only and the user keeps seeing
    // their own window.
    property bool coversOnScreen: false
    // Set while the workspace overview is up: it draws windows somewhere
    // other than where the compositor reports them.
    property bool suspended: false
    readonly property bool coversActive: enabled && !suspended && covers.length > 0

    // Rectangles to paint, in each monitor's own coordinates.
    property var rects: []
    // The previous set, kept up for lingerDuration. The compositor reports
    // where a window is going, not where it is drawn mid-animation, and a
    // workspace that was just left is still fading out.
    property var staleRects: []
    // Without repeats: each one becomes a surface of its own.
    readonly property var shownRects: {
        if (staleRects.length === 0)
            return rects;
        const all = rects.concat(staleRects);
        const seen = {};
        const result = [];
        for (let i = 0; i < all.length; i++) {
            const key = JSON.stringify(all[i]);
            if (seen[key])
                continue;
            seen[key] = true;
            result.push(all[i]);
        }
        return result;
    }
    readonly property int lingerDuration: 500
    // Nothing announces a window being dragged or a split being resized, so
    // geometry is polled, but only while a covered window is on screen.
    property bool tracking: false
    readonly property int pollInterval: 250
    property bool refreshQueued: false
    property bool picking: false
    // Selections that end this close to a window edge meant the edge.
    readonly property int edgeSnap: 8

    // Why the last pick added nothing; empty after a pick that worked or
    // was cancelled.
    property string pickMessage: ""

    signal pickStarted()
    signal pickFinished()

    function toggle() {
        enabled = !enabled;
    }

    function validAxis(start, end, size) {
        const set = value => typeof value === "number" && isFinite(value) && value >= 0;
        if (set(start) && set(end))
            return true;
        return (set(start) || set(end)) && set(size) && size > 0;
    }

    // Drops anything that is not a complete rule; settings.json is hand-editable.
    function sanitizeCovers(list) {
        const result = [];
        if (!Array.isArray(list))
            return result;

        for (let i = 0; i < list.length; i++) {
            const rule = list[i];
            if (!rule || typeof rule.appClass !== "string" || rule.appClass.length === 0)
                continue;
            if (!validAxis(rule.left, rule.right, rule.width) || !validAxis(rule.top, rule.bottom, rule.height))
                continue;
            result.push({
                "appClass": rule.appClass,
                "title": typeof rule.title === "string" ? rule.title : "",
                "left": Number(rule.left), "right": Number(rule.right), "width": Number(rule.width),
                "top": Number(rule.top), "bottom": Number(rule.bottom), "height": Number(rule.height)
            });
        }
        return result;
    }

    function removeCover(index) {
        if (index < 0 || index >= covers.length)
            return;
        const next = covers.slice();
        next.splice(index, 1);
        covers = next;
    }

    function setCoverTitle(index, title) {
        if (index < 0 || index >= covers.length || covers[index].title === title)
            return;
        const next = covers.slice();
        next[index] = Object.assign({}, next[index], { "title": title });
        covers = next;
    }

    function describeAxis(start, end, size, startName, endName, fullName, sizeName) {
        if (start >= 0 && end >= 0)
            return start === 0 && end === 0 ? fullName : startName + " " + start + " to " + endName + " " + end;
        const offset = start >= 0 ? start : end;
        const edge = start >= 0 ? startName : endName;
        return size + " " + sizeName + (offset === 0 ? " at the " + edge : ", " + offset + " from the " + edge);
    }

    function describe(rule) {
        if (!rule)
            return "";
        return describeAxis(rule.left, rule.right, rule.width, "left", "right", "full width", "wide")
            + " · " + describeAxis(rule.top, rule.bottom, rule.height, "top", "bottom", "full height", "tall");
    }

    function matches(rule, client) {
        const wanted = rule.appClass.toLowerCase();
        if (String(client["class"] || "").toLowerCase() !== wanted && String(client.initialClass || "").toLowerCase() !== wanted)
            return false;
        return rule.title.length === 0 || String(client.title || "").toLowerCase().indexOf(rule.title.toLowerCase()) >= 0;
    }

    // [offset, length] of a rule's span along a window side of `extent`.
    function axisSpan(start, end, size, extent) {
        const from = start >= 0 ? start : extent - end - size;
        const to = start >= 0 && end >= 0 ? extent - end : from + size;
        const low = Math.max(0, Math.min(extent, from));
        return [low, Math.max(0, Math.min(extent, to)) - low];
    }

    function axisFromSelection(from, to, extent) {
        let before = Math.max(0, Math.round(from));
        let after = Math.max(0, Math.round(extent - to));
        if (before < edgeSnap)
            before = 0;
        if (after < edgeSnap)
            after = 0;

        const length = extent - before - after;
        // More than half the side reads as "this part of the layout", which
        // grows with the window; less reads as a strip of its own width.
        if (length * 2 > extent)
            return { "start": before, "end": after, "size": -1 };
        return before <= after ? { "start": before, "end": -1, "size": length } : { "start": -1, "end": after, "size": length };
    }

    function clientRect(client) {
        return { "x": client.at[0], "y": client.at[1], "width": client.size[0], "height": client.size[1] };
    }

    function ruleRect(rule, client) {
        const horizontal = axisSpan(rule.left, rule.right, rule.width, client.size[0]);
        const vertical = axisSpan(rule.top, rule.bottom, rule.height, client.size[1]);
        return { "x": client.at[0] + horizontal[0], "y": client.at[1] + vertical[0], "width": horizontal[1], "height": vertical[1] };
    }

    // What is left of `pieces` once `hole` is cut out of each.
    function subtract(pieces, hole) {
        const result = [];
        for (let i = 0; i < pieces.length; i++) {
            const piece = pieces[i];
            const left = Math.max(piece.x, hole.x);
            const top = Math.max(piece.y, hole.y);
            const right = Math.min(piece.x + piece.width, hole.x + hole.width);
            const bottom = Math.min(piece.y + piece.height, hole.y + hole.height);
            if (left >= right || top >= bottom) {
                result.push(piece);
                continue;
            }
            if (top > piece.y)
                result.push({ "x": piece.x, "y": piece.y, "width": piece.width, "height": top - piece.y });
            if (bottom < piece.y + piece.height)
                result.push({ "x": piece.x, "y": bottom, "width": piece.width, "height": piece.y + piece.height - bottom });
            if (left > piece.x)
                result.push({ "x": piece.x, "y": top, "width": left - piece.x, "height": bottom - top });
            if (right < piece.x + piece.width)
                result.push({ "x": right, "y": top, "width": piece.x + piece.width - right, "height": bottom - top });
        }
        return result;
    }

    function parseSnapshot(clientsText, monitorsText) {
        try {
            const clients = JSON.parse(clientsText);
            const monitors = JSON.parse(monitorsText);
            return Array.isArray(clients) && Array.isArray(monitors) ? { "clients": clients, "monitors": monitors } : null;
        } catch (error) {
            return null;
        }
    }

    // The windows a monitor is showing, split by what stacks over what: a
    // special workspace sits over the regular one, floating over tiled.
    function shownOn(monitor, clients) {
        const activeId = monitor.activeWorkspace ? monitor.activeWorkspace.id : 0;
        const specialId = monitor.specialWorkspace ? monitor.specialWorkspace.id : 0;
        const special = [];
        const regular = [];
        for (let i = 0; i < clients.length; i++) {
            const client = clients[i];
            if (!client.mapped || client.hidden || client.monitor !== monitor.id || !client.workspace)
                continue;
            if (specialId !== 0 && client.workspace.id === specialId)
                special.push(client);
            else if (client.pinned || client.workspace.id === activeId)
                regular.push(client);
        }
        return { "special": special, "regular": regular };
    }

    function computeRects(snapshot) {
        const result = [];
        let matched = false;
        for (let m = 0; m < snapshot.monitors.length; m++) {
            const monitor = snapshot.monitors[m];
            const shown = shownOn(monitor, snapshot.clients);
            const fullscreen = shown.regular.find(client => client.fullscreen !== 0);
            const all = shown.special.concat(shown.regular);

            for (let c = 0; c < all.length; c++) {
                const client = all[c];
                const rules = covers.filter(rule => matches(rule, client));
                if (rules.length === 0)
                    continue;

                // Only windows known to be drawn above this one are cut out.
                // Two floating windows have no order the compositor reports,
                // so there the cover wins.
                let above = [];
                if (c >= shown.special.length) {
                    if (fullscreen && fullscreen !== client && !client.floating)
                        continue;
                    above = shown.special.slice();
                    if (!client.floating && client.fullscreen === 0)
                        above = above.concat(shown.regular.filter(other => other.floating));
                }

                matched = true;
                for (let r = 0; r < rules.length; r++) {
                    let pieces = [ruleRect(rules[r], client)];
                    for (let a = 0; a < above.length; a++)
                        pieces = subtract(pieces, clientRect(above[a]));

                    for (let p = 0; p < pieces.length; p++) {
                        if (pieces[p].width <= 0 || pieces[p].height <= 0)
                            continue;
                        result.push({
                            "monitor": monitor.name,
                            "x": pieces[p].x - monitor.x, "y": pieces[p].y - monitor.y,
                            "width": pieces[p].width, "height": pieces[p].height
                        });
                    }
                }
            }
        }
        return { "rects": result, "matched": matched };
    }

    function refresh() {
        if (!coversActive)
            return;
        if (snapshotProcess.running) {
            refreshQueued = true;
            return;
        }
        snapshotProcess.exec(["/usr/bin/sh", "-c", "hyprctl -j clients; printf '\\036'; hyprctl -j monitors"]);
    }

    // An unreadable snapshot leaves the covers where they are.
    function applySnapshot(text) {
        const queued = refreshQueued;
        refreshQueued = false;
        if (!coversActive)
            return;

        const parts = String(text || "").split("\u001e");
        const snapshot = parts.length === 2 ? parseSnapshot(parts[0], parts[1]) : null;
        if (snapshot) {
            const computed = computeRects(snapshot);
            tracking = computed.matched;
            if (JSON.stringify(computed.rects) !== JSON.stringify(rects)) {
                if (rects.length > 0) {
                    staleRects = rects;
                    lingerTimer.restart();
                }
                rects = computed.rects;
            }
        }
        if (queued)
            refresh();
    }

    function startPick() {
        if (picking)
            return;
        picking = true;
        pickMessage = "";
        pickStarted();
        pickDelay.restart();
    }

    function endPick(message) {
        pickMessage = message;
        pickFinished();
    }

    function finishPick(exitCode, text) {
        picking = false;
        // slurp exits non-zero when the selection is cancelled.
        if (exitCode !== 0) {
            endPick("");
            return;
        }

        const parts = String(text || "").split("\u001e");
        const snapshot = parts.length === 3 ? parseSnapshot(parts[1], parts[2]) : null;
        const numbers = parts[0].trim().split(/\s+/).map(Number);
        if (!snapshot || numbers.length !== 4 || numbers.some(value => !isFinite(value))) {
            endPick("Could not read the selection");
            return;
        }

        const selection = { "x": numbers[0], "y": numbers[1], "width": numbers[2], "height": numbers[3] };
        const centerX = selection.x + selection.width / 2;
        const centerY = selection.y + selection.height / 2;
        const inside = client => centerX >= client.at[0] && centerX < client.at[0] + client.size[0]
            && centerY >= client.at[1] && centerY < client.at[1] + client.size[1];

        // Topmost first, as far as it can be told: special workspace, then
        // floating, then whichever had focus last.
        let target = null;
        for (let m = 0; m < snapshot.monitors.length && !target; m++) {
            const shown = shownOn(snapshot.monitors[m], snapshot.clients);
            const order = (a, b) => (b.floating ? 1 : 0) - (a.floating ? 1 : 0) || a.focusHistoryID - b.focusHistoryID;
            target = shown.special.filter(inside).sort(order)[0] || shown.regular.filter(inside).sort(order)[0] || null;
        }

        const appClass = target ? String(target["class"] || target.initialClass || "") : "";
        if (appClass.length === 0) {
            endPick("No window under the selection");
            return;
        }

        const horizontal = axisFromSelection(selection.x - target.at[0], selection.x + selection.width - target.at[0], target.size[0]);
        const vertical = axisFromSelection(selection.y - target.at[1], selection.y + selection.height - target.at[1], target.size[1]);
        if (!validAxis(horizontal.start, horizontal.end, horizontal.size) || !validAxis(vertical.start, vertical.end, vertical.size)) {
            endPick("The selection is outside the window");
            return;
        }

        covers = covers.concat([{
            "appClass": appClass, "title": "",
            "left": horizontal.start, "right": horizontal.end, "width": horizontal.size,
            "top": vertical.start, "bottom": vertical.end, "height": vertical.size
        }]);
        endPick("");
    }

    onCoversActiveChanged: {
        if (coversActive) {
            refresh();
            return;
        }
        lingerTimer.stop();
        rects = [];
        staleRects = [];
        tracking = false;
    }
    onCoversChanged: refresh()

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            service.refresh();
        }
    }

    Timer {
        interval: service.pollInterval
        repeat: true
        running: service.coversActive && service.tracking
        onTriggered: service.refresh()
    }

    Timer {
        id: lingerTimer

        interval: service.lingerDuration
        onTriggered: service.staleRects = []
    }

    // The settings popup holds a focus grab; it has to be gone before slurp
    // takes the pointer. slurp reads predefined boxes from a stdin that is not
    // a terminal and waits for it to close before showing anything, and
    // Process leaves its pipe open, hence /dev/null.
    Timer {
        id: pickDelay

        interval: 250
        onTriggered: pickProcess.exec(["/usr/bin/sh", "-c",
            "selection=$(/usr/bin/slurp -f '%x %y %w %h' </dev/null) || exit 1; printf '%s\\036' \"$selection\"; hyprctl -j clients; printf '\\036'; hyprctl -j monitors"])
    }

    Process {
        id: snapshotProcess

        onExited: service.applySnapshot(snapshotStdout.text)
        stdout: StdioCollector {
            id: snapshotStdout

            waitForEnd: true
        }
    }

    Process {
        id: pickProcess

        onExited: function(exitCode) {
            service.finishPick(exitCode, pickStdout.text);
        }
        stdout: StdioCollector {
            id: pickStdout

            waitForEnd: true
        }
    }
}
