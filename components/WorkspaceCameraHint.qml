import QtQuick

Row {
    id: hint

    required property var overview

    readonly property string carryAddress: overview && overview.carryAddress ? overview.carryAddress : ""
    readonly property int markedCount: overview && overview.markedAddresses ? overview.markedAddresses.length : 0
    readonly property int carryCount: overview && overview.carryCount ? overview.carryCount : 0
    readonly property string mode: carryAddress.length === 0 ? "idle" : overview.keyboardCarry ? "keys" : overview.stickyCarry ? "sticky" : "drag"
    readonly property var groups: {
        if (mode === "keys")
            return [
                { keys: ["←", "→"], action: "workspace" },
                { keys: ["Enter"], action: overview.carryStay ? "stay" : carryCount > 1 ? "drop " + carryCount : "drop" },
                { keys: ["Esc"], action: "cancel" }
            ];
        if (mode === "sticky")
            return [
                { keys: ["Click"], action: overview.carryStay ? "stay" : carryCount > 1 ? "drop " + carryCount : "drop" },
                { keys: ["Scroll"], action: "workspace" },
                { keys: ["Edge"], action: "next workspace" },
                { keys: ["Esc"], action: "cancel" }
            ];
        if (mode === "drag")
            return [
                { keys: ["Release"], action: overview.carryStay ? "stay" : carryCount > 1 ? "drop " + carryCount : "drop" },
                { keys: ["Edge"], action: "next workspace" },
                { keys: ["Esc"], action: "cancel" }
            ];
        return [
            { keys: ["Click"], action: "open" },
            { keys: ["Drag"], action: markedCount > 0 ? "move " + markedCount : "move" },
            { keys: ["Right-click"], action: markedCount > 0 ? "pick up " + markedCount : "pick up" },
            { keys: ["Space"], action: markedCount > 0 ? "carry " + markedCount : "carry" },
            { keys: ["Ctrl+Click", "M"], action: "mark" },
            { keys: ["A"], action: "mark all" },
            { keys: ["1–0"], action: "workspace" },
            { keys: ["Enter"], action: "open" },
            { keys: ["Super+R"], action: "enter" },
            { keys: ["Esc"], action: markedCount > 0 ? "clear marks" : "close" }
        ];
    }

    spacing: Tokens.space2

    Repeater {
        id: groupRepeater
        model: hint.groups

        delegate: Row {
            required property var modelData
            required property int index
            property var shortcutKeys: keyRepeater
            spacing: Tokens.space1

            Text {
                visible: index > 0
                text: "·"
                rightPadding: hint.spacing - parent.spacing
                color: hint.overview.mutedTextColor
                font.pixelSize: Tokens.textCaption
                style: Text.Outline
                styleColor: hint.overview.backgroundColor
            }

            Repeater {
                id: keyRepeater
                model: modelData.keys

                delegate: ShortcutHintKey {
                    required property string modelData
                    text: modelData
                    hintColor: hint.overview.mutedTextColor
                    hintOutlineColor: hint.overview.backgroundColor
                }
            }

            Text {
                text: modelData.action
                color: hint.overview.mutedTextColor
                font.pixelSize: Tokens.textCaption
                style: Text.Outline
                styleColor: hint.overview.backgroundColor
            }
        }
    }

    function pressLabel(label) {
        pressHint(label, 0, 0);
    }

    function pressHint(label, xDirection, yDirection) {
        if (label.length === 0)
            return;
        for (let i = 0; i < groupRepeater.count; i++) {
            const group = groupRepeater.itemAt(i);
            if (!group)
                continue;
            for (let j = 0; j < group.shortcutKeys.count; j++) {
                const shortcut = group.shortcutKeys.itemAt(j);
                if (shortcut && shortcut.text === label)
                    shortcut.press(xDirection, yDirection);
            }
        }
    }

    function press(key) {
        let label = "";
        let xDirection = 0;
        let yDirection = 0;
        if (key === Qt.Key_Escape)
            label = "Esc";
        else if (key === Qt.Key_Return || key === Qt.Key_Enter)
            label = "Enter";
        else if (key === Qt.Key_Space)
            label = "Space";
        else if (key === Qt.Key_M)
            label = "M";
        else if (key === Qt.Key_A)
            label = "A";
        else if (key >= Qt.Key_0 && key <= Qt.Key_9)
            label = "1–0";
        else if (key === Qt.Key_Left || key === Qt.Key_Up) {
            label = "←";
            xDirection = -1;
        } else if (key === Qt.Key_Right || key === Qt.Key_Down) {
            label = "→";
            xDirection = 1;
        }

        pressHint(label, xDirection, yDirection);
    }
}
