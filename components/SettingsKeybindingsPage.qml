import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io

Item {
    id: page

    required property var settings
    property var bindings: []
    property string searchText: ""
    property string savedSnapshot: ""
    property bool dirty: false
    property string statusText: "Loading shortcuts…"
    property bool statusOk: true
    property bool resetArmed: false
    readonly property string validationError: computeValidationError()
    readonly property var categoryOrder: [
        "Applications",
        "Windows",
        "Workspaces",
        "Media and hardware",
        "Screenshots"
    ]
    readonly property var visibleCategories: filteredCategories()
    readonly property bool busy: keybindingProcess.running

    function readableOn(fill) {
        const lin = c => c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
        const y = 0.2126 * lin(fill.r) + 0.7152 * lin(fill.g) + 0.0722 * lin(fill.b);
        return y > 0.30 ? "#182018" : "#F4FAEE";
    }

    implicitHeight: content.implicitHeight

    function compactShortcut(value) {
        return String(value || "").replace(/\s+/g, "").toUpperCase();
    }

    function bindingMap() {
        const result = {};
        for (let i = 0; i < bindings.length; i++)
            result[bindings[i].id] = String(bindings[i].shortcut || "").trim();
        return result;
    }

    function serializedBindings() {
        return JSON.stringify(bindingMap());
    }

    function computeValidationError() {
        const seen = {};
        for (let i = 0; i < bindings.length; i++) {
            const item = bindings[i];
            const value = String(item.shortcut || "").trim();
            if (value.length === 0)
                return item.label + " has no shortcut.";
            const normalized = compactShortcut(value);
            if (seen[normalized] !== undefined)
                return "Conflict: " + seen[normalized] + " and " + item.label;
            seen[normalized] = item.label;
        }
        return "";
    }

    function filteredCategories() {
        const query = searchText.trim().toLowerCase();
        const grouped = {};
        const discovered = [];

        for (let i = 0; i < bindings.length; i++) {
            const item = bindings[i];
            const category = String(item.category || "Other");
            const matches = query.length === 0
                || String(item.label).toLowerCase().indexOf(query) >= 0
                || category.toLowerCase().indexOf(query) >= 0
                || String(item.shortcut).toLowerCase().indexOf(query) >= 0
                || String(item.default).toLowerCase().indexOf(query) >= 0;
            if (!matches)
                continue;
            if (grouped[category] === undefined) {
                grouped[category] = [];
                discovered.push(category);
            }
            grouped[category].push(item);
        }

        const orderedNames = [];
        for (let orderIndex = 0; orderIndex < categoryOrder.length; orderIndex++) {
            const preferred = categoryOrder[orderIndex];
            if (grouped[preferred] !== undefined)
                orderedNames.push(preferred);
        }
        for (let discoveredIndex = 0; discoveredIndex < discovered.length; discoveredIndex++) {
            const category = discovered[discoveredIndex];
            if (orderedNames.indexOf(category) < 0)
                orderedNames.push(category);
        }

        return orderedNames.map(function(category) {
            return { "name": category, "bindings": grouped[category] };
        });
    }

    function updateShortcut(id, value) {
        const next = [];
        for (let i = 0; i < bindings.length; i++) {
            const current = bindings[i];
            if (current.id === id) {
                next.push({
                    "id": current.id,
                    "category": current.category,
                    "label": current.label,
                    "default": current.default,
                    "shortcut": String(value || "").trim()
                });
            } else {
                next.push(current);
            }
        }
        bindings = next;
        dirty = serializedBindings() !== savedSnapshot;
        statusText = validationError.length > 0 ? validationError : dirty ? "Unsaved changes" : "All shortcuts are saved";
        statusOk = validationError.length === 0;
    }

    function keyName(event) {
        if (event.key >= Qt.Key_A && event.key <= Qt.Key_Z)
            return String.fromCharCode(65 + event.key - Qt.Key_A);
        if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9)
            return String.fromCharCode(48 + event.key - Qt.Key_0);
        if (event.key >= Qt.Key_F1 && event.key <= Qt.Key_F12)
            return "F" + (event.key - Qt.Key_F1 + 1);

        switch (event.key) {
        case Qt.Key_Left: return "left";
        case Qt.Key_Right: return "right";
        case Qt.Key_Up: return "up";
        case Qt.Key_Down: return "down";
        case Qt.Key_Space: return "Space";
        case Qt.Key_Tab: return "Tab";
        case Qt.Key_Return: return "Return";
        case Qt.Key_Enter: return "Enter";
        case Qt.Key_Backspace: return "BackSpace";
        case Qt.Key_Delete: return "Delete";
        case Qt.Key_Home: return "Home";
        case Qt.Key_End: return "End";
        case Qt.Key_PageUp: return "Page_Up";
        case Qt.Key_PageDown: return "Page_Down";
        case Qt.Key_Print: return "Print";
        case Qt.Key_Escape: return "Escape";
        default:
            return event.text && event.text.length > 0 ? event.text.toUpperCase() : "";
        }
    }

    function shortcutFromEvent(event) {
        const name = keyName(event);
        if (name.length === 0)
            return "";
        const parts = [];
        if (event.modifiers & Qt.MetaModifier)
            parts.push("SUPER");
        if (event.modifiers & Qt.ControlModifier)
            parts.push("CTRL");
        if (event.modifiers & Qt.AltModifier)
            parts.push("ALT");
        if (event.modifiers & Qt.ShiftModifier)
            parts.push("SHIFT");
        parts.push(name);
        return parts.join(" + ");
    }

    function loadBindings() {
        if (busy)
            return;
        keybindingProcess.operation = "list";
        statusText = "Loading shortcuts…";
        statusOk = true;
        keybindingProcess.exec([Quickshell.shellDir + "/scripts/keybindings-manager.sh", "list"]);
    }

    function saveBindings() {
        if (busy || !dirty || validationError.length > 0)
            return;
        keybindingProcess.operation = "save";
        statusText = "Saving and reloading Hyprland…";
        statusOk = true;
        keybindingProcess.exec([Quickshell.shellDir + "/scripts/keybindings-manager.sh", "save", serializedBindings()]);
    }

    function resetBindings() {
        if (busy)
            return;
        if (!resetArmed) {
            resetArmed = true;
            resetTimer.restart();
            statusText = "Press Reset again to restore every default.";
            statusOk = false;
            return;
        }
        resetArmed = false;
        keybindingProcess.operation = "reset";
        statusText = "Restoring defaults…";
        statusOk = true;
        keybindingProcess.exec([Quickshell.shellDir + "/scripts/keybindings-manager.sh", "reset"]);
    }

    function handleProcessExit(exitCode) {
        const raw = keybindingStdout.text.trim();
        if (keybindingProcess.operation === "list") {
            if (exitCode !== 0) {
                statusText = "Could not load shortcuts.";
                statusOk = false;
                return;
            }
            try {
                bindings = JSON.parse(raw);
                savedSnapshot = serializedBindings();
                dirty = false;
                statusText = bindings.length + " shortcuts loaded";
                statusOk = true;
            } catch (error) {
                statusText = "Shortcut data is invalid.";
                statusOk = false;
            }
            return;
        }

        let response = null;
        try {
            response = JSON.parse(raw);
        } catch (error) {
        }
        statusText = response && response.message ? response.message : exitCode === 0 ? "Shortcuts saved." : "Could not save shortcuts.";
        statusOk = exitCode === 0;
        if (exitCode === 0)
            reloadTimer.restart();
    }

    Component.onCompleted: loadBindings()

    Timer {
        id: reloadTimer
        interval: 80
        repeat: false
        onTriggered: page.loadBindings()
    }

    Timer {
        id: resetTimer
        interval: 3000
        repeat: false
        onTriggered: page.resetArmed = false
    }

    Process {
        id: keybindingProcess
        property string operation: ""
        onExited: function(exitCode) { page.handleProcessExit(exitCode); }
        stdout: StdioCollector {
            id: keybindingStdout
            waitForEnd: true
        }
        stderr: StdioCollector {
            waitForEnd: true
        }
    }

    Column {
        id: content
        width: parent.width
        spacing: Tokens.space3

        SectionLabel {
            text: "Shortcuts"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        SettingsCard {
            width: parent.width
            height: 130
            fillColor: settings.cardColor

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Tokens.settingsRowInset
                anchors.rightMargin: Tokens.settingsRowInset
                spacing: Tokens.space3

                Row {
                    width: parent.width
                    height: 42
                    spacing: Tokens.space2

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        // Row leftovers: both action pills plus the two row gaps.
                        width: parent.width - saveButton.width - resetButton.width - Tokens.space2 * 2
                        spacing: Tokens.space0

                        Text {
                            width: parent.width
                            text: "All shortcuts"
                            color: settings.textColor
                            font.family: settings.titleFamily
                            font.weight: Tokens.weightEmphasis
                            font.pixelSize: Tokens.textBodyLarge
                        }

                        Text {
                            width: parent.width
                            text: page.validationError.length > 0 ? page.validationError : page.statusText
                            color: page.statusOk && page.validationError.length === 0 ? settings.mutedTextColor : settings.warningColor
                            font.family: settings.textFamily
                            font.weight: Tokens.weightBody
                            font.pixelSize: Tokens.textSmall
                            elide: Text.ElideRight
                        }
                    }

                    PillButton {
                        id: resetButton
                        anchors.verticalCenter: parent.verticalCenter
                        width: 66
                        label: page.resetArmed ? "Confirm" : "Reset"
                        interactive: !page.busy
                        selected: page.resetArmed
                        selectedColor: Qt.rgba(settings.warningColor.r, settings.warningColor.g, settings.warningColor.b, 0.27)
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        onClicked: page.resetBindings()
                    }

                    PillButton {
                        id: saveButton
                        anchors.verticalCenter: parent.verticalCenter
                        width: 64
                        label: page.busy ? "Wait" : "Save"
                        interactive: !page.busy && page.dirty && page.validationError.length === 0
                        selected: page.dirty && page.validationError.length === 0
                        selectedColor: settings.activeFillColor
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        onClicked: page.saveBindings()
                    }
                }

                TextField {
                    id: searchField
                    width: parent.width
                    height: Tokens.controlMedium
                    leftPadding: Tokens.space3
                    rightPadding: Tokens.space3
                    topPadding: 0
                    bottomPadding: 0
                    placeholderText: "Filter shortcuts (optional)"
                    placeholderTextColor: settings.mutedTextColor
                    color: settings.textColor
                    selectionColor: settings.accentColor
                    selectedTextColor: page.readableOn(settings.accentColor)
                    font.family: settings.textFamily
                    font.pixelSize: Tokens.textBody
                    verticalAlignment: TextInput.AlignVCenter
                    onActiveFocusChanged: {
                        settings.englishInputFocusChanged(activeFocus);
                    }
                    onTextChanged: page.searchText = text
                    background: Rectangle {
                        radius: Tokens.radiusTile
                        color: settings.mutedCardColor
                        border.color: searchField.activeFocus ? settings.accentColor : settings.softBorderColor
                        border.width: Tokens.borderThin
                    }
                }
            }
        }

        Repeater {
            model: page.visibleCategories

            Column {
                id: categoryGroup
                required property var modelData
                width: content.width
                spacing: Tokens.space3

                SectionLabel {
                    text: categoryGroup.modelData.name + "  ·  " + categoryGroup.modelData.bindings.length
                    textColor: settings.textColor
                    textFamily: settings.textFamily
                    topPadding: Tokens.space5 - Tokens.space3
                }

                Repeater {
                    model: categoryGroup.modelData.bindings

                    SettingsCard {
                        required property var modelData
                        width: categoryGroup.width
                        height: Tokens.settingsRowHeight
                        fillColor: settings.cardColor

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: Tokens.settingsRowInset
                            anchors.rightMargin: Tokens.settingsRowInset
                            spacing: Tokens.space3

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                // Row leftovers: shortcut field + record pill + two gaps.
                                width: parent.width - shortcutField.width - recordButton.width - Tokens.space3 * 2
                                spacing: Tokens.space0

                                Text {
                                    width: parent.width
                                    text: modelData.label
                                    color: settings.textColor
                                    font.family: settings.titleFamily
                                    font.weight: Tokens.weightEmphasis
                                    font.pixelSize: Tokens.textBodyLarge
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: "Default: " + modelData.default
                                    color: settings.mutedTextColor
                                    font.family: settings.textFamily
                                    font.weight: Tokens.weightBody
                                    font.pixelSize: Tokens.textSmall
                                    elide: Text.ElideRight
                                }
                            }

                            TextField {
                                id: shortcutField
                                property bool recording: false
                                anchors.verticalCenter: parent.verticalCenter
                                width: 190
                                height: Tokens.controlMedium
                                leftPadding: Tokens.padRow
                                rightPadding: Tokens.padRow
                                topPadding: 0
                                bottomPadding: 0
                                text: modelData.shortcut
                                color: settings.textColor
                                selectionColor: settings.accentColor
                                selectedTextColor: page.readableOn(settings.accentColor)
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true
                                font.family: settings.monoFamily
                                // Stays at the small step: a full "SUPER + SHIFT + Return"
                                // no longer fits the 190px field at textBody.
                                font.pixelSize: Tokens.textSmall
                                onActiveFocusChanged: {
                                    settings.englishInputFocusChanged(activeFocus);
                                }
                                onEditingFinished: page.updateShortcut(modelData.id, text)
                                Keys.onPressed: function(event) {
                                    if (!recording)
                                        return;
                                    event.accepted = true;
                                    if (event.key === Qt.Key_Escape) {
                                        event.accepted = true;
                                        recording = false;
                                        text = modelData.shortcut;
                                        return;
                                    }
                                    const value = page.shortcutFromEvent(event);
                                    if (value.length === 0)
                                        return;
                                    text = value;
                                    recording = false;
                                    page.updateShortcut(modelData.id, value);
                                }
                                background: Rectangle {
                                    radius: Tokens.radiusTile
                                    color: settings.mutedCardColor
                                    border.color: shortcutField.recording ? settings.accentColor : shortcutField.activeFocus ? settings.softBorderColor : "transparent"
                                    border.width: Tokens.borderThin
                                }
                            }

                            PillButton {
                                id: recordButton
                                anchors.verticalCenter: parent.verticalCenter
                                width: 60
                                label: shortcutField.recording ? "Press…" : "Record"
                                interactive: !page.busy
                                selected: shortcutField.recording
                                selectedColor: settings.activeFillColor
                                backgroundColor: settings.mutedCardColor
                                selectedTextColor: settings.textColor
                                mutedTextColor: settings.mutedTextColor
                                textFamily: settings.textFamily
                                textSize: Tokens.textSmall
                                onClicked: {
                                    shortcutField.recording = !shortcutField.recording;
                                    if (shortcutField.recording)
                                        shortcutField.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            width: parent.width
            height: page.visibleCategories.length === 0 ? 40 : 8
            visible: page.visibleCategories.length === 0
            text: "No shortcuts match your search."
            color: settings.mutedTextColor
            font.family: settings.textFamily
            font.pixelSize: Tokens.textBody
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
