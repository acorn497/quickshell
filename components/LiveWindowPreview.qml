import QtQuick
import Quickshell.Wayland
import Quickshell.Widgets

Rectangle {
    id: preview

    signal clicked(int modifiers)
    signal dragStarted(string address, int workspaceId, real sceneX, real sceneY)
    signal dragMoved(string address, int workspaceId, real sceneX, real sceneY)
    signal dragFinished(string address, int workspaceId, real sceneX, real sceneY)
    signal dragCanceled()
    signal secondaryClicked(string address, int workspaceId, real sceneX, real sceneY)

    property var toplevel
    property bool previewLive: false
    // Camera previews use the app icon in the workspace marker instead.
    property bool showIconBadge: true
    property bool interactive: true
    property bool draggable: true
    // Some hosts render their own drag ghost and need the source tile to stay put.
    property bool moveWithDrag: true
    property bool dragging: false
    property string dragAddress: ""
    property int dragWorkspaceId: -1
    // True while this tile is the one being dragged and the cursor isn't
    // over any valid drop target (dims the tile and swaps the cursor).
    property bool invalidTarget: false
    property color invalidBorderColor: "#E8746B"
    property string iconSource: ""
    property string fallbackText: ""
    property color fillColor: "#283F4A3F"
    property color hoverColor: fillColor
    property color borderColor: "#22FFFFFF"
    property color inkColor: "#FFFFFF"
    property color overlayColor: "transparent"
    property color textColor: "#F4FAEE"
    property string textFamily: "SF Pro Text"
    property int textSize: Tokens.textCaption
    property int iconSize: 34
    readonly property real pressFractionX: width > 0 ? Math.max(0, Math.min(1, previewMouse.pressX / width)) : 0.5
    readonly property real pressFractionY: height > 0 ? Math.max(0, Math.min(1, previewMouse.pressY / height)) : 0.5

    // The Repeater above rebuilds its model from live client/toplevel data,
    // which can destroy this delegate mid-drag (e.g. a hyprctl refresh
    // reordering siblings) without onReleased/onCanceled ever firing. That's
    // the one drag-exit path with no MouseArea signal to hook, so catch it
    // here — otherwise the manager's drag state (and its ghost) never clears.
    Component.onDestruction: {
        if (dragging)
            dragCanceled();
    }

    radius: Tokens.radiusChip
    color: dragging || previewMouse.containsMouse ? hoverColor : fillColor
    opacity: dragging && invalidTarget ? 0.68 : 1
    border.color: dragging && invalidTarget ? invalidBorderColor : borderColor
    border.width: Tokens.borderThin
    clip: true
    Drag.active: dragging
    Drag.source: preview
    Drag.hotSpot.x: previewMouse.mouseX
    Drag.hotSpot.y: previewMouse.mouseY

    ScreencopyView {
        id: screencopy

        anchors.fill: parent
        captureSource: preview.previewLive ? preview.toplevel : null
        live: preview.previewLive
        constraintSize: Qt.size(Math.max(1, preview.width), Math.max(1, preview.height))
    }

    Rectangle {
        anchors.fill: parent
        color: overlayColor
        visible: !screencopy.hasContent
    }

    Rectangle {
        id: iconBadge

        anchors.centerIn: parent
        width: preview.iconSize
        height: width
        radius: Tokens.radiusChip
        color: Qt.rgba(preview.inkColor.r, preview.inkColor.g, preview.inkColor.b, screencopy.hasContent ? 0.26 : 0.14)
        border.color: Qt.rgba(preview.inkColor.r, preview.inkColor.g, preview.inkColor.b, 0.16)
        border.width: Tokens.borderThin
        visible: preview.showIconBadge && preview.iconSource.length > 0
        z: 3

        IconImage {
            anchors.centerIn: parent
            width: parent.width - Tokens.space2
            height: parent.height - Tokens.space2
            source: preview.iconSource
        }
    }

    Text {
        anchors.centerIn: parent
        width: parent.width - Tokens.space2
        visible: !screencopy.hasContent && preview.iconSource.length === 0 && fallbackText.length > 0
        text: fallbackText
        color: textColor
        opacity: 0.72
        font.family: textFamily
        font.pixelSize: textSize
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
    }

    MouseArea {
        id: previewMouse

        property real pressX: 0
        property real pressY: 0

        anchors.fill: parent
        enabled: preview.interactive
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: preview.dragging ? (preview.invalidTarget ? Qt.ForbiddenCursor : Qt.DragMoveCursor) : Qt.PointingHandCursor
        drag.target: preview.moveWithDrag ? preview : null
        drag.threshold: 8
        onPressed: function(mouse) {
            pressX = mouse.x;
            pressY = mouse.y;
            if (mouse.button === Qt.LeftButton)
                preview.dragging = false;
        }
        onPositionChanged: function(mouse) {
            // hoverEnabled makes this signal fire on plain hover too (no
            // button down), in which case pressX/pressY are still their
            // (0,0) default — every hover motion more than 8px from the
            // tile's top-left corner would otherwise read as a drag past
            // threshold and fire a bogus dragStarted.
            if (!pressed || !(mouse.buttons & Qt.LeftButton))
                return;

            const distance = Math.sqrt(Math.pow(mouse.x - pressX, 2) + Math.pow(mouse.y - pressY, 2));
            const point = preview.mapToItem(null, mouse.x, mouse.y);

            if (!preview.dragging && preview.draggable && distance >= 8 && preview.dragAddress.length > 0) {
                preview.dragging = true;
                preview.dragStarted(preview.dragAddress, preview.dragWorkspaceId, point.x, point.y);
            }

            if (preview.dragging)
                preview.dragMoved(preview.dragAddress, preview.dragWorkspaceId, point.x, point.y);
        }
        onReleased: function(mouse) {
            const point = preview.mapToItem(null, mouse.x, mouse.y);

            if (mouse.button === Qt.RightButton) {
                if (!preview.dragging && containsMouse && preview.draggable && preview.dragAddress.length > 0)
                    preview.secondaryClicked(preview.dragAddress, preview.dragWorkspaceId, point.x, point.y);
                return;
            }

            if (preview.dragging)
                preview.dragFinished(preview.dragAddress, preview.dragWorkspaceId, point.x, point.y);
            else
                preview.clicked(mouse.modifiers);

            preview.dragging = false;
            if (preview.moveWithDrag) {
                preview.x = 0;
                preview.y = 0;
            }
        }
        onCanceled: {
            preview.dragging = false;
            if (preview.moveWithDrag) {
                preview.x = 0;
                preview.y = 0;
            }
            preview.dragCanceled();
        }
    }

    Behavior on color {
        ColorAnimation {
            duration: Tokens.durFast
            easing.type: Tokens.easeStandard
        }
    }

    Behavior on border.color {
        ColorAnimation {
            duration: Tokens.durFast
            easing.type: Tokens.easeStandard
        }
    }

    Behavior on opacity {
        NumberAnimation {
            duration: Tokens.durFast
            easing.type: Tokens.easeStandard
        }
    }
}
