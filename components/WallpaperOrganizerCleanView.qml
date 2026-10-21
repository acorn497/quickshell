import QtQuick

// Clean step: one queue item at a time, in the order identical groups, look-alike pairs, too-small
// images, broken files. Decisions go straight into the organizer's plan (setRejected / addTag).
Item {
    id: root

    property var organizer: null

    property var queue: []
    property int step: 0
    property bool busy: false
    property bool ready: false
    // Identical group: index of the circled copy. Look-alike pair: null | "A" | "B" | "both" | "variant".
    property int keeper: 0
    property var pairChoice: null
    property bool singleKeep: false
    property bool swapped: false
    property var flown: ({})
    property point flyPoint: Qt.point(0, 0)
    property string notice: ""

    readonly property var current: step >= 0 && step < queue.length ? queue[step] : null
    readonly property string kind: current ? current.kind : ""
    readonly property var rejectedMap: organizer ? organizer.rejected : ({})
    readonly property string fontFamily: organizer && organizer.textFamily ? organizer.textFamily : ""
    readonly property string monoFamily: organizer && organizer.monoFamily ? organizer.monoFamily : ""
    readonly property real centreX: width / 2

    // Geometry from the mockup in table coordinates (page position minus the 64/72 table offset).
    readonly property real identicalTop: 288
    readonly property real pairCentreY: 308
    readonly property real loupeDiameter: 460
    readonly property real pairScale: 1.5
    readonly property real pairOffset: 500
    readonly property real singleScale: 1.7
    readonly property int idCount: kind === "identical" ? current.paths.length : 0
    readonly property real idPitch: idCount > 0 ? Math.min(290, (width - 200) / idCount) : 290
    readonly property real idScale: Math.min(1.7, idPitch * 0.9 / 156)
    readonly property int moveMs: 260
    readonly property string inkMuted: "#9e141414"

    // Counted live: items that drop out because their slide went to the bin leave the total.
    readonly property var position: {
        if (!current || !organizer)
            return { ordinal: 0, total: 0 };
        void rejectedMap;
        let before = 0;
        let after = 0;
        for (let i = 0; i < queue.length; i++) {
            const item = queue[i];
            if (i === step || item.kind !== kind || organizer.cleanSettled(item.kind, item.paths))
                continue;
            if (i < step)
                before++;
            else
                after++;
        }
        return { ordinal: before + 1, total: before + 1 + after };
    }

    readonly property string counterText: {
        if (!current)
            return "";
        const of = position.ordinal + " of " + position.total;
        if (kind === "identical")
            return "Group " + of;
        if (kind === "near")
            return "Pair " + of;
        if (kind === "lowres")
            return "Too small " + of;
        return "Broken " + of;
    }

    readonly property var hints: {
        if (kind === "identical")
            return [["← →", "Move keeper"], ["Enter", "Confirm group"], ["S", "Skip"]];
        if (kind === "near")
            return [["A", "Keep left"], ["B", "Keep right"], ["Enter", "Keep both"], ["V", "Keep as variants"], ["Space", "Swap sides"], ["S", "Skip"]];
        return [["K", "Keep"], ["Enter", "Remove"], ["S", "Skip"]];
    }

    function isRejected(path) {
        return !!rejectedMap[path];
    }

    function lockReason(path) {
        const record = imageRecord(path);
        if (record && record.protected)
            return "System file · can't be removed";
        if (organizer && path === organizer.currentPath)
            return "Current wallpaper · can't be removed";
        return "";
    }

    function canReject(path) {
        return lockReason(path) === "";
    }

    function itemKey(item) {
        return organizer.cleanKey(item.kind, item.paths);
    }

    // Look-alikes share slides, so a later item must not undo an earlier decision (see cleanOwners).
    function owners() {
        return organizer.cleanOwners();
    }

    function setRejectedHere(path, on) {
        const owner = owners();
        const mine = itemKey(current);
        if (!on && isRejected(path) && owner[path] !== undefined && owner[path] !== mine)
            return;
        if (!organizer.setRejected(path, on))
            return;
        if (on && isRejected(path))
            owner[path] = mine;
        else if (!on)
            delete owner[path];
    }

    // A look-alike or single item is settled when one of its slides was already X'd somewhere else.
    function settledElsewhere(item) {
        return organizer.cleanSettled(item.kind, item.paths);
    }

    function showNotice(text) {
        notice = text;
        noticeTimer.restart();
    }

    function imageRecord(path) {
        return organizer ? organizer.imageFor(path) : null;
    }

    function captionOf(path) {
        const record = imageRecord(path);
        if (!record)
            return path.split("/").pop();
        return record.broken ? record.name : record.name + " · " + record.w + "×" + record.h;
    }

    function sizeText(bytes) {
        if (!bytes)
            return "";
        if (bytes >= 1048576)
            return (bytes / 1048576).toFixed(1) + " MB";
        return Math.round(bytes / 1024) + " KB";
    }

    function detailOf(path) {
        const record = imageRecord(path);
        if (!record || record.broken)
            return "";
        return record.w + "×" + record.h + " · " + sizeText(record.size);
    }

    function folderOf(path) {
        const parts = path.replace(/\/[^\/]*$/, "").split("/").filter(part => part !== "");
        return "…/" + parts.slice(-2).join("/");
    }

    function buildQueue() {
        const report = organizer ? organizer.report : null;
        if (!report)
            return [];
        const items = [];
        for (const group of report.exactDupes || [])
            items.push({ kind: "identical", paths: [group.keep].concat(group.others) });
        for (const pair of report.nearDupes || [])
            items.push({ kind: "near", paths: [pair.a, pair.b], distance: pair.distance });
        for (const path of report.lowRes || [])
            items.push({ kind: "lowres", paths: [path] });
        for (const path of report.broken || [])
            items.push({ kind: "broken", paths: [path] });
        return items;
    }

    function startIndex() {
        // cleanStart is set by the Summary view when a pile was clicked.
        if (!organizer || organizer.cleanStart === undefined || !organizer.cleanStart)
            return 0;
        const wanted = organizer.cleanStart;
        organizer.cleanStart = "";
        for (let i = 0; i < queue.length; i++) {
            if (queue[i].kind === wanted)
                return i;
        }
        return 0;
    }

    function requestUpcomingThumbs() {
        const paths = [];
        for (let i = step; i < Math.min(queue.length, step + 3); i++) {
            if (queue[i].kind !== "broken")
                paths.push(...queue[i].paths);
        }
        if (paths.length > 0)
            WallpaperService.requestThumbs(paths);
    }

    // Rebuilds the per-item state from the plan so returning to an item shows what was decided.
    function enterStep() {
        busy = false;
        flown = ({});
        singleKeep = false;
        pairChoice = null;
        keeper = 0;
        swapped = false;
        notice = "";
        if (!current)
            return;
        if (kind === "identical") {
            const index = current.paths.findIndex(path => !isRejected(path));
            keeper = index >= 0 ? index : 0;
        } else if (kind === "near") {
            const aGone = isRejected(current.paths[0]);
            const bGone = isRejected(current.paths[1]);
            if (aGone && !bGone)
                pairChoice = "B";
            else if (bGone && !aGone)
                pairChoice = "A";
        }
        requestUpcomingThumbs();
    }

    function advance() {
        let next = step + 1;
        while (next < queue.length && settledElsewhere(queue[next]))
            next++;
        if (next < queue.length)
            step = next;
        else if (organizer)
            organizer.go("sort");
    }

    function binPoint() {
        if (organizer && organizer.boxCentre) {
            const centre = organizer.boxCentre("__reject");
            if (centre)
                return mapFromItem(null, centre.x, centre.y);
        }
        return Qt.point(width - 76, height + 126);
    }

    function flyAndAdvance(paths) {
        if (paths.length === 0) {
            actionTimer.interval = 120;
            actionTimer.mode = "advance";
            actionTimer.restart();
            return;
        }
        const next = {};
        for (const path of paths)
            next[path] = true;
        flyPoint = binPoint();
        flown = next;
        actionTimer.interval = moveMs + 70;
        actionTimer.mode = "advance";
        actionTimer.restart();
    }

    function applyKeeper() {
        for (let j = 0; j < current.paths.length; j++)
            setRejectedHere(current.paths[j], j !== keeper);
    }

    function confirmIdentical() {
        const dying = current.paths.filter(path => isRejected(path));
        const owner = owners();
        for (const path of dying)
            if (owner[path] === undefined)
                owner[path] = itemKey(current);
        busy = true;
        flyAndAdvance(dying);
    }

    function decidePair(choice) {
        const doomed = choice === "A" ? [current.paths[1]] : choice === "B" ? [current.paths[0]] : [];
        const locked = doomed.find(path => !canReject(path));
        if (locked) {
            showNotice(lockReason(locked).replace(" · ", " — "));
            return;
        }
        busy = true;
        pairChoice = choice;
        actionTimer.interval = 380;
        actionTimer.mode = "pair";
        actionTimer.restart();
    }

    function commitPair() {
        const a = current.paths[0];
        const b = current.paths[1];
        setRejectedHere(a, pairChoice === "B");
        setRejectedHere(b, pairChoice === "A");
        if (pairChoice === "variant") {
            organizer.addTag(a, "variant");
            organizer.addTag(b, "variant");
        }
        flyAndAdvance([a, b].filter(path => isRejected(path)));
    }

    function confirmSingle() {
        const path = current.paths[0];
        busy = true;
        if (singleKeep || !canReject(path)) {
            setRejectedHere(path, false);
            flyAndAdvance([]);
            return;
        }
        setRejectedHere(path, true);
        flyAndAdvance(isRejected(path) ? [path] : []);
    }

    function skip() {
        busy = true;
        flyAndAdvance([]);
    }

    function handleKey(event) {
        if (!current || busy)
            return false;
        const key = event.key;
        const enter = key === Qt.Key_Return || key === Qt.Key_Enter;
        if (key === Qt.Key_S) {
            skip();
            return true;
        }
        if (kind === "identical") {
            if (key === Qt.Key_Left || key === Qt.Key_Right) {
                const count = current.paths.length;
                keeper = (keeper + (key === Qt.Key_Right ? 1 : -1) + count) % count;
                applyKeeper();
                return true;
            }
            if (enter) {
                confirmIdentical();
                return true;
            }
        } else if (kind === "near") {
            if (key === Qt.Key_A) {
                decidePair("A");
                return true;
            }
            if (key === Qt.Key_B) {
                decidePair("B");
                return true;
            }
            if (enter) {
                decidePair("both");
                return true;
            }
            if (key === Qt.Key_V) {
                decidePair("variant");
                return true;
            }
            if (key === Qt.Key_Space) {
                swapped = !swapped;
                return true;
            }
        } else {
            if (key === Qt.Key_K) {
                singleKeep = true;
                confirmSingle();
                return true;
            }
            if (enter) {
                confirmSingle();
                return true;
            }
        }
        return false;
    }

    // The organizer may be assigned after construction (Loader.onLoaded), so setup runs from either hook.
    function setup() {
        if (ready || !organizer)
            return;
        ready = true;
        queue = buildQueue();
        if (queue.length === 0) {
            Qt.callLater(() => {
                if (root.organizer)
                    root.organizer.go("sort");
            });
            return;
        }
        step = startIndex();
        if (settledElsewhere(queue[step])) {
            step -= 1;
            advance();
            if (organizer.orgState !== "clean")
                return;
        }
        enterStep();
    }

    onStepChanged: enterStep()
    onOrganizerChanged: setup()
    Component.onCompleted: setup()

    Binding {
        target: root.organizer
        property: "headerText"
        value: root.counterText
        when: root.organizer !== null
    }

    // One timer for the three delayed actions so a stale one can never fire after the next item appears.
    Timer {
        id: actionTimer
        property string mode: ""
        onTriggered: {
            if (mode === "pair") {
                mode = "";
                root.commitPair();
                return;
            }
            root.advance();
        }
    }

    Timer {
        id: noticeTimer
        interval: 2600
        onTriggered: root.notice = ""
    }

    // A slide on a zero-size anchor: moving, scaling and fading the anchor carries the slide with it.
    component FlySlide: Item {
        id: fly

        property string path: ""
        property real homeX: 0
        property real homeY: 0
        property real homeScale: 1
        property string mark: ""
        property string tag: ""
        property bool broken: false
        property bool flying: false
        property point target: Qt.point(0, 0)
        property bool appeared: false

        x: flying ? target.x : homeX
        y: flying ? target.y : homeY
        width: 0
        height: 0
        scale: flying ? 0.18 : 1
        opacity: appeared && !flying ? 1 : 0

        Behavior on x {
            NumberAnimation { duration: root.moveMs; easing.type: Easing.OutCubic }
        }
        Behavior on y {
            NumberAnimation { duration: root.moveMs; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: root.moveMs; easing.type: Easing.OutCubic }
        }
        Behavior on opacity {
            NumberAnimation { duration: 200 }
        }

        Timer {
            interval: 16
            running: true
            onTriggered: fly.appeared = true
        }

        WallpaperOrganizerSlide {
            textFamily: root.fontFamily
            monoFamily: root.monoFamily
            anchors.centerIn: parent
            path: fly.path
            slideScale: fly.homeScale
            caption: root.captionOf(fly.path)
            mark: fly.mark
            broken: fly.broken
            tapeTag: fly.tag
            seed: fly.homeX + fly.homeY
        }
    }

    component Note: Text {
        property real centreAt: 0
        property real wide: 340

        x: centreAt - wide / 2
        width: wide
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        color: root.inkMuted
        font.family: root.monoFamily
        font.pixelSize: 12
    }

    // Identical group: copies side by side, circle on the keeper, X on the rest.
    Repeater {
        model: root.kind === "identical" ? root.current.paths : []

        delegate: Item {
            id: copy
            required property string modelData
            required property int index

            readonly property real offsetX: root.centreX + (index - (root.idCount - 1) / 2) * root.idPitch
            readonly property real slideBottom: root.identicalTop + 116 * root.idScale

            FlySlide {
                path: copy.modelData
                homeX: copy.offsetX
                homeY: root.identicalTop + 116 * root.idScale / 2
                homeScale: root.idScale
                mark: root.isRejected(copy.modelData) ? "reject" : "keep"
                flying: !!root.flown[copy.modelData]
                target: root.flyPoint
            }

            Note {
                centreAt: copy.offsetX
                wide: root.idPitch
                y: copy.slideBottom + 14
                text: root.detailOf(copy.modelData)
            }

            Note {
                centreAt: copy.offsetX
                wide: root.idPitch
                y: copy.slideBottom + 34
                text: root.folderOf(copy.modelData)
            }

            Note {
                centreAt: copy.offsetX
                wide: root.idPitch
                y: copy.slideBottom + 54
                color: "#d6332e"
                text: root.lockReason(copy.modelData)
            }
        }
    }

    WallpaperOrganizerTape {
        textFamily: root.fontFamily
        visible: root.kind === "identical"
        text: "Identical · " + root.idCount + " copies"
        rotation: -1.2
        x: root.centreX - width / 2
        y: root.identicalTop - 40 - height / 2
    }

    // Look-alike pair: loupe in the middle, slide A on its left and B on its right.
    WallpaperOrganizerLoupe {
        id: loupe
        visible: root.kind === "near"
        x: root.centreX - diameter / 2
        y: root.pairCentreY - diameter / 2
        diameter: root.loupeDiameter
        sourceA: root.kind === "near" ? root.current.paths[0] : ""
        sourceB: root.kind === "near" ? root.current.paths[1] : ""
        swapped: root.swapped
    }

    WallpaperOrganizerTape {
        textFamily: root.fontFamily
        visible: root.kind === "near"
        text: "Look-alike · distance " + (root.kind === "near" ? root.current.distance : 0)
        rotation: -1
        x: root.centreX - width / 2
        y: root.pairCentreY + root.loupeDiameter / 2 + 34 - height / 2
    }

    Repeater {
        model: root.kind === "near" ? root.current.paths : []

        delegate: Item {
            id: side
            required property string modelData
            required property int index

            readonly property real offsetX: root.centreX + (index === 0 ? -root.pairOffset : root.pairOffset)
            readonly property real slideTop: root.pairCentreY - 116 * root.pairScale / 2
            readonly property real slideBottom: root.pairCentreY + 116 * root.pairScale / 2
            readonly property string choiceMark: {
                const choice = root.pairChoice;
                if (choice === "both" || choice === "variant")
                    return "keep";
                if (choice === "A")
                    return index === 0 ? "keep" : "reject";
                if (choice === "B")
                    return index === 0 ? "reject" : "keep";
                return "";
            }

            FlySlide {
                path: side.modelData
                homeX: side.offsetX
                homeY: root.pairCentreY
                homeScale: root.pairScale
                mark: side.choiceMark
                tag: root.pairChoice === "variant" ? "variant" : ""
                flying: !!root.flown[side.modelData]
                target: root.flyPoint
            }

            WallpaperOrganizerTape {
                textFamily: root.fontFamily
                on: true
                text: side.index === 0 ? "A" : "B"
                rotation: side.index === 0 ? -2 : 2
                x: side.offsetX - width / 2
                y: side.slideTop - 34 - height / 2
            }

            Note {
                centreAt: side.offsetX
                y: side.slideBottom + 14
                text: root.detailOf(side.modelData)
            }

            Note {
                centreAt: side.offsetX
                y: side.slideBottom + 34
                text: root.folderOf(side.modelData)
            }

            Note {
                centreAt: side.offsetX
                y: side.slideBottom + 54
                color: "#d6332e"
                text: root.lockReason(side.modelData)
            }
        }
    }

    // Too small / broken: a single slide marked as a suggestion.
    Repeater {
        model: root.kind === "lowres" || root.kind === "broken" ? root.current.paths : []

        delegate: Item {
            id: single
            required property string modelData

            readonly property bool isBroken: root.kind === "broken"
            readonly property real slideBottom: root.identicalTop + 116 * root.singleScale

            FlySlide {
                path: single.modelData
                homeX: root.centreX
                homeY: root.identicalTop + 116 * root.singleScale / 2
                homeScale: root.singleScale
                broken: single.isBroken
                mark: root.singleKeep || !root.canReject(single.modelData) ? "keep" : "reject"
                flying: !!root.flown[single.modelData]
                target: root.flyPoint
            }

            WallpaperOrganizerTape {
                textFamily: root.fontFamily
                text: single.isBroken ? "Broken · not an image" : "Too small · " + root.detailOf(single.modelData).split(" · ")[0]
                rotation: -1.2
                x: root.centreX - width / 2
                y: root.identicalTop - 40 - height / 2
            }

            Note {
                centreAt: root.centreX
                wide: 360
                y: single.slideBottom + 14
                text: single.isBroken ? "" : root.detailOf(single.modelData)
            }

            Note {
                centreAt: root.centreX
                wide: 360
                y: single.slideBottom + 34
                text: root.folderOf(single.modelData)
            }

            Note {
                centreAt: root.centreX
                wide: 360
                y: single.slideBottom + 54
                color: "#d6332e"
                text: root.lockReason(single.modelData)
            }
        }
    }

    Note {
        centreAt: root.centreX
        wide: 600
        y: 716
        visible: root.notice !== ""
        color: "#d6332e"
        font.pixelSize: 13
        text: root.notice
    }

    Row {
        x: 48
        y: 754
        spacing: 18

        Repeater {
            model: root.hints

            delegate: Row {
                id: hint
                required property var modelData
                spacing: 6
                height: 20

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(20, keyText.implicitWidth + 10)
                    height: 20
                    radius: 5
                    color: "#fbfaf6"

                    Text {
                        id: keyText
                        anchors.centerIn: parent
                        text: hint.modelData[0]
                        color: "#b3141414"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.family: root.fontFamily
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: hint.modelData[1]
                    color: "#99141414"
                    font.pixelSize: 12
                    font.family: root.fontFamily
                }
            }
        }
    }
}
