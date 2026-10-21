import QtQuick
import Quickshell

// Triage step: one big loupe per slide, keyboard marks. Geometry is the mockup's (page coordinates minus
// the table origin 64,72). The queue is a snapshot taken when the view opens so marks don't reshuffle it.
Item {
    id: view

    property var organizer: null

    readonly property int stripSpan: 11
    readonly property int stripPitch: 70
    readonly property real stripScale: 0.4
    readonly property real loupeDiameter: 620
    readonly property real centreX: 896
    readonly property real centreY: 378
    readonly property int advanceDelay: 450   // long enough to see the finished grease mark

    property bool started: false
    property var queue: []
    property int current: 0
    // path -> true for slides explicitly kept here (a grease circle with no plan change).
    property var kept: ({})
    property var history: []
    property bool tagging: false
    // The root's key handler owns focus; give it back when the tag field closes.
    property Item savedFocus: null
    property bool advancePending: false
    property int advanceFrom: -1
    property string notice: ""

    readonly property string currentPath: current >= 0 && current < queue.length ? queue[current] : ""
    readonly property var currentRecord: currentPath !== "" && organizer ? (organizer.imageFor(currentPath) || null) : null
    readonly property int markedCount: countMarked()
    readonly property string headerString: queue.length === 0
        ? "Nothing to triage"
        : "Slide " + (current + 1) + " of " + queue.length + " · " + markedCount + " marked"
    readonly property var tagChoices: tagging ? chipTags() : []
    readonly property var currentTags: currentTagsFor(currentPath)

    width: 1792
    height: 780

    Binding {
        target: view.organizer
        property: "headerText"
        value: view.headerString
        when: view.organizer !== null
    }

    function buildQueue() {
        const inbox = organizer.inboxPaths();
        const open = inbox.filter(path => !organizer.boxOf[path] && !organizer.rejected[path]);
        return open.length > 0 ? open : inbox;
    }

    function markFor(path) {
        if (!organizer || path === "")
            return "";
        if (organizer.rejected[path])
            return "reject";
        const box = organizer.boxOf[path];
        if (box) {
            const index = organizer.boxes.indexOf(box);
            return index >= 0 ? String(index + 1) : "";
        }
        return kept[path] ? "keep" : "";
    }

    function countMarked() {
        if (!organizer)
            return 0;
        organizer.planRevision;
        let n = 0;
        for (const path of queue)
            if (organizer.rejected[path] || organizer.boxOf[path] || kept[path])
                n++;
        return n;
    }

    function currentTagsFor(path) {
        if (!organizer || path === "")
            return [];
        WallpaperOrganizerService.tags;
        const record = organizer.imageFor(path);
        return record && record.md5 ? (WallpaperOrganizerService.tagsFor(record.md5) || []) : [];
    }

    function chipTags() {
        WallpaperOrganizerService.tags;
        return WallpaperOrganizerService.allTags().slice(0, 8);
    }

    function sizeOf(path) {
        const record = organizer ? organizer.imageFor(path) : null;
        return { w: record && record.w ? record.w : 0, h: record && record.h ? record.h : 0 };
    }

    function folderLine(record) {
        if (!record)
            return "";
        return record.folder ? "…/wallpapers/" + record.folder : "…/wallpapers";
    }

    function detailLine(record) {
        if (!record || !record.w)
            return "";
        return record.w + "×" + record.h + " · " + WallpaperService.fileSizeText(record.size);
    }

    function suggestedLabel(path) {
        if (!organizer || path === "")
            return "";
        const box = organizer.boxOf[path];
        if (box)
            return "In box · " + box;
        const record = organizer.imageFor(path);
        return record && record.proposedFolder ? "Suggested · " + record.proposedFolder : "";
    }

    function requestAround() {
        const wanted = [];
        const from = Math.max(0, current - stripSpan - 2);
        const to = Math.min(queue.length - 1, current + stripSpan + 12);
        for (let i = from; i <= to; i++)
            wanted.push(queue[i]);
        WallpaperService.requestThumbs(wanted);
    }

    onCurrentChanged: requestAround()

    // The loader may hand over `organizer` after construction, so start from both entry points.
    function start() {
        if (started || !organizer)
            return;
        started = true;
        queue = buildQueue();
        current = 0;
        requestAround();
    }

    onOrganizerChanged: start()
    Component.onCompleted: start()

    // Runs one mark and records how many plan-undo entries it pushed, so U can unwind exactly that.
    function mark(change) {
        if (currentPath === "" || advancePending)
            return;
        const path = currentPath;
        const before = organizer.undoStack.length;
        if (!change(path))
            return;
        history = history.concat([{ index: current, path: path, pushed: organizer.undoStack.length - before }]);
        advancePending = true;
        advanceFrom = current;
        advanceTimer.restart();
    }

    function keepCurrent() {
        mark(path => {
            if (organizer.rejected[path])
                organizer.setRejected(path, false);
            if (organizer.boxOf[path])
                organizer.setBox(path, "");
            const next = Object.assign({}, kept);
            next[path] = true;
            kept = next;
            return true;
        });
    }

    function rejectCurrent() {
        mark(path => {
            if (organizer.boxOf[path])
                organizer.setBox(path, "");
            organizer.setRejected(path, true);
            if (!organizer.rejected[path]) {
                notice = path === organizer.currentPath ? "The current wallpaper can't be rejected" : "This slide can't be rejected";
                noticeTimer.restart();
                return false;
            }
            clearKept(path);
            return true;
        });
    }

    function boxCurrent(number) {
        const name = organizer.boxes[number - 1];
        if (!name)
            return;
        mark(path => {
            if (organizer.rejected[path])
                organizer.setRejected(path, false);
            organizer.setBox(path, name);
            clearKept(path);
            return true;
        });
    }

    function clearKept(path) {
        if (!kept[path])
            return;
        const next = Object.assign({}, kept);
        delete next[path];
        kept = next;
    }

    function undo() {
        if (history.length === 0)
            return;
        advanceTimer.stop();
        advancePending = false;
        const last = history[history.length - 1];
        history = history.slice(0, history.length - 1);
        for (let i = 0; i < last.pushed; i++)
            organizer.undoLast();
        clearKept(last.path);
        current = Math.max(0, Math.min(queue.length - 1, last.index));
    }

    function openTagging() {
        if (currentPath === "")
            return;
        savedFocus = Window.window ? Window.window.activeFocusItem : null;
        tagging = true;
        tagInput.text = "";
        tagInput.forceActiveFocus();
    }

    function closeTagging() {
        tagging = false;
        (savedFocus || view).forceActiveFocus();
        savedFocus = null;
    }

    function addTag(text) {
        const tag = (text || "").trim().toLowerCase();
        if (tag !== "" && currentPath !== "")
            organizer.addTag(currentPath, tag);
        closeTagging();
    }

    function move(delta) {
        advanceTimer.stop();
        advancePending = false;
        current = Math.max(0, Math.min(queue.length - 1, current + delta));
    }

    function handleKey(event) {
        if (tagging)
            return true;
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            return false;
        const key = event.key;
        if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            organizer.go("name");
            return true;
        }
        if (key === Qt.Key_Right) {
            move(1);
            return true;
        }
        if (key === Qt.Key_Left) {
            move(-1);
            return true;
        }
        if (key === Qt.Key_K) {
            keepCurrent();
            return true;
        }
        if (key === Qt.Key_D) {
            rejectCurrent();
            return true;
        }
        if (key === Qt.Key_T) {
            openTagging();
            return true;
        }
        if (key === Qt.Key_U) {
            undo();
            return true;
        }
        if (key >= Qt.Key_1 && key <= Qt.Key_9) {
            boxCurrent(key - Qt.Key_0);
            return true;
        }
        return false;
    }

    Timer {
        id: advanceTimer
        interval: view.advanceDelay
        onTriggered: {
            view.advancePending = false;
            if (view.current !== view.advanceFrom)
                return;
            if (view.current + 1 < view.queue.length)
                view.current = view.current + 1;
            else
                view.organizer.go("name");
        }
    }

    Timer {
        id: noticeTimer
        interval: 2600
        onTriggered: view.notice = ""
    }

    Repeater {
        model: view.queue.length

        delegate: Loader {
            id: stripCell
            required property int index
            readonly property int offset: index - view.current
            readonly property bool isCurrent: offset === 0
            active: Math.abs(offset) <= view.stripSpan
            asynchronous: false
            x: view.centreX + offset * view.stripPitch - 156 * view.stripScale / 2
            y: isCurrent ? 2 : 10
            z: isCurrent ? 9 : 2

            Behavior on x { NumberAnimation { duration: Tokens.durSlow; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: Tokens.durSlow; easing.type: Easing.OutCubic } }

            sourceComponent: WallpaperOrganizerSlide {
                path: view.queue[stripCell.index]
                slideScale: view.stripScale
                seed: stripCell.index
                focused: stripCell.isCurrent
                mark: view.markFor(path)
                imageWidth: view.sizeOf(path).w
                imageHeight: view.sizeOf(path).h
                textFamily: view.organizer ? view.organizer.textFamily : ""
                monoFamily: view.organizer ? view.organizer.monoFamily : ""
            }
        }
    }

    WallpaperOrganizerLoupe {
        id: loupe
        visible: view.currentPath !== ""
        diameter: view.loupeDiameter
        x: view.centreX - width / 2
        y: view.centreY - height / 2
        sourceA: view.currentPath !== "" ? WallpaperService.fileUrl(view.currentPath) : ""
        imageSourceSize: Qt.size(1280, 720)
    }

    Column {
        id: info
        visible: view.currentPath !== ""
        x: 48
        y: 488
        width: 300
        spacing: 0

        Text {
            width: parent.width
            text: view.currentRecord ? view.currentRecord.name : ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Qt.rgba(0.08, 0.08, 0.08, 0.86)
            font.family: view.organizer ? view.organizer.titleFamily : ""
            font.pixelSize: 17
            font.weight: Font.DemiBold
            height: 24
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            width: parent.width
            text: view.detailLine(view.currentRecord)
            elide: Text.ElideRight
            color: Qt.rgba(0.08, 0.08, 0.08, 0.68)
            font.family: view.organizer ? view.organizer.monoFamily : ""
            font.pixelSize: 12
            height: 20
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            width: parent.width
            text: view.folderLine(view.currentRecord)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Qt.rgba(0.08, 0.08, 0.08, 0.68)
            font.family: view.organizer ? view.organizer.monoFamily : ""
            font.pixelSize: 12
            height: 20
            verticalAlignment: Text.AlignVCenter
        }
        Item {
            width: parent.width
            height: 12 + 26
            WallpaperOrganizerTape {
                visible: view.suggestedLabel(view.currentPath) !== ""
                y: 12
                rotation: -1
                textFamily: view.organizer ? view.organizer.textFamily : ""
                text: view.suggestedLabel(view.currentPath)
            }
        }
        Text {
            width: parent.width
            visible: view.notice !== ""
            text: view.notice
            color: "#d6332e"
            font.family: view.organizer ? view.organizer.textFamily : ""
            font.pixelSize: 12
            topPadding: 8
        }
    }

    Item {
        id: mountSpot
        visible: view.currentPath !== ""
        x: 1436
        y: 568
        width: 156
        height: 116

        WallpaperOrganizerSlide {
            path: view.currentPath
            slideScale: 1
            seed: view.current
            mark: view.markFor(view.currentPath)
            imageWidth: view.sizeOf(view.currentPath).w
            imageHeight: view.sizeOf(view.currentPath).h
            textFamily: view.organizer ? view.organizer.textFamily : ""
            monoFamily: view.organizer ? view.organizer.monoFamily : ""
        }

        Row {
            x: 6
            y: 116 - 8
            spacing: 4
            z: 3

            Repeater {
                model: view.currentTags

                delegate: WallpaperOrganizerTape {
                    id: tagTape
                    required property string modelData
                    size: "small"
                    plain: true
                    clickable: true
                    rotation: -3
                    monoFamily: view.organizer ? view.organizer.monoFamily : ""
                    text: modelData
                    onClicked: view.organizer.removeTag(view.currentPath, modelData)
                }
            }
        }
    }

    Rectangle {
        id: tagField
        visible: view.tagging
        x: 776
        y: 704
        width: 240
        height: 32
        z: 70
        color: "#e8dcb4"

        TextInput {
            id: tagInput
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            color: "#3b3426"
            font.family: view.organizer ? view.organizer.monoFamily : ""
            font.pixelSize: 13
            font.weight: Font.DemiBold
            maximumLength: 24
            selectByMouse: true
            onAccepted: view.addTag(text)
            Keys.onEscapePressed: event => {
                event.accepted = true;
                view.closeTagging();
            }

            Text {
                visible: tagInput.text === ""
                anchors.verticalCenter: parent.verticalCenter
                text: "Tag"
                color: Qt.rgba(0.23, 0.2, 0.15, 0.5)
                font.family: tagInput.font.family
                font.pixelSize: 13
            }
        }
    }

    Row {
        visible: view.tagging
        y: 744
        z: 70
        x: view.centreX - width / 2
        spacing: 24

        Repeater {
            model: view.tagChoices

            delegate: WallpaperOrganizerTape {
                required property string modelData
                plain: true
                clickable: true
                monoFamily: view.organizer ? view.organizer.monoFamily : ""
                text: modelData
                onClicked: view.addTag(modelData)
            }
        }
    }

    Text {
        visible: view.queue.length === 0
        anchors.centerIn: parent
        text: "Nothing to triage"
        color: Qt.rgba(0.08, 0.08, 0.08, 0.5)
        font.family: view.organizer ? view.organizer.titleFamily : ""
        font.pixelSize: 20
    }

    HintRow {
        visible: !view.tagging
        x: 48
        y: 754
        fontFamily: view.organizer ? view.organizer.textFamily : ""
        hints: [
            { keys: "K", label: "Keep" },
            { keys: "D", label: "Reject" },
            { keys: "1–9", label: "Box" },
            { keys: "T", label: "Tag" },
            { keys: "← →", label: "Move" },
            { keys: "U", label: "Undo" }
        ]
    }

    component HintRow: Row {
        id: hintRow
        property var hints: []
        property string fontFamily: ""
        spacing: 18

        Repeater {
            model: hintRow.hints

            delegate: Row {
                id: hint
                required property var modelData
                spacing: 6

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(20, keyText.implicitWidth + 10)
                    height: 20
                    radius: 5
                    color: "#fbfaf6"
                    border.width: 1
                    border.color: "#d6d1c3"

                    Text {
                        id: keyText
                        anchors.centerIn: parent
                        text: hint.modelData.keys
                        color: Qt.rgba(0.08, 0.08, 0.08, 0.7)
                        font.family: hintRow.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: hint.modelData.label
                    color: Qt.rgba(0.08, 0.08, 0.08, 0.6)
                    font.family: hintRow.fontFamily
                    font.pixelSize: 12
                }
            }
        }
    }
}
