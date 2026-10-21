import QtQuick
import Quickshell

// Sort step: one row per box that has proposals. Geometry is the mockup's (page coordinates minus the
// table origin 64,72). Row slides are the first `shown` members; the rest are a "+N" chip.
Item {
    id: view

    property var organizer: null

    // Eight rows (one per fixed box) fit the table without scrolling; a user box makes a ninth that scrolls.
    readonly property int rowPitch: 92
    readonly property int rowTop: 8
    readonly property int rowMid: 42
    readonly property int visibleRows: 8
    readonly property int shown: 10
    readonly property real mountScale: 0.7
    readonly property real mountW: 156 * mountScale
    readonly property real mountH: 116 * mountScale
    readonly property real cellX0: 198
    readonly property real cellPitch: 128
    readonly property int flightStagger: 30
    readonly property int flightDuration: 380

    // Slides re-marked here stay in their row (showing the grease digit) until the row is accepted.
    property var marked: ({})
    readonly property var rows: buildRows()
    property int rowIndex: 0
    property string focusName: ""
    property int col: -1
    property real scrollPos: 0
    property var flights: []
    property bool busy: false
    property bool naming: false
    // The root's key handler owns focus; give it back when the inline field closes.
    property Item savedFocus: null

    readonly property var counts: tally()
    readonly property string headerString: counts.toSort + " to sort · " + counts.boxed + " boxed"

    width: 1792
    height: 780

    Binding {
        target: view.organizer
        property: "headerText"
        value: view.headerString
        when: view.organizer !== null
    }

    function buildRows() {
        if (!organizer)
            return [];
        organizer.planRevision;
        const byBox = {};
        for (const path of organizer.inboxPaths()) {
            const boxed = organizer.boxOf[path];
            if (boxed && !marked[path])
                continue;
            const record = organizer.imageFor(path) || {};
            const target = boxed || record.proposedFolder;
            if (!target)
                continue;
            if (!byBox[target])
                byBox[target] = [];
            byBox[target].push(path);
        }
        const result = [];
        for (let i = 0; i < organizer.boxes.length; i++) {
            const name = organizer.boxes[i];
            if (byBox[name])
                result.push({ name: name, index: i, items: byBox[name] });
        }
        return result;
    }

    function tally() {
        const out = { toSort: 0, boxed: 0 };
        if (!organizer)
            return out;
        organizer.planRevision;
        for (const path of organizer.inboxPaths()) {
            if (organizer.boxOf[path])
                out.boxed++;
            else
                out.toSort++;
        }
        return out;
    }

    function rowAt(index) {
        return index >= 0 && index < rows.length ? rows[index] : null;
    }

    function cellCount(index) {
        const row = rowAt(index);
        return row ? Math.min(shown, row.items.length) : 0;
    }

    function cellCentre(row, k) {
        return Qt.point(cellX0 + k * cellPitch + mountW / 2, rowTop + row * rowPitch + rowMid);
    }

    function ensureRowVisible() {
        if (rowIndex < Math.round(scrollPos))
            scrollPos = rowIndex;
        else if (rowIndex > Math.round(scrollPos) + visibleRows - 1)
            scrollPos = rowIndex - visibleRows + 1;
        scrollPos = Math.min(scrollPos, Math.max(0, rows.length - visibleRows));
    }

    function pathRequests() {
        const wanted = [];
        for (const row of rows)
            for (let k = 0; k < Math.min(shown, row.items.length); k++)
                wanted.push(row.items[k]);
        return wanted;
    }

    function sizeOf(path) {
        const record = organizer ? organizer.imageFor(path) : null;
        return { w: record && record.w ? record.w : 0, h: record && record.h ? record.h : 0 };
    }

    function digitFor(path) {
        if (!marked[path])
            return "";
        const index = organizer.boxes.indexOf(organizer.boxOf[path]);
        return index >= 0 ? String(index + 1) : "";
    }

    function setFocusRow(index) {
        if (rows.length === 0) {
            rowIndex = 0;
            focusName = "";
            col = -1;
            return;
        }
        rowIndex = Math.max(0, Math.min(rows.length - 1, index));
        focusName = rows[rowIndex].name;
        ensureRowVisible();
    }

    onRowsChanged: {
        let found = -1;
        for (let i = 0; i < rows.length; i++)
            if (rows[i].name === focusName)
                found = i;
        setFocusRow(found >= 0 ? found : rowIndex);
        col = Math.min(col, cellCount(rowIndex) - 1);
        WallpaperService.requestThumbs(pathRequests());
    }

    Component.onCompleted: {
        setFocusRow(0);
        WallpaperService.requestThumbs(pathRequests());
    }

    function acceptFocusedRow() {
        const row = rowAt(rowIndex);
        if (!row || busy)
            return;
        const start = [];
        const target = view.mapFromItem(null, organizer.boxCentre(row.name).x, organizer.boxCentre(row.name).y);
        for (let k = 0; k < cellCount(rowIndex); k++) {
            const from = cellCentre(rowIndex - scrollPos, k);
            start.push({ path: row.items[k], fx: from.x, fy: from.y, tx: target.x, ty: target.y, order: k });
        }
        const rest = Object.assign({}, marked);
        organizer.acceptRow(row.name);
        for (const path of Object.keys(rest))
            if (organizer.boxOf[path] === row.name)
                delete rest[path];
        marked = rest;
        col = -1;
        flights = start;
        busy = start.length > 0;
        flightTimer.interval = flightStagger * start.length + flightDuration + 80;
        if (busy)
            flightTimer.restart();
    }

    function markFocused(boxNumber) {
        const row = rowAt(rowIndex);
        if (!row || col < 0 || col >= cellCount(rowIndex))
            return;
        const name = organizer.boxes[boxNumber - 1];
        if (!name)
            return;
        const path = row.items[col];
        organizer.setBox(path, name);
        const next = Object.assign({}, marked);
        next[path] = true;
        marked = next;
    }

    function openNaming() {
        savedFocus = Window.window ? Window.window.activeFocusItem : null;
        naming = true;
        nameInput.text = "";
        organizer.englishInputRequested();
        nameInput.forceActiveFocus();
    }

    function closeNaming() {
        naming = false;
        (savedFocus || view).forceActiveFocus();
        savedFocus = null;
    }

    function handleKey(event) {
        if (naming)
            return true;
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            return false;
        if (busy)
            return event.key === Qt.Key_Tab ? false : true;
        const key = event.key;
        if (key === Qt.Key_Tab) {
            organizer.go("triage");
            return true;
        }
        if (key === Qt.Key_Down) {
            setFocusRow(rowIndex + 1);
            col = -1;
            return true;
        }
        if (key === Qt.Key_Up) {
            setFocusRow(rowIndex - 1);
            col = -1;
            return true;
        }
        if (key === Qt.Key_Right) {
            if (cellCount(rowIndex) > 0)
                col = Math.min(col + 1, cellCount(rowIndex) - 1);
            return true;
        }
        if (key === Qt.Key_Left) {
            col = col > 0 ? col - 1 : -1;
            return true;
        }
        if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            if (rows.length === 0)
                organizer.go("triage");
            else
                acceptFocusedRow();
            return true;
        }
        if (key === Qt.Key_N) {
            openNaming();
            return true;
        }
        if (key >= Qt.Key_1 && key <= Qt.Key_9) {
            markFocused(key - Qt.Key_0);
            return true;
        }
        return false;
    }

    Timer {
        id: flightTimer
        onTriggered: {
            view.flights = [];
            view.busy = false;
        }
    }

    Behavior on scrollPos { NumberAnimation { duration: Tokens.durSlow; easing.type: Easing.OutCubic } }

    Item {
        id: rowsClip
        x: 0
        y: 0
        width: view.width
        height: 746
        clip: true

        Repeater {
            model: view.rows.length

            delegate: Item {
                id: rowItem
                required property int index
                readonly property var rowData: view.rows[index]
                readonly property real rowY: view.rowTop + (index - view.scrollPos) * view.rowPitch
                readonly property bool focusedRow: index === view.rowIndex
                readonly property int total: rowData ? rowData.items.length : 0
                width: view.width
                height: view.rowMid * 2
                y: rowY

                Rectangle {
                    visible: rowItem.focusedRow
                    x: 32
                    y: -2
                    width: 1728
                    height: view.rowMid * 2 + 4
                    radius: 6
                    color: "transparent"
                    border.width: 2
                    border.color: "#2abdf2"
                }

                WallpaperOrganizerTape {
                    x: 48
                    y: view.rowMid - height / 2
                    rotation: -1
                    textFamily: view.organizer ? view.organizer.textFamily : ""
                    text: rowItem.rowData ? (rowItem.rowData.name + " · " + rowItem.total) : ""
                }

                Repeater {
                    model: Math.min(view.shown, rowItem.total)

                    delegate: WallpaperOrganizerSlide {
                        id: cell
                        required property int index
                        readonly property string cellPath: rowItem.rowData && index < rowItem.rowData.items.length ? rowItem.rowData.items[index] : ""
                        path: cellPath
                        slideScale: view.mountScale
                        seed: index + (rowItem.rowData ? rowItem.rowData.index * 17 : 0)
                        mark: view.digitFor(cellPath)
                        imageWidth: view.sizeOf(cellPath).w
                        imageHeight: view.sizeOf(cellPath).h
                        textFamily: view.organizer ? view.organizer.textFamily : ""
                        monoFamily: view.organizer ? view.organizer.monoFamily : ""
                        focused: rowItem.focusedRow && view.col === index
                        x: view.cellX0 + index * view.cellPitch
                        y: view.rowMid - view.mountH / 2
                        visible: cellPath !== ""
                    }
                }

                WallpaperOrganizerTape {
                    visible: rowItem.total > view.shown
                    x: view.cellX0 + view.shown * view.cellPitch + 10
                    y: view.rowMid - height / 2
                    on: true
                    rotation: 0
                    textFamily: view.organizer ? view.organizer.textFamily : ""
                    text: "+" + (rowItem.total - view.shown)
                }
            }
        }
    }

    Item {
        anchors.fill: parent

        Repeater {
            model: view.flights

            delegate: WallpaperOrganizerSlide {
                id: flight
                required property var modelData
                property real t: 0
                readonly property real u: 1 - t
                readonly property real cx: u * u * modelData.fx + 2 * u * t * (modelData.tx + 220) + t * t * modelData.tx
                readonly property real cy: u * u * modelData.fy + 2 * u * t * (modelData.fy + 420) + t * t * modelData.ty
                path: modelData.path
                slideScale: view.mountScale
                seed: modelData.order
                imageWidth: view.sizeOf(modelData.path).w
                imageHeight: view.sizeOf(modelData.path).h
                textFamily: view.organizer ? view.organizer.textFamily : ""
                monoFamily: view.organizer ? view.organizer.monoFamily : ""
                x: cx - width / 2
                y: cy - height / 2
                scale: 1 - t * (1 - 0.26 / view.mountScale)
                rotation: t * (((modelData.order * 7) % 9) - 4)
                z: 60

                SequentialAnimation on t {
                    running: true
                    PauseAnimation { duration: flight.modelData.order * view.flightStagger }
                    NumberAnimation { from: 0; to: 1; duration: view.flightDuration; easing.type: Easing.InCubic }
                }
            }
        }
    }

    WallpaperOrganizerTape {
        visible: view.rows.length === 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: 330
        size: "big"
        textFamily: view.organizer ? view.organizer.textFamily : ""
        text: "Every proposal is boxed — Tab for the rest"
    }

    Rectangle {
        id: nameField
        visible: view.naming
        x: 776
        y: 698
        width: 240
        height: 36
        z: 70
        color: "#e8dcb4"
        border.width: nameInput.invalid ? 2 : 0
        border.color: "#d6332e"

        TextInput {
            id: nameInput
            property bool invalid: false
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            color: "#3b3426"
            font.family: view.organizer ? view.organizer.textFamily : ""
            font.pixelSize: 15
            font.weight: Font.DemiBold
            font.capitalization: Font.AllUppercase
            font.letterSpacing: 0.9
            maximumLength: 16
            selectByMouse: true
            onTextChanged: invalid = false
            onAccepted: {
                const name = text.trim().replace(/[\/\\]/g, "");
                if (name !== "" && view.organizer.addBox(name))
                    view.closeNaming();
                else
                    invalid = true;
            }
            Keys.onEscapePressed: event => {
                event.accepted = true;
                view.closeNaming();
            }

            Text {
                visible: nameInput.text === ""
                anchors.verticalCenter: parent.verticalCenter
                text: "New box name"
                color: Qt.rgba(0.23, 0.2, 0.15, 0.5)
                font.family: nameInput.font.family
                font.pixelSize: 13
            }
        }
    }

    HintRow {
        x: 48
        y: 754
        fontFamily: view.organizer ? view.organizer.textFamily : ""
        hints: [
            { keys: "↑ ↓", label: "Row" },
            { keys: "Enter", label: "Accept row" },
            { keys: "→", label: "Enter row" },
            { keys: "1–9", label: "Re-mark slide" },
            { keys: "N", label: "New box" },
            { keys: "Tab", label: "Triage the rest" }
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
