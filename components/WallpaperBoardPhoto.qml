import QtQuick
import QtQuick.Effects

Item {
    id: root

    property string source: ""
    property real tilt: 0
    property bool hovered: false
    property bool focused: false
    property bool favorite: false
    property bool pinVisible: true
    property real printBorder: Tokens.wallpaperBoardPrintBorder
    property bool dimmed: false
    property color accentColor: "#8FEA63"
    property color paperColor: "#F4F1EA"

    // Ambient motion, set by the board.
    property real swayAmount: 0
    property real swayPhase: 0
    property real lean: 0
    property bool showFocusRing: true
    property bool flipped: false

    signal clicked()
    signal carryStarted(real grabX, real grabY)
    signal carryMoved(real sceneX, real sceneY)
    signal carryEnded(real sceneX, real sceneY)
    signal hoverChanged(bool on)

    readonly property real imageWidth: Tokens.wallpaperBoardPhotoWidth
    readonly property bool imageReady: photoImage.status === Image.Ready
    readonly property real imageHeight: Tokens.wallpaperBoardPhotoHeight
    readonly property int focusRingGap: 3
    readonly property real pinY: -Tokens.space1
    readonly property string fileName: {
        const text = String(root.source);
        const base = text.substring(text.lastIndexOf("/") + 1).replace(/\.[^.]*$/, "");
        try { return decodeURIComponent(base); } catch (error) { return base; }
    }
    width: imageWidth + printBorder * 2
    height: imageHeight + printBorder * 2

    // Each animated value has one binding and at most one Behavior, so no
    // Behavior ever retargets while another binding keeps moving its input.
    property real restRotation: hovered ? 0 : tilt
    Behavior on restRotation { NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }
    property real hoverScale: hovered ? 1.04 : 1
    Behavior on hoverScale { NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }
    property real hoverLift: hovered ? 4 : 0
    Behavior on hoverLift { NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }
    property real dimAlpha: dimmed ? 0.35 : 1
    Behavior on dimAlpha { NumberAnimation { duration: Tokens.durFast } }
    // Focus lifts the print a little off the board: a longer, softer shadow, no scale (the board's
    // focus ring is drawn at the unscaled size).
    property real shadowDrop: hovered ? 22 : focused ? 17 : 12
    Behavior on shadowDrop { NumberAnimation { duration: Tokens.durFast; easing.type: Easing.OutCubic } }
    property real shadowSoft: hovered ? 0.8 : focused ? 0.66 : 0.52
    Behavior on shadowSoft { NumberAnimation { duration: Tokens.durFast } }
    property real flipAngle: flipped ? 180 : 0
    Behavior on flipAngle { NumberAnimation { duration: Tokens.durModalEnter; easing.type: Easing.InOutCubic } }

    rotation: restRotation + lean
    scale: hoverScale * bounce * dropScale
    opacity: dimAlpha * dropAlpha
    transform: [
        Translate { y: -root.hoverLift - root.dropY },
        Rotation {
            origin.x: root.width / 2
            origin.y: root.pinY + Tokens.wallpaperBoardPinSize / 2
            axis: Qt.vector3d(0, 0, 1)
            angle: root.swayAngle
        },
        Rotation {
            origin.x: root.width / 2
            origin.y: root.height / 2
            axis: Qt.vector3d(0, 1, 0)
            angle: root.flipAngle
        }
    ]

    // Drop-in, pin and bounce state. Written only by the functions below and their animations.
    property real dropY: 0
    property real dropAlpha: 1
    property real dropScale: 1
    property real bounce: 1
    property real pinOffsetY: 0
    property real pinScale: 1
    property real pinAlpha: 1
    property real swayClock: 0
    readonly property real swayAngle: swayAmount * Math.sin(2 * Math.PI * (swayClock + swayPhase))

    function dropIn(delayMs) {
        dropAnim.stop();
        pinPopAnim.stop();
        pinInAnim.stop();
        dropY = Tokens.wallpaperBoardDropHeight;
        dropAlpha = 0;
        dropScale = 1.06;
        pinAlpha = 0;
        dropAnim.delayMs = Math.max(0, delayMs);
        dropAnim.start();
    }

    function popPin() {
        pinInAnim.stop();
        pinPopAnim.restart();
    }

    function pinIn() {
        pinPopAnim.stop();
        pinAlpha = 1;
        pinInAnim.restart();
    }

    SequentialAnimation {
        id: dropAnim
        property int delayMs: 0
        PauseAnimation { duration: dropAnim.delayMs }
        ParallelAnimation {
            NumberAnimation { target: root; property: "dropY"; to: 0; duration: Tokens.wallpaperBoardDropDuration; easing.type: Easing.OutBack }
            NumberAnimation { target: root; property: "dropAlpha"; to: 1; duration: Tokens.wallpaperBoardDropDuration; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "dropScale"; to: 1; duration: Tokens.wallpaperBoardDropDuration; easing.type: Easing.OutCubic }
        }
        ScriptAction { script: root.pinIn() }
    }

    ParallelAnimation {
        id: pinPopAnim
        NumberAnimation { target: root; property: "pinOffsetY"; from: 0; to: -16; duration: Tokens.wallpaperBoardPinDuration; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "pinScale"; from: 1; to: 1.2; duration: Tokens.wallpaperBoardPinDuration; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "pinAlpha"; from: 1; to: 0; duration: Tokens.wallpaperBoardPinDuration; easing.type: Easing.InQuad }
    }

    ParallelAnimation {
        id: pinInAnim
        NumberAnimation { target: root; property: "pinOffsetY"; from: -16; to: 0; duration: Tokens.wallpaperBoardPinDuration; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "pinScale"; from: 1.25; to: 1; duration: Tokens.wallpaperBoardPinDuration; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "bounce"; from: 1.02; to: 1; duration: Tokens.wallpaperBoardPinDuration; easing.type: Easing.OutCubic }
    }

    NumberAnimation {
        id: swayAnim
        target: root
        property: "swayClock"
        from: 0
        to: 1
        duration: Tokens.wallpaperBoardSwayPeriod
        loops: Animation.Infinite
        running: root.swayAmount > 0 && root.visible
    }

    NumberAnimation {
        id: glintAnim
        target: glint
        property: "x"
        from: -4
        to: pin.width + 4
        duration: Tokens.durModalEnter
        easing.type: Easing.OutCubic
    }

    onFocusedChanged: if (focused) glintAnim.restart()

    Rectangle {
        id: paper
        anchors.fill: parent
        color: root.paperColor
        radius: 3
        visible: root.flipAngle < 90
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#B3000000"
            shadowBlur: root.shadowSoft
            shadowVerticalOffset: root.shadowDrop
            shadowHorizontalOffset: 0
        }
    }

    Item {
        id: backFace
        anchors.fill: parent
        visible: root.flipAngle >= 90
        transform: Rotation {
            origin.x: backFace.width / 2
            origin.y: backFace.height / 2
            axis: Qt.vector3d(0, 1, 0)
            angle: 180
        }
        Rectangle {
            anchors.fill: parent
            color: Qt.darker(root.paperColor, 1.06)
            radius: 3
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#B3000000"
                shadowBlur: root.shadowSoft
                shadowVerticalOffset: root.shadowDrop
                shadowHorizontalOffset: 0
            }
        }
        Text {
            anchors.centerIn: parent
            width: parent.width - root.printBorder * 4
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideMiddle
            text: root.fileName
            color: Qt.rgba(0.1, 0.08, 0.06, 0.35)
            font.italic: true
            font.pixelSize: Tokens.textCaption
            rotation: -2
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: root.focused && root.showFocusRing ? -(root.focusRingGap + 2) : 0
        color: "transparent"
        radius: 5
        border.width: root.focused && root.showFocusRing ? 2 : 0
        border.color: root.accentColor
        z: 4
    }

    Image {
        id: photoImage
        x: root.printBorder
        y: root.printBorder
        width: root.imageWidth
        height: root.imageHeight
        source: root.source
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        visible: root.flipAngle < 90
        opacity: status === Image.Ready ? 1 : 0
        layer.enabled: root.dimmed && status === Image.Ready
        layer.effect: MultiEffect { blurEnabled: true; blur: 0.22; saturation: -0.7 }
    }

    Item {
        x: root.printBorder
        y: root.printBorder
        width: root.imageWidth
        height: root.imageHeight
        visible: root.flipAngle < 90 && photoImage.status !== Image.Ready
        clip: true
        Rectangle { anchors.fill: parent; color: "#D7D2C8" }
        Repeater {
            model: 42
            Rectangle {
                required property int index
                x: (index * 47) % Math.max(1, parent.width)
                y: (index * 83) % Math.max(1, parent.height)
                width: 1
                height: 1
                radius: 1
                color: "#55766B5D"
            }
        }
    }

    Rectangle {
        id: pin
        visible: root.pinVisible
        width: Tokens.wallpaperBoardPinSize
        height: Tokens.wallpaperBoardPinSize
        x: (root.width - width) / 2
        y: root.pinY + root.pinOffsetY
        scale: root.pinScale
        opacity: root.pinAlpha
        radius: width / 2
        color: root.accentColor
        clip: true
        z: 6
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#99000000"; shadowBlur: 0.2; shadowVerticalOffset: 2 }
        Rectangle { x: Tokens.space0; y: Tokens.space0; width: Tokens.space1; height: Tokens.space0 + 1; radius: height / 2; color: "white" }
        // `clip` only cuts to the pin's square, so the slanted glint is masked to the round head;
        // otherwise its ends showed as a diagonal stroke past the pin's right side.
        Item {
            anchors.fill: parent
            visible: glintAnim.running
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: glintMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }

            Rectangle {
                id: glint
                width: 2
                height: pin.height * 2
                y: -pin.height / 2
                x: -4
                rotation: 30
                color: "white"
                opacity: 0.85
            }
        }

        Rectangle {
            id: glintMask
            anchors.fill: parent
            radius: width / 2
            visible: false
            layer.enabled: true
        }
    }

    SvgIcon {
        visible: root.favorite && root.flipAngle < 90
        iconName: "star-filled"
        iconSize: Tokens.iconSmall
        iconColor: root.accentColor
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: Tokens.space1
        anchors.bottomMargin: Tokens.space0
        z: 7
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#99000000"; shadowBlur: 0.25; shadowVerticalOffset: 1 }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        property point pressPoint
        property bool carrying: false
        onEntered: { root.hovered = true; root.hoverChanged(true); }
        onExited: { root.hovered = false; root.hoverChanged(false); }
        onPressed: function(mouse) {
            pressPoint = Qt.point(mouse.x, mouse.y);
            carrying = false;
        }
        onPositionChanged: function(mouse) {
            if (!(mouse.buttons & Qt.LeftButton)) return;
            const dx = mouse.x - pressPoint.x;
            const dy = mouse.y - pressPoint.y;
            if (!carrying && Math.sqrt(dx * dx + dy * dy) > Tokens.wallpaperBoardDragThreshold) {
                carrying = true;
                root.carryStarted(pressPoint.x, pressPoint.y);
            }
            if (carrying) {
                const scenePoint = root.mapToItem(null, mouse.x, mouse.y);
                root.carryMoved(scenePoint.x, scenePoint.y);
            }
        }
        onReleased: function(mouse) {
            const scenePoint = root.mapToItem(null, mouse.x, mouse.y);
            if (carrying) root.carryEnded(scenePoint.x, scenePoint.y);
            else root.clicked();
            carrying = false;
        }
    }
}
