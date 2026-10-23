import QtQuick

// Crop a photo to the screen's aspect ratio. Fills its parent; the host shows/hides it and calls start().
// Everything is kept in pixels of the (EXIF-rotated) image as integers: the frame is `frameW` wide,
// its height follows from `targetAspect`, and it never leaves the image. The host passes
// imageWidth/imageHeight as WallpaperService.imageInfo reports them (already oriented), and the
// Image below uses autoTransform so what is drawn has the same orientation.
Item {
    id: root

    property url source
    property int imageWidth: 0
    property int imageHeight: 0
    property real targetAspect: 16 / 9
    // Output size is compared with the screen; 0 asks WallpaperService for the primary screen.
    property int screenWidth: 0
    property int screenHeight: 0
    // The host sets this while the crop is being written: input is ignored and the caption says so.
    property bool busy: false
    // A line of muted text next to the size, e.g. why the last crop failed.
    property string notice: ""
    // Optional {x, y, w, h} in image pixels (WallpaperService.cropFor): start there instead of the biggest frame.
    property var initialRect: null

    property color textColor: "#F4FAEE"
    property color mutedTextColor: "#C8D9C1"
    property color accentColor: "#8FEA63"
    property color backgroundColor: "#1B211D"
    property string textFamily: ""

    // Frame in image pixels. frameH is derived so the aspect cannot drift.
    property int frameX: 0
    property int frameY: 0
    property int frameW: 1
    readonly property int frameH: heightFor(frameW)
    property int targetW: 1920

    // Display scale (screen px per image px) and the image's rect inside the stage.
    readonly property real viewScale: imageWidth > 0 && imageHeight > 0
        ? Math.min(stage.width / imageWidth, stage.height / imageHeight) : 1
    readonly property real upscale: frameW > 0 ? targetW / frameW : 1

    // rect is {x, y, w, h} in image pixels, integers.
    signal accepted(var rect)
    signal cancelled()

    function maxFrameW() {
        return Math.max(1, Math.min(imageWidth, Math.floor(imageHeight * targetAspect + 0.000001)));
    }

    // Smallest frame: half the screen's width, but never more than the biggest frame that fits.
    function minFrameW() {
        return Math.min(maxFrameW(), Math.max(1, Math.ceil(targetW / 2)));
    }

    function heightFor(width) {
        return Math.max(1, Math.min(Math.max(1, imageHeight), Math.round(width / targetAspect)));
    }

    function clampW(width) {
        return Math.max(minFrameW(), Math.min(maxFrameW(), Math.round(width)));
    }

    function place(x, y, width) {
        const w = clampW(width);
        const h = heightFor(w);
        frameW = w;
        frameX = Math.max(0, Math.min(imageWidth - w, Math.round(x)));
        frameY = Math.max(0, Math.min(imageHeight - h, Math.round(y)));
    }

    function nudge(dx, dy) {
        place(frameX + dx, frameY + dy, frameW);
    }

    // Grows or shrinks around the frame's centre.
    function resizeBy(delta) {
        const w = clampW(frameW + delta);
        place(frameX + (frameW - w) / 2, frameY + (frameH - heightFor(w)) / 2, w);
    }

    function reset() {
        const screen = WallpaperService.screenPixels();
        targetW = screenWidth > 0 ? screenWidth : screen.width;
        const r = initialRect;
        if (r && r.w > 0 && r.h > 0 && r.x >= 0 && r.y >= 0 && r.x + r.w <= imageWidth && r.y + r.h <= imageHeight) {
            // place() re-derives the height from the aspect and clamps to the allowed size range.
            place(r.x, r.y, r.w);
            return;
        }
        const w = maxFrameW();
        place((imageWidth - w) / 2, (imageHeight - heightFor(w)) / 2, w);
    }

    function start() {
        reset();
        fadeIn.restart();
        keys.forceActiveFocus();
    }

    function accept() {
        if (busy || imageWidth <= 0 || imageHeight <= 0)
            return;
        accepted({ x: frameX, y: frameY, w: frameW, h: frameH });
    }

    function growStep() {
        return Math.max(8, Math.round(maxFrameW() * 0.04));
    }

    function keyLabel(key) {
        switch (key) {
        case Qt.Key_Left: return "←";
        case Qt.Key_Right: return "→";
        case Qt.Key_Up: return "↑";
        case Qt.Key_Down: return "↓";
        case Qt.Key_Return:
        case Qt.Key_Enter: return "↵";
        case Qt.Key_Escape: return "Esc";
        case Qt.Key_Plus:
        case Qt.Key_Equal: return "+";
        case Qt.Key_Minus:
        case Qt.Key_Underscore: return "−";
        default: return "";
        }
    }

    onImageWidthChanged: if (visible) reset()
    onImageHeightChanged: if (visible) reset()
    onTargetAspectChanged: if (visible) reset()

    NumberAnimation {
        id: fadeIn

        target: root
        property: "opacity"
        from: 0
        to: 1
        duration: Tokens.durMedium
    }

    // Opaque so the panel underneath (grid, preview) does not show through.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(root.backgroundColor.r, root.backgroundColor.g, root.backgroundColor.b, 1)
    }

    // Swallows pointer input meant for the panel underneath, wherever it lands on the cropper.
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onWheel: function(wheel) { wheel.accepted = true; }
    }

    Item {
        id: stage

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            bottom: caption.top
            margins: Tokens.space4
        }

        Item {
            id: view

            width: Math.round(root.imageWidth * root.viewScale)
            height: Math.round(root.imageHeight * root.viewScale)
            x: Math.round((stage.width - width) / 2)
            y: Math.round((stage.height - height) / 2)

            readonly property real fx: Math.round(root.frameX * root.viewScale)
            readonly property real fy: Math.round(root.frameY * root.viewScale)
            readonly property real fw: Math.round(root.frameW * root.viewScale)
            readonly property real fh: Math.round(root.frameH * root.viewScale)

            Image {
                anchors.fill: parent
                source: root.source
                autoTransform: true
                asynchronous: true
                cache: false
                fillMode: Image.Stretch
                // Fits inside the box, so a 5K photo is never decoded at full size.
                sourceSize: Qt.size(2560, 2560)
            }

            Rectangle { x: 0; y: 0; width: view.width; height: view.fy; color: "#A6000000" }
            Rectangle { x: 0; y: view.fy + view.fh; width: view.width; height: view.height - view.fy - view.fh; color: "#A6000000" }
            Rectangle { x: 0; y: view.fy; width: view.fx; height: view.fh; color: "#A6000000" }
            Rectangle { x: view.fx + view.fw; y: view.fy; width: view.width - view.fx - view.fw; height: view.fh; color: "#A6000000" }

            // Rule-of-thirds guides.
            Repeater {
                model: 2

                Rectangle {
                    required property int index

                    x: view.fx + Math.round(view.fw * (index + 1) / 3)
                    y: view.fy
                    width: 1
                    height: view.fh
                    color: Qt.rgba(1, 1, 1, 0.32)
                }
            }

            Repeater {
                model: 2

                Rectangle {
                    required property int index

                    x: view.fx
                    y: view.fy + Math.round(view.fh * (index + 1) / 3)
                    width: view.fw
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.32)
                }
            }

            Rectangle {
                x: view.fx
                y: view.fy
                width: view.fw
                height: view.fh
                color: "transparent"
                border.width: Tokens.borderThick
                border.color: root.accentColor
            }
        }

        MouseArea {
            id: dragArea

            property real startMouseX: 0
            property real startMouseY: 0
            property int startFrameX: 0
            property int startFrameY: 0

            anchors.fill: parent
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            enabled: !root.busy

            onPressed: function(mouse) {
                const ix = (mouse.x - view.x) / root.viewScale;
                const iy = (mouse.y - view.y) / root.viewScale;
                const inside = ix >= root.frameX && ix <= root.frameX + root.frameW
                    && iy >= root.frameY && iy <= root.frameY + root.frameH;
                // A press outside the frame brings the frame to the pointer first.
                if (!inside)
                    root.place(ix - root.frameW / 2, iy - root.frameH / 2, root.frameW);
                startMouseX = mouse.x;
                startMouseY = mouse.y;
                startFrameX = root.frameX;
                startFrameY = root.frameY;
                keys.forceActiveFocus();
            }

            onPositionChanged: function(mouse) {
                if (!pressed)
                    return;
                root.place(startFrameX + (mouse.x - startMouseX) / root.viewScale,
                           startFrameY + (mouse.y - startMouseY) / root.viewScale, root.frameW);
            }

            onWheel: function(wheel) {
                if (wheel.angleDelta.y !== 0)
                    root.resizeBy((wheel.angleDelta.y > 0 ? 1 : -1) * root.growStep());
                wheel.accepted = true;
            }
        }
    }

    Row {
        id: caption

        height: Tokens.space5 + Tokens.space2
        spacing: Tokens.space3
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: hintBar.top
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.busy ? "Cropping…" : root.frameW + " × " + root.frameH
            color: root.textColor
            font.family: root.textFamily
            font.pixelSize: Tokens.textBody
            font.weight: Tokens.weightEmphasis
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.busy && (root.notice.length > 0 || root.upscale >= 1.05)
            text: root.notice.length > 0 ? root.notice : "Upscaled ×" + root.upscale.toFixed(1)
            color: root.mutedTextColor
            font.family: root.textFamily
            font.pixelSize: Tokens.textSmall
        }
    }

    Item {
        id: hintBar

        height: Tokens.wallpaperBrowserHintHeight
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }

        KeycapHintRow {
            id: hints

            groups: [
                { keys: ["↑", "↓", "←", "→"], label: "Move" },
                { keys: ["+", "−"], label: "Size" },
                { keys: ["↵"], label: "Crop & apply" },
                { keys: ["Esc"], label: "Cancel" }
            ]
            textColor: root.textColor
            accentColor: root.accentColor
            fontFamily: root.textFamily
            anchors.centerIn: parent
        }
    }

    Item {
        id: keys

        focus: true

        Keys.onPressed: function(event) {
            event.accepted = true;
            if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                return;
            const label = root.keyLabel(event.key);
            const step = Math.max(1, Math.round((event.modifiers & Qt.ShiftModifier ? 48 : 8) / root.viewScale));
            let handled = true;
            switch (event.key) {
            case Qt.Key_Left:
                root.nudge(-step, 0);
                break;
            case Qt.Key_Right:
                root.nudge(step, 0);
                break;
            case Qt.Key_Up:
                root.nudge(0, -step);
                break;
            case Qt.Key_Down:
                root.nudge(0, step);
                break;
            case Qt.Key_Plus:
            case Qt.Key_Equal:
                root.resizeBy(root.growStep());
                break;
            case Qt.Key_Minus:
            case Qt.Key_Underscore:
                root.resizeBy(-root.growStep());
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
                if (!event.isAutoRepeat)
                    root.accept();
                break;
            case Qt.Key_Escape:
                if (!event.isAutoRepeat)
                    root.cancelled();
                break;
            default:
                handled = false;
            }
            if (handled)
                hints.press(label);
        }

        Keys.onReleased: function(event) {
            if (!event.isAutoRepeat)
                hints.release(root.keyLabel(event.key));
        }
    }
}
