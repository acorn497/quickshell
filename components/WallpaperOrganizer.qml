import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Wallpaper Organizer ("Light Table"): fullscreen overlay shell, plan model and desk. The step views
// are separate files loaded over the table (see plans/wallpaper-organizer-implementation.md). Everything
// is laid out on a fixed 1920x1080 stage that is scaled to fit the window. View-local coordinates are the
// mockup's page coordinates minus the table origin (64, 72).
PanelWindow {
    id: organizer

    // ---- public API ------------------------------------------------------
    // `open` is true from show() until the closing animation has finished.
    property bool open: false
    property string currentPath: ""
    // The desk is dark in every colour scheme (like the lock screen), so these are fixed, not themed.
    property color textColor: "#F2F5F7"
    property color mutedTextColor: Qt.alpha("#F2F5F7", 0.7)
    property color accentColor: "#bae9ff"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"
    property string monoFamily: "SF Mono"

    signal englishInputRequested()

    function toggle() {
        if (open)
            close();
        else
            show();
    }

    // ---- state machine ---------------------------------------------------
    // closed, opening, scan, summary, clean, sort, triage, name, confirm, applying, done, closing
    property string orgState: "closed"
    property string headerText: ""                  // views assign their counter, StyledText allowed
    property string notice: ""
    property bool scanned: false
    property real lit: 0
    property real roomOpacity: 0
    property string cleanStart: ""                  // Summary sets identical|near|lowres|broken before go("clean"); Clean reads and resets it
    property var viewMemory: ({})                   // views may park their position here between visits
    readonly property var view: viewLoader.item

    // ---- plan model ------------------------------------------------------
    property var report: WallpaperOrganizerService.report
    property int planRevision: 0
    property var rejected: ({})                     // path -> true
    property var boxOf: ({})                        // path -> box name
    property var boxes: defaultBoxes.slice()
    property string nameTemplate: "folder"          // "folder" | "tonehue" | "keep"
    property var undoStack: []
    property var imageMap: ({})
    property var counts: ({})
    property int rejectTotal: 0
    property int reportSerial: 0
    property bool naming: false

    readonly property var defaultBoxes: ["Night", "Cool", "Green", "Mono", "Warm", "Pastel", "Violet", "Mixed"]
    readonly property var defaultInbox: ["", "hyprland_wallpapers", "New Folder"]
    readonly property var stepLabels: ["Scan", "Clean", "Sort", "Triage", "Name", "Apply"]
    readonly property var hueNames: ["red", "orange", "yellow", "green", "cyan", "blue", "purple", "pink"]
    readonly property real tableX: Tokens.wallpaperOrganizerTableX
    readonly property real tableY: Tokens.wallpaperOrganizerTableY
    readonly property real tableW: Tokens.wallpaperOrganizerTableWidth
    readonly property real tableH: Tokens.wallpaperOrganizerTableHeight
    readonly property bool deskOn: ["clean", "sort", "triage", "name", "confirm", "applying", "done"].indexOf(orgState) >= 0
    readonly property color inkColor: "#3B3426"

    property var _seeded: null
    // Memo for inboxPaths()/nameMap(). Mutated in place on purpose: those functions run inside bindings,
    // and assigning a notifying property there is a binding loop.
    readonly property var memo: ({ inboxKey: "", inbox: [], nameKey: "", names: ({}) })
    property string _viewFile: ""

    // apply bookkeeping
    property int lidsClosed: 0
    property bool lidsFinished: false
    property bool resultReady: false
    property bool resultOk: false
    property string resultError: ""
    property int movedCount: 0
    property int trashedCount: 0
    property bool undoing: false
    property bool undone: false

    // ---- window ----------------------------------------------------------
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: open
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-wallpaper-organizer"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // ---- navigation ------------------------------------------------------
    function stepOf(state) {
        switch (state) {
        case "scan": return 0;
        case "summary":
        case "clean": return 1;
        case "sort": return 2;
        case "triage": return 3;
        case "name": return 4;
        case "confirm":
        case "applying":
        case "done": return 5;
        }
        return -1;
    }

    function viewFileFor(state) {
        switch (state) {
        case "scan": return "WallpaperOrganizerScanView.qml";
        case "summary": return "WallpaperOrganizerSummaryView.qml";
        case "clean": return "WallpaperOrganizerCleanView.qml";
        case "sort": return "WallpaperOrganizerSortView.qml";
        case "triage": return "WallpaperOrganizerTriageView.qml";
        case "name":
        case "confirm":
        case "applying": return "WallpaperOrganizerNameView.qml";
        }
        return "";
    }

    function syncView() {
        const file = viewFileFor(orgState);
        if (file === _viewFile)
            return;
        _viewFile = file;
        if (file === "")
            viewLoader.source = "";
        else
            viewLoader.setSource(Qt.resolvedUrl(file), { organizer: organizer });
    }

    function setLit(value, duration) {
        litAnim.stop();
        if (duration <= 0 || Math.abs(lit - value) < 0.001) {
            lit = value;
            return;
        }
        litAnim.to = value;
        litAnim.duration = duration;
        litAnim.start();
    }

    function go(next) {
        if (orgState === next)
            return;
        notice = "";
        headerText = "";
        if (next === "scan") {
            scanned = false;
            WallpaperOrganizerService.scan();
        }
        if (next === "applying")
            setLit(0, Tokens.wallpaperOrganizerLightSlowDuration);
        else if (next !== "done" && next !== "closing" && next !== "opening")
            setLit(1, Tokens.wallpaperOrganizerLightDuration);
        orgState = next;
        syncView();
    }

    function back() {
        switch (orgState) {
        case "scan":
        case "summary":
        case "done": close(); break;
        case "clean": go("summary"); break;
        case "sort": go("clean"); break;
        case "triage": go("sort"); break;
        case "name": go("triage"); break;
        case "confirm": go("name"); break;
        }
    }

    function jumpToStep(index) {
        if (!scanned || ["summary", "clean", "sort", "triage", "name", "confirm"].indexOf(orgState) < 0)
            return;
        const targets = ["summary", "clean", "sort", "triage", "name", "confirm"];
        go(targets[index]);
    }

    function resetSession() {
        openAnim.stop();
        closeAnim.stop();
        lidTimer.stop();
        lidSettle.stop();
        rejected = ({});
        boxOf = ({});
        boxes = defaultBoxes.slice();
        nameTemplate = "folder";
        undoStack = [];
        imageMap = ({});
        _seeded = null;
        naming = false;
        notice = "";
        headerText = "";
        scanned = false;
        viewMemory = ({});
        lidsClosed = 0;
        lidsFinished = false;
        resultReady = false;
        undoing = false;
        undone = false;
        recount();
        planRevision++;
    }

    function show() {
        if (open)
            return;
        resetSession();
        orgState = "opening";
        syncView();
        lit = 0;
        roomOpacity = 0;
        open = true;
        englishInputRequested();
        openAnim.restart();
        reclaimFocus();
    }

    function close() {
        if (!open || orgState === "closing" || orgState === "applying")
            return;
        if (orgState === "opening") {
            closeImmediately();
            return;
        }
        openAnim.stop();
        litAnim.stop();
        orgState = "closing";
        syncView();
        closeAnim.restart();
    }

    function closeImmediately() {
        if (!open)
            return;
        finishClose();
    }

    function finishClose() {
        openAnim.stop();
        closeAnim.stop();
        litAnim.stop();
        lidTimer.stop();
        lidSettle.stop();
        completeClose();
    }

    function completeClose() {
        orgState = "closed";
        syncView();
        open = false;
        roomOpacity = 0;
        lit = 0;
        naming = false;
    }

    function reclaimFocus() {
        keyTarget.forceActiveFocus();
    }

    // ---- plan model ------------------------------------------------------
    function imageFor(path) {
        return imageMap[path] || null;
    }

    function recount() {
        const next = {};
        for (const path in boxOf)
            next[boxOf[path]] = (next[boxOf[path]] || 0) + 1;
        counts = next;
        rejectTotal = Object.keys(rejected).length;
    }

    function commit(newRejected, newBoxOf, entry) {
        if (entry && entry.length > 0)
            undoStack = undoStack.concat([entry]).slice(-200);
        rejected = newRejected;
        boxOf = newBoxOf;
        recount();
        planRevision++;
    }

    function ensurePlan() {
        const data = WallpaperOrganizerService.report;
        if (!data || data === _seeded)
            return;
        _seeded = data;
        const map = {};
        (data.images || []).forEach(record => { map[record.path] = record; });
        imageMap = map;
        reportSerial++;
        // Exact duplicates arrive decided: every non-keeper is X'd. Low-res and broken wait for Enter.
        const seeded = {};
        (data.exactDupes || []).forEach(group => (group.others || []).forEach(path => {
            const record = map[path];
            if (record && !record.protected && path !== currentPath)
                seeded[path] = true;
        }));
        undoStack = [];
        rejected = seeded;
        boxOf = ({});
        recount();
        planRevision++;
    }

    function inboxFolders() {
        const configured = Preferences.wallpaperOrganizerInbox;
        return Array.isArray(configured) ? configured : defaultInbox;
    }

    function inboxPaths() {
        void planRevision;
        void reportSerial;
        const folders = inboxFolders();
        const key = planRevision + "|" + reportSerial + "|" + folders.join("\u0001");
        if (key === memo.inboxKey)
            return memo.inbox;
        const out = [];
        const images = report ? (report.images || []) : [];
        for (let i = 0; i < images.length; i++) {
            const record = images[i];
            if (record.protected || record.broken || rejected[record.path])
                continue;
            if (folders.indexOf(record.folder) < 0)
                continue;
            out.push(record.path);
        }
        memo.inboxKey = key;
        memo.inbox = out;
        return out;
    }

    // Clean items share slides (look-alike pairs overlap, exact copies show up in pairs). This records
    // path -> key of the clean item whose decision X'd it; a slide already headed for the bin because of
    // some other decision takes its item out of the comparison.
    function cleanOwners() {
        if (!viewMemory.cleanOwner)
            viewMemory.cleanOwner = {};
        return viewMemory.cleanOwner;
    }

    function cleanKey(kind, paths) {
        return kind + ":" + paths.join("|");
    }

    function cleanSettled(kind, paths) {
        void planRevision;
        if (kind === "identical")
            return false;
        const owner = cleanOwners();
        const key = cleanKey(kind, paths);
        return paths.some(path => rejected[path] && owner[path] !== key);
    }

    function setRejected(path, on) {
        const record = imageFor(path);
        if (!record)
            return false;
        if (on && (record.protected || path === currentPath))
            return false;
        const was = !!rejected[path];
        const prevBox = boxOf[path] || "";
        if (was === !!on && (!on || prevBox === ""))
            return true;
        const nextRejected = Object.assign({}, rejected);
        const nextBox = Object.assign({}, boxOf);
        if (on) {
            nextRejected[path] = true;
            delete nextBox[path];
        } else {
            delete nextRejected[path];
        }
        commit(nextRejected, nextBox, [{ path: path, rej: was, box: prevBox }]);
        return true;
    }

    function setBox(path, name) {
        const record = imageFor(path);
        if (!record || record.protected || record.broken)
            return false;
        if (name !== "" && boxes.indexOf(name) < 0)
            return false;
        const was = !!rejected[path];
        const prevBox = boxOf[path] || "";
        if (!was && prevBox === name)
            return true;
        const nextRejected = Object.assign({}, rejected);
        const nextBox = Object.assign({}, boxOf);
        delete nextRejected[path];
        if (name === "")
            delete nextBox[path];
        else
            nextBox[path] = name;
        commit(nextRejected, nextBox, [{ path: path, rej: was, box: prevBox }]);
        return true;
    }

    function acceptRow(boxName) {
        const nextBox = Object.assign({}, boxOf);
        const entry = [];
        inboxPaths().forEach(path => {
            if (boxOf[path])
                return;
            const record = imageFor(path);
            if (record && record.proposedFolder === boxName) {
                nextBox[path] = boxName;
                entry.push({ path: path, rej: false, box: "" });
            }
        });
        if (entry.length > 0)
            commit(rejected, nextBox, entry);
        return entry.length;
    }

    function addBox(name) {
        const clean = (name || "").trim();
        if (clean.length === 0 || clean.length > 18 || boxes.length >= Tokens.wallpaperOrganizerMaxBoxes)
            return false;
        if (clean.indexOf("/") >= 0 || clean.charAt(0) === ".")
            return false;
        if (boxes.some(existing => existing.toLowerCase() === clean.toLowerCase()))
            return false;
        boxes = boxes.concat([clean]);
        planRevision++;
        return true;
    }

    function undoLast() {
        if (undoStack.length === 0)
            return false;
        const entry = undoStack[undoStack.length - 1];
        const nextRejected = Object.assign({}, rejected);
        const nextBox = Object.assign({}, boxOf);
        entry.forEach(item => {
            if (item.rej)
                nextRejected[item.path] = true;
            else
                delete nextRejected[item.path];
            if (item.box)
                nextBox[item.path] = item.box;
            else
                delete nextBox[item.path];
        });
        undoStack = undoStack.slice(0, -1);
        rejected = nextRejected;
        boxOf = nextBox;
        recount();
        planRevision++;
        return true;
    }

    function boxCount(name) {
        void planRevision;
        return counts[name] || 0;
    }

    function rejectCount() {
        void planRevision;
        return rejectTotal;
    }

    function addTag(path, tag) {
        const record = imageFor(path);
        const clean = (tag || "").trim().toLowerCase();
        if (!record || !record.md5 || clean.length === 0)
            return false;
        const list = (WallpaperOrganizerService.tagsFor(record.md5) || []).slice();
        if (list.indexOf(clean) < 0) {
            list.push(clean);
            WallpaperOrganizerService.setTags(record.md5, list);
        }
        return true;
    }

    function removeTag(path, tag) {
        const record = imageFor(path);
        if (!record || !record.md5)
            return false;
        const list = (WallpaperOrganizerService.tagsFor(record.md5) || []).filter(existing => existing !== tag);
        WallpaperOrganizerService.setTags(record.md5, list);
        return true;
    }

    function toneOf(record) {
        const tags = record.autoTags || [];
        return tags.indexOf("dark") >= 0 ? "dark" : tags.indexOf("light") >= 0 ? "light" : "mid";
    }

    function hueOf(record) {
        const found = (record.autoTags || []).find(tag => hueNames.indexOf(tag) >= 0);
        return found || "mixed";
    }

    function extensionOf(name) {
        const dot = name.lastIndexOf(".");
        return dot > 0 ? name.substring(dot).toLowerCase() : "";
    }

    // Names are planned for every boxed slide in one pass so numbering and collision suffixes stay stable.
    function nameMap() {
        void planRevision;
        void reportSerial;
        const key = planRevision + "|" + reportSerial + "|" + nameTemplate;
        if (key === memo.nameKey)
            return memo.names;
        const images = report ? (report.images || []) : [];
        const used = {};
        const highest = {};
        images.forEach(record => {
            (used[record.folder] = used[record.folder] || {})[record.name.toLowerCase()] = true;
            const match = /^(.*)-(\d{3,})\.[^.]+$/.exec(record.name);
            if (match) {
                const slot = record.folder + "\u0000" + match[1].toLowerCase();
                highest[slot] = Math.max(highest[slot] || 0, parseInt(match[2], 10));
            }
        });
        const result = {};
        images.forEach(record => {
            const box = boxOf[record.path];
            if (!box || rejected[record.path])
                return;
            const taken = used[box] = used[box] || {};
            const ext = extensionOf(record.name);
            let stem;
            let base;
            if (nameTemplate === "keep") {
                base = record.name.indexOf(".") > 0 ? record.name.substring(0, record.name.lastIndexOf(".")) : record.name;
                stem = base;
            } else {
                const prefix = nameTemplate === "tonehue" ? toneOf(record) + "-" + hueOf(record) : box.toLowerCase();
                const slot = box + "\u0000" + prefix.toLowerCase();
                const next = (highest[slot] || 0) + 1;
                highest[slot] = next;
                base = prefix + "-" + String(next).padStart(3, "0");
                stem = base;
            }
            let candidate = stem + ext;
            for (let n = 2; taken[candidate.toLowerCase()]; n++)
                candidate = base + "-" + n + ext;
            taken[candidate.toLowerCase()] = true;
            result[record.path] = candidate;
        });
        memo.nameKey = key;
        memo.names = result;
        return result;
    }

    function newNameFor(path) {
        const planned = nameMap()[path];
        if (planned)
            return planned;
        const record = imageFor(path);
        return record ? record.name : path.substring(path.lastIndexOf("/") + 1);
    }

    function buildOps() {
        const ops = [];
        if (!report)
            return ops;
        const root = String(report.root || "").replace(/\/+$/, "");
        const names = nameMap();
        (report.images || []).forEach(record => {
            const path = record.path;
            if (rejected[path]) {
                if (path !== currentPath && !record.protected)
                    ops.push({ op: "trash", from: path });
            } else if (boxOf[path] && names[path]) {
                ops.push({ op: "move", from: path, to: root + "/" + boxOf[path] + "/" + names[path] });
            }
        });
        return ops;
    }

    function planSummary() {
        const ops = buildOps();
        let move = 0;
        let reject = 0;
        let rename = 0;
        ops.forEach(op => {
            if (op.op === "trash") {
                reject++;
            } else {
                move++;
                const record = imageFor(op.from);
                if (record && op.to.substring(op.to.lastIndexOf("/") + 1) !== record.name)
                    rename++;
            }
        });
        return { move: move, reject: reject, rename: rename };
    }

    function readyText() {
        void planRevision;
        let total = movedCount + trashedCount;
        if (orgState === "confirm") {
            const summary = planSummary();
            total = summary.move + summary.reject;
        }
        return "<b><font color=\"" + textColor + "\">" + total + "</font></b> slides ready";
    }

    function confirmApply() {
        if (orgState !== "confirm" || WallpaperOrganizerService.busy)
            return;
        const ops = buildOps();
        if (ops.length === 0) {
            notice = "Nothing to apply";
            return;
        }
        const summary = planSummary();
        movedCount = summary.move;
        trashedCount = summary.reject;
        lidsClosed = 0;
        lidsFinished = false;
        resultReady = false;
        resultOk = false;
        resultError = "";
        undone = false;
        go("applying");
        lidTimer.restart();
        WallpaperOrganizerService.apply(ops);
    }

    function maybeFinishApply() {
        if (orgState !== "applying" || !lidsFinished || !resultReady)
            return;
        // A partial apply already moved files, so the plan no longer matches the disk: show the result
        // with Undo instead of returning to a plan that would fail validation.
        if (resultOk || movedCount + trashedCount > 0) {
            go("done");
            if (!resultOk)
                notice = "Apply stopped part way: " + (resultError.length > 0 ? resultError : "unknown error");
        } else {
            lidsClosed = 0;
            go("name");
            notice = "Apply failed: " + (resultError.length > 0 ? resultError : "unknown error");
        }
    }

    function undoApplied() {
        if (orgState !== "done" || undone || undoing || WallpaperOrganizerService.busy)
            return;
        undoing = true;
        WallpaperOrganizerService.undo();
    }

    // ---- desk geometry ---------------------------------------------------
    readonly property int boxSlots: boxes.length + (naming ? 1 : 0)
    readonly property real boxGap: boxSlots > 1 ? Math.min(Tokens.wallpaperOrganizerBoxGap, (Tokens.wallpaperOrganizerBinX - 88 - boxSlots * Tokens.wallpaperOrganizerBoxWidth) / (boxSlots - 1)) : 0
    readonly property real boxRowWidth: boxSlots * Tokens.wallpaperOrganizerBoxWidth + Math.max(0, boxSlots - 1) * boxGap
    readonly property real boxRowX: Math.min((Tokens.wallpaperOrganizerStageWidth - boxRowWidth) / 2, Tokens.wallpaperOrganizerBinX - 24 - boxRowWidth)

    function boxX(index) {
        return boxRowX + index * (Tokens.wallpaperOrganizerBoxWidth + boxGap);
    }

    // Window coordinates of a box's centre; "__reject" is the bin.
    function boxCentre(name) {
        let x = Tokens.wallpaperOrganizerStageWidth / 2;
        let y = Tokens.wallpaperOrganizerBoxY + Tokens.wallpaperOrganizerBoxHeight / 2;
        if (name === "__reject") {
            x = Tokens.wallpaperOrganizerBinX + Tokens.wallpaperOrganizerBinWidth / 2;
            y = Tokens.wallpaperOrganizerBoxY + Tokens.wallpaperOrganizerBinHeight / 2;
        } else {
            const index = boxes.indexOf(name);
            if (index >= 0)
                x = boxX(index) + Tokens.wallpaperOrganizerBoxWidth / 2;
        }
        return stage.mapToItem(null, x, y);
    }

    function beginNewBox() {
        if (boxes.length >= Tokens.wallpaperOrganizerMaxBoxes || naming)
            return false;
        naming = true;
        englishInputRequested();
        newBoxInput.text = "";
        newBoxInput.forceActiveFocus();
        return true;
    }

    function commitNewBox() {
        if (!naming)
            return;
        addBox(newBoxInput.text);
        naming = false;
        reclaimFocus();
    }

    // ---- keys ------------------------------------------------------------
    function handleKey(event) {
        const key = event.key;
        if (orgState === "opening") {
            if (key === Qt.Key_Escape)
                closeImmediately();
            event.accepted = true;
            return;
        }
        if (orgState === "closing" || orgState === "applying" || orgState === "closed") {
            event.accepted = true;
            return;
        }
        if (key === Qt.Key_Escape) {
            back();
            event.accepted = true;
            return;
        }
        if (orgState === "confirm") {
            if (key === Qt.Key_Return || key === Qt.Key_Enter)
                confirmApply();
            event.accepted = true;
            return;
        }
        if (orgState === "done") {
            if (key === Qt.Key_U)
                undoApplied();
            else if (key === Qt.Key_Return || key === Qt.Key_Enter)
                close();
            event.accepted = true;
            return;
        }
        const current = viewLoader.item;
        if (current && typeof current.handleKey === "function" && current.handleKey(event))
            event.accepted = true;
    }

    // ---- reactions -------------------------------------------------------
    onReportChanged: ensurePlan()
    onOrgStateChanged: syncView()

    // Test hook: steps can't be reached without typing, so `quickshell ipc call organizer jump sort`
    // jumps an open, scanned organizer to a step. It never applies anything.
    IpcHandler {
        target: "organizer"

        function jump(state: string): string {
            if (!organizer.open || !organizer.scanned)
                return "not ready";
            if (["summary", "clean", "sort", "triage", "name"].indexOf(state) < 0)
                return "unknown step";
            organizer.go(state);
            return organizer.orgState;
        }
    }

    Connections {
        target: WallpaperOrganizerService

        function onScanFinished() {
            organizer.ensurePlan();
            organizer.scanned = true;
        }

        function onScanningChanged() {
            const service = WallpaperOrganizerService;
            if (organizer.orgState === "scan" && !service.scanning && !organizer.scanned && service.lastError.length > 0)
                organizer.notice = "Scan failed: " + service.lastError;
        }

        function onApplyFinished(ok, pathMap, trashed) {
            if (organizer.orgState !== "applying")
                return;
            organizer.resultReady = true;
            organizer.resultOk = ok;
            organizer.movedCount = Object.keys(pathMap || {}).length;
            organizer.trashedCount = (trashed || []).length;
            organizer.resultError = ok ? "" : WallpaperOrganizerService.lastError;
            organizer.maybeFinishApply();
        }

        function onUndoFinished(ok) {
            if (!organizer.undoing)
                return;
            organizer.undoing = false;
            if (ok)
                organizer.undone = true;
            else
                organizer.notice = "Undo failed: " + WallpaperOrganizerService.lastError;
        }
    }

    NumberAnimation {
        id: litAnim
        target: organizer
        property: "lit"
        easing.type: Easing.Linear
    }

    SequentialAnimation {
        id: openAnim

        ParallelAnimation {
            NumberAnimation {
                target: organizer
                property: "roomOpacity"
                from: 0
                to: 1
                duration: Tokens.wallpaperOrganizerRoomFadeDuration
            }
            SequentialAnimation {
                PauseAnimation { duration: Tokens.wallpaperOrganizerFlickerDuration * 0.29 }
                NumberAnimation { target: organizer; property: "lit"; to: 1; duration: Tokens.wallpaperOrganizerFlickerDuration * 0.12 }
                NumberAnimation { target: organizer; property: "lit"; to: 0.15; duration: Tokens.wallpaperOrganizerFlickerDuration * 0.14 }
                NumberAnimation { target: organizer; property: "lit"; to: 1; duration: Tokens.wallpaperOrganizerFlickerDuration * 0.14 }
                NumberAnimation { target: organizer; property: "lit"; to: 0.3; duration: Tokens.wallpaperOrganizerFlickerDuration * 0.12 }
                NumberAnimation { target: organizer; property: "lit"; to: 1; duration: Tokens.wallpaperOrganizerFlickerDuration * 0.19 }
            }
        }
        ScriptAction { script: organizer.go("scan") }
    }

    SequentialAnimation {
        id: closeAnim

        NumberAnimation {
            target: organizer
            property: "lit"
            to: 0
            duration: Tokens.wallpaperOrganizerCloseLightsDuration
        }
        NumberAnimation {
            target: organizer
            property: "roomOpacity"
            to: 0
            duration: Tokens.wallpaperOrganizerRoomFadeDuration
        }
        ScriptAction { script: organizer.completeClose() }
    }

    // Lids drop one box at a time; the settle timer waits for the last one before the result may show.
    Timer {
        id: lidTimer
        interval: Tokens.wallpaperOrganizerLidStagger
        repeat: true
        onTriggered: {
            organizer.lidsClosed++;
            if (organizer.lidsClosed >= organizer.boxes.length) {
                stop();
                lidSettle.restart();
            }
        }
    }

    Timer {
        id: lidSettle
        interval: Tokens.wallpaperOrganizerLidDuration + Tokens.wallpaperOrganizerLidStagger
        onTriggered: {
            organizer.lidsFinished = true;
            organizer.maybeFinishApply();
        }
    }

    // ---- scene -----------------------------------------------------------
    Item {
        id: keyTarget
        anchors.fill: parent
        focus: organizer.open
        Keys.onPressed: event => organizer.handleKey(event)
    }

    Item {
        id: room
        anchors.fill: parent
        opacity: organizer.roomOpacity

        Rectangle {
            anchors.fill: parent
            color: "#0D0E10"
        }

        Shape {
            anchors.fill: parent
            ShapePath {
                strokeColor: "transparent"
                fillGradient: RadialGradient {
                    centerX: 0
                    centerY: 0
                    centerRadius: 100
                    focalX: 0
                    focalY: 0
                    GradientStop { position: 0; color: "#1A463018" }
                    GradientStop { position: 0.7; color: "#00463018" }
                }
                fillTransform: Qt.matrix4x4(organizer.width * 0.7 / 100, 0, 0, organizer.width / 2,
                                            0, organizer.height * 0.6 / 100, 0, organizer.height * 0.42,
                                            0, 0, 1, 0,
                                            0, 0, 0, 1)
                PathRectangle { x: 0; y: 0; width: organizer.width; height: organizer.height }
            }
        }

        Item {
            id: stage
            width: Tokens.wallpaperOrganizerStageWidth
            height: Tokens.wallpaperOrganizerStageHeight
            x: (organizer.width - width) / 2
            y: (organizer.height - height) / 2
            scale: Math.max(0.01, Math.min(organizer.width / width, organizer.height / height))
            transformOrigin: Item.Center

            // ---- header ----
            Item {
                id: header
                x: 64
                y: 20
                width: 1792
                height: 40

                Row {
                    spacing: 24

                    Repeater {
                        model: organizer.stepLabels

                        delegate: Item {
                            id: railButton
                            required property int index
                            required property string modelData
                            readonly property int current: organizer.stepOf(organizer.orgState)
                            readonly property bool finished: organizer.orgState === "done" || (current >= 0 && index < current)
                            readonly property bool active: !finished && index === current

                            width: railLabel.implicitWidth
                            height: header.height

                            Text {
                                id: railLabel
                                anchors.verticalCenter: parent.verticalCenter
                                text: railButton.modelData
                                font.family: organizer.textFamily
                                font.pixelSize: 13
                                color: railButton.active ? organizer.textColor : Qt.alpha(organizer.textColor, railButton.finished ? 0.7 : 0.45)
                                Behavior on color { ColorAnimation { duration: Tokens.durMedium } }
                            }

                            Rectangle {
                                visible: railButton.active
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 4
                                height: 2
                                radius: 1
                                color: organizer.accentColor
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: organizer.jumpToStep(railButton.index)
                            }
                        }
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 16

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.StyledText
                        font.family: organizer.textFamily
                        font.pixelSize: 13
                        color: Qt.alpha(organizer.textColor, 0.45)
                        linkColor: organizer.textColor
                        text: organizer.orgState === "confirm" || organizer.orgState === "applying" || organizer.orgState === "done" ? organizer.readyText() : organizer.headerText
                    }

                    Rectangle {
                        width: 36
                        height: 36
                        radius: 18
                        color: closeArea.containsMouse ? Qt.alpha(organizer.textColor, 0.12) : Qt.alpha(organizer.textColor, 0.06)

                        SvgIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            iconName: "x"
                            iconSize: 16
                            iconColor: "#E7ECD8"
                        }

                        MouseArea {
                            id: closeArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: organizer.close()
                        }
                    }
                }
            }

            // ---- desk: boxes and bin ----
            Repeater {
                model: organizer.boxes

                delegate: WallpaperOrganizerBox {
                    required property int index
                    required property string modelData
                    x: organizer.boxX(index)
                    y: Tokens.wallpaperOrganizerBoxY
                    label: modelData
                    keyText: String(index + 1)
                    count: organizer.boxCount(modelData)
                    lidded: organizer.orgState === "done" || (organizer.orgState === "applying" && index < organizer.lidsClosed)
                    lidDelay: 0
                    seed: index + 1
                    textFamily: organizer.textFamily
                    monoFamily: organizer.monoFamily
                    opacity: organizer.deskOn ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }
            }

            WallpaperOrganizerBox {
                isBin: true
                x: Tokens.wallpaperOrganizerBinX
                y: Tokens.wallpaperOrganizerBoxY
                count: organizer.rejectCount()
                textFamily: organizer.textFamily
                monoFamily: organizer.monoFamily
                opacity: organizer.deskOn ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }

            Item {
                id: newBoxSlot
                visible: organizer.naming
                x: organizer.boxX(organizer.boxes.length)
                y: Tokens.wallpaperOrganizerBoxY
                width: Tokens.wallpaperOrganizerBoxWidth
                height: Tokens.wallpaperOrganizerBoxHeight

                Shape {
                    anchors.fill: parent
                    ShapePath {
                        strokeColor: "#52F2F5F7"
                        strokeWidth: 1.5
                        strokeStyle: ShapePath.DashLine
                        dashPattern: [4, 3]
                        fillColor: "transparent"
                        PathRectangle { x: 1; y: 1; width: newBoxSlot.width - 2; height: newBoxSlot.height - 2; radius: 5 }
                    }
                }

                Rectangle {
                    x: 12
                    y: 44
                    width: parent.width - 24
                    height: 36
                    color: "#E8DCB4"

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        verticalAlignment: Text.AlignVCenter
                        visible: newBoxInput.text.length === 0
                        text: (organizer.boxes.length + 1) + " · New box"
                        color: Qt.alpha(organizer.inkColor, 0.5)
                        font.family: organizer.textFamily
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }

                    TextInput {
                        id: newBoxInput
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        maximumLength: 18
                        color: organizer.inkColor
                        selectionColor: Qt.alpha(organizer.inkColor, 0.3)
                        font.family: organizer.textFamily
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: 0.9
                        clip: true
                        onAccepted: organizer.commitNewBox()
                        Keys.onEscapePressed: {
                            organizer.naming = false;
                            organizer.reclaimFocus();
                        }
                    }
                }
            }

            // ---- table ----
            Rectangle {
                x: 58
                y: 66
                width: 1804
                height: 792
                radius: 24
                color: "#1A1B1D"
                Rectangle {
                    x: 24
                    y: 0
                    width: parent.width - 48
                    height: 1
                    color: "#1AFFFFFF"
                }
            }

            Item {
                id: table
                x: organizer.tableX
                y: organizer.tableY
                width: organizer.tableW
                height: organizer.tableH

                Shape {
                    anchors.fill: parent
                    ShapePath {
                        strokeColor: "transparent"
                        fillGradient: RadialGradient {
                            centerX: 0
                            centerY: 0
                            centerRadius: 100
                            focalX: 0
                            focalY: 0
                            GradientStop { position: 0; color: "#F6F4EE" }
                            GradientStop { position: 1; color: "#DEDBD1" }
                        }
                        fillTransform: Qt.matrix4x4(table.width * 0.8 / 100, 0, 0, table.width / 2,
                                                    0, table.height * 0.9 / 100, 0, table.height * 0.45,
                                                    0, 0, 1, 0,
                                                    0, 0, 0, 1)
                        PathRectangle { x: 0; y: 0; width: table.width; height: table.height; radius: Tokens.wallpaperOrganizerTableRadius }
                    }
                }

                Shape {
                    id: grid
                    anchors.fill: parent
                    opacity: organizer.lit

                    function lines() {
                        const step = Tokens.wallpaperOrganizerGridStep;
                        const out = [];
                        for (let x = 0; x <= table.width; x += step)
                            out.push([Qt.point(x + 0.5, 0), Qt.point(x + 0.5, table.height)]);
                        for (let y = 0; y <= table.height; y += step)
                            out.push([Qt.point(0, y + 0.5), Qt.point(table.width, y + 0.5)]);
                        return out;
                    }

                    ShapePath {
                        strokeColor: "#0C141414"
                        strokeWidth: 1
                        fillColor: "transparent"
                        PathMultiline { paths: grid.lines() }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.wallpaperOrganizerTableRadius
                    color: "transparent"
                    border.width: 1
                    border.color: "#2E000000"
                }
                Rectangle {
                    x: 0
                    y: 0
                    width: parent.width
                    height: 24
                    radius: Tokens.wallpaperOrganizerTableRadius
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#4D000000" }
                        GradientStop { position: 1; color: "#00000000" }
                    }
                }
                Rectangle {
                    x: 0
                    y: parent.height - 24
                    width: parent.width
                    height: 24
                    radius: Tokens.wallpaperOrganizerTableRadius
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#00000000" }
                        GradientStop { position: 1; color: "#38000000" }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.wallpaperOrganizerTableRadius
                    color: "#33332F"
                    opacity: 1 - organizer.lit
                }

                Loader {
                    id: viewLoader
                    x: 0
                    y: 0
                    width: table.width
                    height: table.height
                }

                // Confirm: the Name view stays under a pale veil.
                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.wallpaperOrganizerTableRadius
                    color: "#9EF6F4EE"
                    opacity: organizer.orgState === "confirm" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Tokens.durMedium } }
                }
            }

            // ---- strips and notices ----
            WallpaperOrganizerTape {
                visible: organizer.orgState === "confirm" || organizer.orgState === "applying"
                x: Tokens.wallpaperOrganizerStageWidth / 2 - width / 2
                y: organizer.tableY + organizer.tableH / 2 - height / 2
                size: "strip"
                rotation: -1
                text: {
                    if (organizer.orgState === "applying")
                        return "Applying…";
                    const summary = organizer.planSummary();
                    return "Move " + summary.move + " · Reject " + summary.reject + " · Rename " + summary.rename + " — Enter to apply";
                }
                textFamily: organizer.textFamily
                monoFamily: organizer.monoFamily
            }

            WallpaperOrganizerTape {
                visible: organizer.notice.length > 0
                x: Tokens.wallpaperOrganizerStageWidth / 2 - width / 2
                y: organizer.tableY + 28
                size: "big"
                rotation: 1
                text: organizer.notice
                plain: true
                textFamily: organizer.textFamily
                monoFamily: organizer.monoFamily
            }

            // ---- done card ----
            Rectangle {
                id: doneCard
                visible: organizer.orgState === "done"
                x: Tokens.wallpaperOrganizerStageWidth / 2 - width / 2
                y: organizer.tableY + organizer.tableH / 2 - height / 2
                width: 480
                height: doneColumn.implicitHeight + 56
                radius: 14
                color: "#E0121316"
                border.width: 1
                border.color: "#14F2F5F7"

                readonly property int total: organizer.movedCount + organizer.trashedCount
                readonly property string summaryLine: {
                    const parts = [];
                    if (organizer.movedCount > 0)
                        parts.push(organizer.movedCount + " sorted into boxes");
                    if (organizer.trashedCount > 0)
                        parts.push(organizer.trashedCount + " moved to trash");
                    return parts.join(" · ");
                }

                Column {
                    id: doneColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 28
                    spacing: 6

                    Text {
                        text: organizer.undoing ? "Restoring…" : (organizer.undone ? "Restored " + doneCard.total + " wallpapers" : "Organized " + doneCard.total + " wallpapers")
                        color: organizer.textColor
                        font.family: organizer.titleFamily
                        font.pixelSize: 22
                        font.weight: Font.DemiBold
                    }

                    Text {
                        text: organizer.undone ? "Everything is back where it was." : doneCard.summaryLine
                        color: organizer.mutedTextColor
                        font.family: organizer.textFamily
                        font.pixelSize: 13
                    }

                    Item { width: 1; height: 12 }

                    Row {
                        spacing: 10

                        Rectangle {
                            visible: !organizer.undone
                            width: undoRow.implicitWidth + 24
                            height: 36
                            radius: 18
                            opacity: organizer.undoing ? 0.5 : 1
                            color: undoArea.containsMouse ? Qt.alpha(organizer.textColor, 0.14) : Qt.alpha(organizer.textColor, 0.08)

                            Row {
                                id: undoRow
                                anchors.centerIn: parent
                                spacing: 8
                                SvgIcon {
                                    iconName: "rotate-ccw"
                                    iconSize: 16
                                    iconColor: organizer.textColor
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Undo"
                                    color: organizer.textColor
                                    font.family: organizer.textFamily
                                    font.pixelSize: 13
                                }
                            }

                            MouseArea {
                                id: undoArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: organizer.undoApplied()
                            }
                        }

                        Rectangle {
                            width: closeLabel.implicitWidth + 32
                            height: 36
                            radius: 18
                            color: closeCardArea.containsMouse ? Qt.alpha(organizer.textColor, 0.14) : Qt.alpha(organizer.textColor, 0.08)

                            Text {
                                id: closeLabel
                                anchors.centerIn: parent
                                text: "Close"
                                color: organizer.textColor
                                font.family: organizer.textFamily
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: closeCardArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: organizer.close()
                            }
                        }
                    }
                }
            }
        }
    }
}
