import QtQuick
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects

Item {
    id: sleeve

    property string artUrl: ""
    property bool hasTrack: false
    property bool playing: false
    property bool active: false
    property bool canSeek: false
    property bool scrubbing: false
    property real progress: 0
    property color textColor
    property color mutedTextColor
    property color accentColor
    property color cardColor
    property string textFamily

    signal seekStarted(real fraction)
    signal seekMoved(real fraction)
    signal seekFinished(real fraction)
    signal seekCanceled

    readonly property color discColor: Qt.rgba(cardColor.r * 0.24, cardColor.g * 0.24, cardColor.b * 0.24, 1)
    readonly property color grooveColor: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.12)
    readonly property real boundedProgress: Math.max(0, Math.min(1, progress))
    readonly property real progressAngle: (-90 + 180 * boundedProgress) * Math.PI / 180
    readonly property real arcRadius: (record.width - Tokens.borderThick * 2) / 2
    readonly property bool shouldRotate: active && playing
    property bool animationReady: false

    implicitWidth: Tokens.mediaSleeveSize + Tokens.mediaRecordSize / 2
    implicitHeight: Tokens.mediaSleeveSize

    function syncRotation() {
        if (!animationReady)
            return;

        if (shouldRotate) {
            if (rotationAnimation.paused)
                rotationAnimation.resume();
            else if (!rotationAnimation.running)
                rotationAnimation.start();
        } else if (rotationAnimation.running && !rotationAnimation.paused) {
            rotationAnimation.pause();
        }
    }

    onShouldRotateChanged: syncRotation()
    Component.onCompleted: {
        animationReady = true;
        syncRotation();
    }

    Item {
        id: record

        x: sleeve.active ? Tokens.mediaSleeveSize - width / 2 : Tokens.space1
        anchors.verticalCenter: parent.verticalCenter
        width: Tokens.mediaRecordSize
        height: width

        Behavior on x {
            NumberAnimation {
                duration: Tokens.durModalEnter
                easing.type: Tokens.easeStandard
            }
        }

        Item {
            id: spinningRecord

            anchors.fill: parent

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: sleeve.discColor
                border.width: Tokens.borderThin
                border.color: sleeve.grooveColor
            }

            Repeater {
                model: [0.88, 0.77, 0.66, 0.55]

                Rectangle {
                    required property real modelData

                    anchors.centerIn: parent
                    width: record.width * modelData
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: Tokens.borderThin
                    border.color: sleeve.grooveColor
                }
            }

            Shape {
                anchors.fill: parent

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Qt.rgba(sleeve.textColor.r, sleeve.textColor.g, sleeve.textColor.b, 0.06)
                    strokeWidth: record.width * 0.2

                    PathAngleArc {
                        centerX: record.width / 2
                        centerY: record.height / 2
                        radiusX: record.width * 0.32
                        radiusY: radiusX
                        startAngle: -60
                        sweepAngle: 32
                    }
                }

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Qt.rgba(sleeve.textColor.r, sleeve.textColor.g, sleeve.textColor.b, 0.06)
                    strokeWidth: record.width * 0.2

                    PathAngleArc {
                        centerX: record.width / 2
                        centerY: record.height / 2
                        radiusX: record.width * 0.32
                        radiusY: radiusX
                        startAngle: 120
                        sweepAngle: 32
                    }
                }
            }

            Rectangle {
                id: recordLabel

                anchors.centerIn: parent
                width: record.width * 0.32
                height: width
                radius: width / 2
                color: sleeve.hasTrack ? sleeve.accentColor : sleeve.mutedTextColor

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height * 0.24
                    width: parent.width * 0.45
                    height: Tokens.borderThin
                    color: sleeve.discColor
                    opacity: 0.5
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: Tokens.space1
                    height: width
                    radius: width / 2
                    color: sleeve.discColor
                }
            }

            // A paused render-thread Animator can crash during live-reload
            // teardown. NumberAnimation keeps the angle without that job.
            NumberAnimation on rotation {
                id: rotationAnimation

                from: 0
                to: 360
                duration: Tokens.mediaRecordRotationDuration
                loops: Animation.Infinite
                running: false
            }
        }

        // Only the exposed half carries progress, so no elapsed portion
        // disappears behind the jacket. The arc stays still as the LP spins.
        Shape {
            anchors.fill: parent

            ShapePath {
                fillColor: "transparent"
                strokeColor: sleeve.grooveColor
                strokeWidth: Tokens.borderThick
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: record.width / 2
                    centerY: record.height / 2
                    radiusX: sleeve.arcRadius
                    radiusY: radiusX
                    startAngle: -90
                    sweepAngle: 180
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: sleeve.hasTrack && sleeve.boundedProgress > 0 ? sleeve.accentColor : "transparent"
                strokeWidth: Tokens.borderThick
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: record.width / 2
                    centerY: record.height / 2
                    radiusX: sleeve.arcRadius
                    radiusY: radiusX
                    startAngle: -90
                    sweepAngle: 180 * sleeve.boundedProgress
                }
            }
        }

        Rectangle {
            x: record.width / 2 + sleeve.arcRadius * Math.cos(sleeve.progressAngle) - width / 2
            y: record.height / 2 + sleeve.arcRadius * Math.sin(sleeve.progressAngle) - height / 2
            width: Tokens.space1 + Tokens.space0
            height: width
            radius: width / 2
            color: sleeve.textColor
            opacity: sleeve.canSeek && (seekMouse.containsMouse || sleeve.scrubbing) ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Tokens.durFast
                    easing.type: Tokens.easeStandard
                }
            }
        }

        MouseArea {
            id: seekMouse

            x: parent.width / 2
            width: parent.width / 2
            height: parent.height
            enabled: sleeve.active && sleeve.canSeek
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor

            function fractionAt(mouseX, mouseY) {
                const angle = Math.atan2(mouseY - height / 2, Math.max(0, mouseX));
                return Math.max(0, Math.min(1, (angle + Math.PI / 2) / Math.PI));
            }

            onPressed: mouse => sleeve.seekStarted(fractionAt(mouse.x, mouse.y))
            onPositionChanged: mouse => {
                if (pressed && sleeve.scrubbing)
                    sleeve.seekMoved(fractionAt(mouse.x, mouse.y));
            }
            onReleased: mouse => {
                if (sleeve.scrubbing)
                    sleeve.seekFinished(fractionAt(mouse.x, mouse.y));
            }
            onCanceled: sleeve.seekCanceled()
        }
    }

    Rectangle {
        x: Tokens.space0
        y: Tokens.space0
        width: jacket.width
        height: jacket.height
        radius: Tokens.radiusChip
        color: "#30000000"
    }

    Rectangle {
        id: jacket

        width: Tokens.mediaSleeveSize
        height: width
        radius: Tokens.radiusChip
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Qt.rgba(sleeve.cardColor.r + (sleeve.accentColor.r - sleeve.cardColor.r) * 0.25, sleeve.cardColor.g + (sleeve.accentColor.g - sleeve.cardColor.g) * 0.25, sleeve.cardColor.b + (sleeve.accentColor.b - sleeve.cardColor.b) * 0.25, 1)
            }
            GradientStop {
                position: 1
                color: Qt.rgba(sleeve.cardColor.r, sleeve.cardColor.g, sleeve.cardColor.b, 1)
            }
        }

        Item {
            anchors.fill: parent
            visible: artImage.status !== Image.Ready

            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 0.64
                height: width
                radius: width / 2
                color: "transparent"
                border.width: Tokens.borderThin
                border.color: Qt.rgba(sleeve.textColor.r, sleeve.textColor.g, sleeve.textColor.b, 0.2)
            }

            Text {
                anchors.centerIn: parent
                text: "LP"
                color: sleeve.textColor
                font.family: sleeve.textFamily
                font.pixelSize: Tokens.textTitle
                font.weight: Tokens.weightEmphasis
                font.letterSpacing: Tokens.borderThin
                opacity: 0.8
            }
        }

        Image {
            id: artImage

            anchors.fill: parent
            source: sleeve.artUrl
            sourceSize.width: jacket.width * 2
            sourceSize.height: jacket.height * 2
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            visible: false
        }

        Rectangle {
            id: artMask

            anchors.fill: parent
            radius: jacket.radius
            visible: false
        }

        OpacityMask {
            anchors.fill: parent
            source: artImage
            maskSource: artMask
            opacity: artImage.status === Image.Ready ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Tokens.durMedium
                    easing.type: Tokens.easeStandard
                }
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: Tokens.space1
            anchors.topMargin: Tokens.space1
            anchors.bottomMargin: Tokens.space1
            width: Tokens.borderThin
            color: "#25FFFFFF"
        }

        Rectangle {
            anchors.fill: parent
            radius: jacket.radius
            color: "transparent"
            border.width: Tokens.borderThin
            border.color: Qt.rgba(sleeve.textColor.r, sleeve.textColor.g, sleeve.textColor.b, 0.2)
        }
    }

    MinimalTooltip {
        visible: seekMouse.containsMouse
        text: "Drag the record edge to seek"
        backgroundColor: Qt.rgba(sleeve.cardColor.r, sleeve.cardColor.g, sleeve.cardColor.b, 0.98)
        borderColor: sleeve.grooveColor
        textColor: sleeve.textColor
        textFamily: sleeve.textFamily
    }
}
