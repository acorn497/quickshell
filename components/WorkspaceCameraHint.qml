import QtQuick

KeycapHintRow {
    id: hint

    required property var overview

    readonly property string carryAddress: overview && overview.carryAddress ? overview.carryAddress : ""
    readonly property int markedCount: overview && overview.markedAddresses ? overview.markedAddresses.length : 0
    readonly property int carryCount: overview && overview.carryCount ? overview.carryCount : 0
    readonly property string mode: carryAddress.length === 0 ? "idle" : overview.keyboardCarry ? "keys" : overview.stickyCarry ? "sticky" : "drag"
    readonly property var hintGroups: {
        if (mode === "keys")
            return [
                { keys: ["←", "→"], label: "Workspace" },
                { keys: ["↵"], label: overview.carryStay ? "Stay" : carryCount > 1 ? "Drop " + carryCount : "Drop" },
                { keys: ["Esc"], label: "Cancel" }
            ];
        if (mode === "sticky")
            return [
                { keys: ["Click"], label: overview.carryStay ? "Stay" : carryCount > 1 ? "Drop " + carryCount : "Drop" },
                { keys: ["Scroll"], label: "Workspace" },
                { keys: ["Edge"], label: "Next workspace" },
                { keys: ["Esc"], label: "Cancel" }
            ];
        if (mode === "drag")
            return [
                { keys: ["Release"], label: overview.carryStay ? "Stay" : carryCount > 1 ? "Drop " + carryCount : "Drop" },
                { keys: ["Edge"], label: "Next workspace" },
                { keys: ["Esc"], label: "Cancel" }
            ];
        return [
            { keys: ["Click"], label: "Open" },
            { keys: ["Drag"], label: markedCount > 0 ? "Move " + markedCount : "Move" },
            { keys: ["Right-click"], label: markedCount > 0 ? "Pick up " + markedCount : "Pick up" },
            { keys: ["Space"], label: markedCount > 0 ? "Carry " + markedCount : "Carry" },
            { keys: ["Ctrl+Click", "M"], label: "Mark" },
            { keys: ["A"], label: "Mark all" },
            { keys: ["1–0"], label: "Workspace" },
            { keys: ["↵"], label: "Open" },
            { keys: ["Super+R"], label: "Enter" },
            { keys: ["Esc"], label: markedCount > 0 ? "Clear marks" : "Close" }
        ];
    }

    groups: hintGroups
    textColor: hint.overview.textColor
    accentColor: hint.overview.accentColor
    fontFamily: hint.overview.textFamily

    function pressLabel(label) {
        if (label.length > 0)
            flash(label);
    }

    function labelFor(key) {
        let label = "";
        if (key === Qt.Key_Escape)
            label = "Esc";
        else if (key === Qt.Key_Return || key === Qt.Key_Enter)
            label = "↵";
        else if (key === Qt.Key_Space)
            label = "Space";
        else if (key === Qt.Key_M)
            label = "M";
        else if (key === Qt.Key_A)
            label = "A";
        else if (key >= Qt.Key_0 && key <= Qt.Key_9)
            label = "1–0";
        else if (key === Qt.Key_Left || key === Qt.Key_Up)
            label = "←";
        else if (key === Qt.Key_Right || key === Qt.Key_Down)
            label = "→";
        return label;
    }

    // Named apart from KeycapHintRow's press()/release(), which take labels.
    function pressKey(key) {
        press(labelFor(key));
    }

    function releaseKey(key) {
        release(labelFor(key));
    }
}
