import QtQuick
import QtQuick.Shapes

Item {
    id: root

    required property var backend
    property bool primary: false
    property string stage: "boot"
    property real revealProgress: 0
    property real authProgress: 0
    Behavior on authProgress {
        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
    }
    property real logoProgress: 0
    property real formProgress: 0
    property real cornersProgress: 0
    property real leaveFade: 1
    property bool entranceStarted: false
    property string password: ""
    property bool editableUser: false
    property date now: new Date()
    readonly property int entranceDuration: 720
    readonly property int logoDuration: 520
    readonly property int leavingDuration: 900
    readonly property int fadeOutDuration: 350
    readonly property int logoSize: 96
    readonly property int groupHeight: 230
    readonly property real groupTop: (height - groupHeight) / 2
    readonly property real bootY: (height - logoSize) / 2
    readonly property color textColor: "#E7ECD8"
    readonly property color mutedColor: "#9EE7ECD8"
    readonly property color faintColor: "#66E7ECD8"

    GreeterBackground {
        id: greeterBackground
        anchors.fill: parent
        wallpaperUrl: root.backend.wallpaperUrl
        revealProgress: root.revealProgress
        accent: root.backend.accent
    }

    Binding {
        target: root
        property: "authProgress"
        value: root.backend.phase === "authenticating" || root.backend.phase === "success" ? 1 : 0
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            if (corners.userMenuOpen || corners.sessionMenuOpen)
                corners.closeMenus()
            if (root.primary && !root.editableUser)
                passwordInput.forceActiveFocus()
        }
    }

    Column {
        anchors.top: parent.top
        anchors.topMargin: 40
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 4
        opacity: root.cornersProgress
        Text {
            width: 400
            text: Qt.formatTime(root.now, "hh:mm")
            horizontalAlignment: Text.AlignHCenter
            color: root.mutedColor
            font.family: "SF Pro Text"
            font.pixelSize: 15
            font.weight: Font.Medium
            font.features: { "tnum": 1 }
        }
        Text {
            width: 400
            text: Qt.formatDate(root.now, "dddd, MMMM d")
            horizontalAlignment: Text.AlignHCenter
            color: root.faintColor
            font.family: "SF Pro Text"
            font.pixelSize: 11
        }
    }

    Item {
        width: root.logoSize
        height: root.logoSize
        x: (root.width - width) / 2
        y: root.bootY + (root.groupTop - root.bootY) * root.logoProgress
        opacity: root.leaveFade
        Image {
            anchors.fill: parent
            source: "assets/arch-logo.svg"
            sourceSize.width: 192
            sourceSize.height: 192
            smooth: true
        }
    }

    Item {
        id: handoff
        width: 240
        height: 54
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height - 180
        opacity: root.authProgress * root.leaveFade
        Shape {
            width: 20
            height: 20
            anchors.horizontalCenter: parent.horizontalCenter
            ShapePath {
                strokeWidth: 2
                strokeColor: Qt.rgba(root.backend.accent.r, root.backend.accent.g, root.backend.accent.b, 0.16)
                fillColor: "transparent"
                PathAngleArc {
                    centerX: 10
                    centerY: 10
                    radiusX: 9
                    radiusY: 9
                    startAngle: 0
                    sweepAngle: 360
                }
            }
            ShapePath {
                strokeWidth: 2
                strokeColor: root.backend.accent
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                PathAngleArc {
                    centerX: 10
                    centerY: 10
                    radiusX: 9
                    radiusY: 9
                    startAngle: 0
                    sweepAngle: 90
                }
            }
            RotationAnimator on rotation {
                from: 0
                to: 360
                duration: 900
                loops: Animation.Infinite
                running: handoff.opacity > 0
            }
        }
        Text {
            anchors.top: parent.top
            anchors.topMargin: 34
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.stage === "leaving" || root.backend.phase === "success" ? "Starting session" : root.backend.phase === "authenticating" ? "Signing in" : "Starting system"
            color: "#99FFFFFF"
            font.family: "SF Pro Text"
            font.pixelSize: 12
            font.weight: Font.Medium
        }
    }

    GreeterForm {
        id: form
        x: (root.width - width) / 2
        y: root.groupTop + 144 + (1 - root.formProgress) * 8
        backend: root.backend
        password: root.password
        opacityProgress: root.formProgress
        editableUser: root.editableUser
        userText: root.backend.user
        textColor: root.textColor
        accent: root.backend.accent
        onUserAccepted: function(name) {
            root.backend.chooseUser(name)
            root.editableUser = false
            passwordInput.forceActiveFocus()
        }
    }

    GreeterCorners {
        id: corners
        anchors.fill: parent
        backend: root.backend
        opacityProgress: root.cornersProgress
        textColor: root.textColor
        mutedColor: root.mutedColor
        faintColor: root.faintColor
        onOtherUserRequested: root.editableUser = true
    }

    TextInput {
        id: passwordInput
        x: -100
        y: -100
        width: 1
        height: 1
        opacity: 0
        focus: root.primary
        enabled: root.primary && root.backend.phase !== "lockout" && !root.editableUser
        echoMode: TextInput.Password
        onTextChanged: root.password = text
        Keys.onReturnPressed: {
            root.backend.submit(text)
            clear()
        }
        Keys.onEnterPressed: {
            root.backend.submit(text)
            clear()
        }
        Keys.onEscapePressed: {
            if (corners.userMenuOpen || corners.sessionMenuOpen)
                corners.closeMenus()
            else if (text.length)
                clear()
            else if (root.backend.demo && root.backend.phase === "idle")
                Qt.quit()
        }
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_CapsLock)
                root.backend.refreshCaps()
        }
    }

    NumberAnimation {
        id: revealEntrance
        target: root
        property: "revealProgress"
        from: 0
        to: 1
        duration: root.entranceDuration
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: logoEntrance
        target: root
        property: "logoProgress"
        from: 0
        to: 1
        duration: root.logoDuration
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: revealLeaving
        target: root
        property: "revealProgress"
        from: 1
        to: 0
        duration: root.leavingDuration
        easing.type: Easing.InOutCubic
    }
    NumberAnimation {
        id: logoLeaving
        target: root
        property: "logoProgress"
        from: 1
        to: 0
        duration: root.leavingDuration
        easing.type: Easing.InOutCubic
    }
    NumberAnimation {
        id: formEntrance
        target: root
        property: "formProgress"
        from: 0
        to: 1
        duration: 360
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: cornersEntrance
        target: root
        property: "cornersProgress"
        from: 0
        to: 1
        duration: 240
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: formLeaving
        target: root
        property: "formProgress"
        from: root.formProgress
        to: 0
        duration: 240
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: cornersLeaving
        target: root
        property: "cornersProgress"
        from: root.cornersProgress
        to: 0
        duration: 240
        easing.type: Easing.OutCubic
    }

    Timer {
        id: entranceTimer
        interval: 150
        onTriggered: {
            root.stage = "entering"
            revealEntrance.start()
            logoEntrance.start()
            formTimer.start()
            cornersTimer.start()
            readyTimer.start()
        }
    }
    Timer {
        id: entranceCapTimer
        interval: 1500
        onTriggered: root.startEntranceOnce()
    }
    function startEntranceOnce() {
        if (entranceStarted)
            return
        entranceStarted = true
        entranceCapTimer.stop()
        entranceTimer.start()
    }
    function checkEntranceReady() {
        if (root.backend.stateApplied && greeterBackground.wallpaperSettled)
            root.startEntranceOnce()
    }
    SequentialAnimation {
        id: leaveAnimation
        ColorAnimation {
            target: greeterBackground
            property: "baseColor"
            to: "#111111"
            duration: root.leavingDuration
            easing.type: Easing.InOutCubic
        }
        ParallelAnimation {
            ColorAnimation {
                target: greeterBackground
                property: "baseColor"
                to: "#000000"
                duration: root.fadeOutDuration
                easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                target: root
                property: "leaveFade"
                to: 0
                duration: root.fadeOutDuration
                easing.type: Easing.InOutQuad
            }
        }
    }
    Timer {
        id: formTimer
        interval: 240
        onTriggered: formEntrance.start()
    }
    Timer {
        id: cornersTimer
        interval: 480
        onTriggered: cornersEntrance.start()
    }
    Timer {
        id: readyTimer
        interval: root.entranceDuration
        onTriggered: root.stage = "ready"
    }
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    Connections {
        target: root.backend
        function onStateAppliedChanged() { root.checkEntranceReady() }
        function onLeaving() {
            root.stage = "leaving"
            formLeaving.start()
            cornersLeaving.start()
            revealLeaving.start()
            logoLeaving.start()
            leaveAnimation.start()
        }
    }

    Connections {
        target: greeterBackground
        function onWallpaperSettledChanged() { root.checkEntranceReady() }
    }

    onPrimaryChanged: {
        if (primary && !editableUser)
            passwordInput.forceActiveFocus()
    }
    onEditableUserChanged: {
        if (!editableUser && primary)
            passwordInput.forceActiveFocus()
    }
    Component.onCompleted: {
        entranceCapTimer.start()
        checkEntranceReady()
    }
}
