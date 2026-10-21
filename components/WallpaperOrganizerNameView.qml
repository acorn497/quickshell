import QtQuick
import Quickshell

// Name step: every boxed slide with its old name struck and its new name below. Geometry is the mockup's
// (page coordinates minus the table origin 64,72). Only the rows near the viewport hold live slides.
Item {
    id: view

    property var organizer: null

    readonly property int columns: 10
    readonly property int pitchX: 166
    readonly property int pitchY: 164
    readonly property real originX: 71
    readonly property real originY: 58
    readonly property int visibleRows: 4
    readonly property var templates: [
        { key: "folder", label: "{folder}-{nnn}" },
        { key: "tonehue", label: "{tone}-{hue}-{nnn}" },
        { key: "keep", label: "Keep names" }
    ]

    property real scrollPos: 0
    readonly property var paths: boxedPaths()
    readonly property var names: newNames()
    readonly property int rowCount: Math.ceil(paths.length / columns)
    readonly property int maxScroll: Math.max(0, rowCount - visibleRows)
    readonly property int templateIndex: templateIndexOf(organizer ? organizer.nameTemplate : "folder")
    readonly property string headerString: paths.length + " slides · template " + (templateIndex + 1) + " of " + templates.length

    width: 1792
    height: 780

    Binding {
        target: view.organizer
        property: "headerText"
        value: view.headerString
        when: view.organizer !== null
    }

    function boxedPaths() {
        if (!organizer)
            return [];
        organizer.planRevision;
        return organizer.inboxPaths().filter(path => !!organizer.boxOf[path]);
    }

    function newNames() {
        if (!organizer)
            return ({});
        organizer.planRevision;
        organizer.nameTemplate;
        const out = {};
        for (const path of paths)
            out[path] = organizer.newNameFor(path);
        return out;
    }

    function oldNameOf(path) {
        const record = organizer ? organizer.imageFor(path) : null;
        return record ? record.name : path.split("/").pop();
    }

    function templateIndexOf(key) {
        for (let i = 0; i < templates.length; i++)
            if (templates[i].key === key)
                return i;
        return 0;
    }

    function scrollTo(row) {
        scrollPos = Math.max(0, Math.min(maxScroll, row));
        requestVisible();
    }

    function requestVisible() {
        const first = Math.max(0, Math.floor(scrollPos) - 1) * columns;
        const last = Math.min(paths.length, (Math.floor(scrollPos) + visibleRows + 2) * columns);
        WallpaperService.requestThumbs(paths.slice(first, last));
    }

    onPathsChanged: {
        scrollTo(scrollPos);
        requestVisible();
    }

    Component.onCompleted: requestVisible()

    function setTemplate(index) {
        organizer.nameTemplate = templates[(index + templates.length) % templates.length].key;
    }

    function handleKey(event) {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            return false;
        const key = event.key;
        if (key === Qt.Key_Tab) {
            setTemplate(templateIndex + 1);
            return true;
        }
        if (key === Qt.Key_Backtab) {
            setTemplate(templateIndex - 1);
            return true;
        }
        if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            organizer.go("confirm");
            return true;
        }
        if (key === Qt.Key_Down) {
            scrollTo(Math.round(scrollPos) + 1);
            return true;
        }
        if (key === Qt.Key_Up) {
            scrollTo(Math.round(scrollPos) - 1);
            return true;
        }
        if (key === Qt.Key_PageDown) {
            scrollTo(Math.round(scrollPos) + visibleRows);
            return true;
        }
        if (key === Qt.Key_PageUp) {
            scrollTo(Math.round(scrollPos) - visibleRows);
            return true;
        }
        if (key === Qt.Key_Home) {
            scrollTo(0);
            return true;
        }
        if (key === Qt.Key_End) {
            scrollTo(maxScroll);
            return true;
        }
        return false;
    }

    Behavior on scrollPos { NumberAnimation { duration: Tokens.durSlow; easing.type: Easing.OutCubic } }

    Item {
        id: gridClip
        width: view.width
        height: 742
        clip: true

        Item {
            id: grid
            y: -view.scrollPos * view.pitchY

            Repeater {
                model: view.paths.length

                delegate: Loader {
                    id: cell
                    required property int index
                    readonly property int gridRow: Math.floor(index / view.columns)
                    active: gridRow >= Math.floor(view.scrollPos) - 1 && gridRow <= Math.floor(view.scrollPos) + view.visibleRows + 1
                    x: view.originX + (index % view.columns) * view.pitchX
                    y: view.originY + gridRow * view.pitchY

                    sourceComponent: WallpaperOrganizerSlide {
                        readonly property string cellPath: view.paths[cell.index] || ""
                        path: cellPath
                        slideScale: 1
                        seed: cell.index
                        caption: view.names[cellPath] || ""
                        caption2: view.oldNameOf(cellPath)
                        textFamily: view.organizer ? view.organizer.textFamily : ""
                        monoFamily: view.organizer ? view.organizer.monoFamily : ""
                    }
                }
            }
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => view.scrollTo(Math.round(view.scrollPos) + (event.angleDelta.y < 0 ? 1 : -1))
        }
    }

    Text {
        visible: view.paths.length === 0
        anchors.centerIn: parent
        text: "No boxed slides to rename"
        color: Qt.rgba(0.08, 0.08, 0.08, 0.5)
        font.family: view.organizer ? view.organizer.titleFamily : ""
        font.pixelSize: 20
    }

    Row {
        id: chips
        anchors.right: parent.right
        anchors.rightMargin: 31
        y: 752
        spacing: 12

        Repeater {
            model: view.templates

            delegate: WallpaperOrganizerTape {
                required property var modelData
                required property int index
                plain: true
                clickable: true
                on: view.templateIndex === index
                monoFamily: view.organizer ? view.organizer.monoFamily : ""
                text: modelData.label
                onClicked: view.setTemplate(index)
            }
        }
    }

    HintRow {
        x: 48
        y: 754
        fontFamily: view.organizer ? view.organizer.textFamily : ""
        hints: [
            { keys: "Tab", label: "Template" },
            { keys: "Enter", label: "Review and apply" }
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
