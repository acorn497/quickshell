import QtQuick
import QtQuick.Shapes

// The polkit authentication prompt mirrors FingerprintPrompt's scanner window.
// CenterBar morphs into it while a request is pending, like the power strip.
Item {
    id: polkitPrompt

    signal inputFocusChanged(bool focused)

    readonly property int stripWidth: 520 // matches FingerprintPrompt.windowWidth so a fingerprint-to-password handoff only grows downward.
    readonly property int headerHeight: 96 // Matches FingerprintPrompt.windowHeight.
    readonly property int slotX: 16 // Icon slot left inset.
    readonly property int slotY: 16 // Icon slot top inset.
    readonly property int slotSize: 64 // Icon slot size.
    readonly property int glyphSize: 34 // Key glyph size.
    readonly property real ringStrokeWidth: 3 // Success ring stroke width.
    readonly property real ringTrackAlpha: 0.16 // Faint ring track opacity.
    readonly property int keyRevealDuration: 190 // Key glyph reveal duration.
    readonly property int copyLeft: 96 // Copy left edge.
    readonly property int copyRight: 44 // Copy right inset.
    readonly property int fieldInset: 16 // Password field side inset.
    readonly property int fieldRevealOffset: 8 // Handoff field entrance offset.
    readonly property int stripHeight: headerHeight + Tokens.controlLarge + fieldInset // Scanner header plus password field.

    property bool shown: false
    property bool entering: false
    property bool handoff: false
    property int enterDelay: 0
    property int enterDuration: 120
    property int exitDuration: 90

    property color textColor: "#E7ECD8"
    property color mutedTextColor: "#A7B49F"
    property color accentColor: "#8FEA63"
    property color warningColor: "#F26D6D"
    property color softBorderColor: "#22FFFFFF"
    property color fieldColor: "#28FFFFFF"
    property color hoverFillColor: "#2F596351"
    property string textFamily: "SF Pro Text"
    property string titleFamily: "Google Sans"

    readonly property color faintTextColor: Qt.rgba(mutedTextColor.r, mutedTextColor.g, mutedTextColor.b, 0.72)
    // Between handing a response over and polkit's verdict.
    property bool checking: false
    property string fallbackNotice: ""
    readonly property string statusText: PolkitService.succeeded ? "Verified"
        : checking ? "Checking…"
        : PolkitService.failed ? "Wrong password"
        : fallbackNotice.length > 0 ? fallbackNotice
        : PolkitService.notice.length > 0 ? PolkitService.notice
        : PolkitService.demoActive ? "Preview · \"fail\" is rejected"
        : PolkitService.actionId
    readonly property bool statusIsError: !PolkitService.succeeded && !checking
        && !(fallbackNotice.length > 0 && !PolkitService.failed)
        && (PolkitService.notice.length > 0 ? PolkitService.noticeIsError : PolkitService.failed)

    function submit() {
        // An empty response would still be an attempt, and failed attempts
        // count towards pam_faillock's lockout.
        if (!PolkitService.awaitingInput || passwordInput.text.length === 0)
            return;

        fallbackNotice = "";
        const response = passwordInput.text;
        passwordInput.text = "";
        checking = true;
        PolkitService.submit(response);
    }

    onShownChanged: {
        passwordInput.text = "";
        checking = false;
        if (shown) {
            keyRevealAnimation.restart();
            if (handoff) {
                fieldGroup.fieldReveal = 0;
                fieldRevealAnimation.restart();
            }
            passwordInput.forceActiveFocus();
        } else {
            fallbackNotice = "";
            keyRevealAnimation.stop();
            iconSlot.keyReveal = 0;
        }
    }

    Connections {
        target: PolkitService

        // polkit asks again after a rejected attempt.
        function onAwaitingInputChanged() {
            if (!PolkitService.awaitingInput)
                return;

            polkitPrompt.checking = false;
            passwordInput.text = "";
            if (polkitPrompt.shown)
                passwordInput.forceActiveFocus();
        }

        function onSucceededChanged() {
            if (PolkitService.succeeded)
                polkitPrompt.checking = false;
        }
    }

    clip: true
    enabled: shown

    Item {
        id: content

        width: polkitPrompt.stripWidth
        height: polkitPrompt.stripHeight
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        opacity: polkitPrompt.shown ? 1 : 0
        scale: polkitPrompt.shown ? 1 : 0.96
        visible: opacity > 0

        Behavior on opacity {
            enabled: !polkitPrompt.handoff
            SequentialAnimation {
                PauseAnimation { duration: polkitPrompt.entering ? polkitPrompt.enterDelay : 0 }
                NumberAnimation {
                    duration: polkitPrompt.entering ? polkitPrompt.enterDuration : polkitPrompt.exitDuration
                    easing.type: Tokens.easeStandard
                }
            }
        }

        Behavior on scale {
            enabled: !polkitPrompt.handoff
            SequentialAnimation {
                PauseAnimation { duration: polkitPrompt.entering ? polkitPrompt.enterDelay : 0 }
                NumberAnimation {
                    duration: polkitPrompt.entering ? polkitPrompt.enterDuration : polkitPrompt.exitDuration
                    easing.type: Tokens.easeStandard
                }
            }
        }

        // A click on the prompt's own padding goes back to the field.
        MouseArea {
            anchors.fill: parent
            onClicked: passwordInput.forceActiveFocus()
        }

        Item {
            id: header

            width: parent.width
            height: polkitPrompt.headerHeight

            Item {
                id: iconSlot

                x: polkitPrompt.slotX
                y: polkitPrompt.slotY
                width: polkitPrompt.slotSize
                height: polkitPrompt.slotSize

                property real keyReveal: 0

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeColor: Qt.rgba(polkitPrompt.textColor.r, polkitPrompt.textColor.g, polkitPrompt.textColor.b, polkitPrompt.ringTrackAlpha)
                        strokeWidth: polkitPrompt.ringStrokeWidth
                        capStyle: ShapePath.FlatCap
                        fillColor: "transparent"
                        PathAngleArc {
                            centerX: iconSlot.width / 2
                            centerY: iconSlot.height / 2
                            radiusX: iconSlot.width / 2 - polkitPrompt.ringStrokeWidth / 2
                            radiusY: iconSlot.height / 2 - polkitPrompt.ringStrokeWidth / 2
                            startAngle: 0
                            sweepAngle: 360
                        }
                    }

                    ShapePath {
                        strokeColor: PolkitService.succeeded ? polkitPrompt.accentColor : "transparent"
                        strokeWidth: polkitPrompt.ringStrokeWidth
                        capStyle: ShapePath.FlatCap
                        fillColor: "transparent"
                        PathAngleArc {
                            centerX: iconSlot.width / 2
                            centerY: iconSlot.height / 2
                            radiusX: iconSlot.width / 2 - polkitPrompt.ringStrokeWidth / 2
                            radiusY: iconSlot.height / 2 - polkitPrompt.ringStrokeWidth / 2
                            startAngle: 0
                            sweepAngle: 360
                        }
                    }
                }

                SvgIcon {
                    anchors.centerIn: parent
                    iconName: "key-round"
                    iconSize: polkitPrompt.glyphSize
                    iconColor: polkitPrompt.statusIsError ? polkitPrompt.warningColor : polkitPrompt.textColor
                    opacity: iconSlot.keyReveal
                    scale: 0.8 + 0.2 * iconSlot.keyReveal
                }

                SequentialAnimation {
                    id: keyRevealAnimation

                    PauseAnimation { duration: polkitPrompt.entering ? polkitPrompt.enterDelay : 0 }
                    NumberAnimation {
                        target: iconSlot
                        property: "keyReveal"
                        from: 0
                        to: 1
                        duration: polkitPrompt.keyRevealDuration
                        easing.type: Tokens.easeEmphasis
                        easing.overshoot: Tokens.overshootBar
                    }
                }
            }

            Column {
                x: polkitPrompt.copyLeft
                width: polkitPrompt.stripWidth - polkitPrompt.copyLeft - polkitPrompt.copyRight
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space1

                Text {
                    width: parent.width
                    text: "Authentication required"
                    color: polkitPrompt.textColor
                    font.family: polkitPrompt.titleFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightTitle
                    elide: Text.ElideRight
                }

                // Written by whoever installed the polkit action, not by us.
                Text {
                    width: parent.width
                    text: PolkitService.message
                    textFormat: Text.PlainText
                    color: polkitPrompt.mutedTextColor
                    font.family: polkitPrompt.textFamily
                    font.pixelSize: Tokens.textSmall
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: polkitPrompt.statusText
                    textFormat: Text.PlainText
                    color: polkitPrompt.statusIsError ? polkitPrompt.warningColor
                        : PolkitService.succeeded ? polkitPrompt.accentColor : polkitPrompt.mutedTextColor
                    font.family: polkitPrompt.textFamily
                    font.pixelSize: Tokens.textSmall
                    topPadding: Tokens.space0
                    elide: Text.ElideRight
                }
            }

            IconButton {
                id: cancelButton

                anchors.right: parent.right
                anchors.rightMargin: Tokens.space2
                anchors.top: parent.top
                anchors.topMargin: Tokens.space2
                buttonSize: Tokens.controlSmall
                iconName: "x"
                iconSize: Tokens.iconSmall
                iconColor: polkitPrompt.mutedTextColor
                hoverColor: polkitPrompt.hoverFillColor
                Accessible.name: "Cancel authentication"
                onClicked: PolkitService.cancel()
            }
        }

        Item {
            id: fieldGroup

            width: parent.width
            height: polkitPrompt.stripHeight - polkitPrompt.headerHeight
            property real fieldReveal: 1
            y: polkitPrompt.headerHeight + (polkitPrompt.handoff && polkitPrompt.shown ? polkitPrompt.fieldRevealOffset * (1 - fieldReveal) : 0)
            opacity: polkitPrompt.handoff && polkitPrompt.shown ? fieldReveal : 1

            SequentialAnimation {
                id: fieldRevealAnimation

                PauseAnimation { duration: polkitPrompt.entering ? polkitPrompt.enterDelay : 0 }
                ParallelAnimation {
                    NumberAnimation {
                        target: fieldGroup
                        property: "fieldReveal"
                        from: 0
                        to: 1
                        duration: polkitPrompt.enterDuration
                        easing.type: Tokens.easeStandard
                    }
                }
            }

            Rectangle {
                id: field

                x: polkitPrompt.fieldInset
                y: 0
                width: polkitPrompt.stripWidth - 2 * polkitPrompt.fieldInset
                height: Tokens.controlLarge
                radius: Tokens.radiusTile
                color: polkitPrompt.fieldColor
                border.width: Tokens.borderThin
                border.color: polkitPrompt.statusIsError ? polkitPrompt.warningColor
                    : passwordInput.activeFocus ? polkitPrompt.accentColor : polkitPrompt.softBorderColor

                Behavior on border.color {
                    ColorAnimation { duration: Tokens.durMedium }
                }

                TextInput {
                    id: passwordInput

                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padCard
                    anchors.rightMargin: Tokens.padCard
                    focus: polkitPrompt.shown
                    // Read-only rather than disabled while a response is being
                    // checked: a disabled field drops the focus it would need
                    // back for the next attempt.
                    readOnly: !PolkitService.awaitingInput
                    echoMode: PolkitService.responseVisible ? TextInput.Normal : TextInput.Password
                    color: polkitPrompt.textColor
                    selectionColor: polkitPrompt.hoverFillColor
                    selectedTextColor: polkitPrompt.textColor
                    font.family: polkitPrompt.textFamily
                    font.pixelSize: Tokens.textBody
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    Accessible.name: "Password"
                    onActiveFocusChanged: polkitPrompt.inputFocusChanged(activeFocus)
                    onAccepted: polkitPrompt.submit()
                    Keys.onEscapePressed: PolkitService.cancel()

                    Text {
                        anchors.left: parent.left
                        anchors.right: keyboardHint.left
                        anchors.rightMargin: Tokens.space2
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        text: PolkitService.identityName.length > 0 ? "Password for " + PolkitService.identityName : "Password"
                        textFormat: Text.PlainText
                        visible: passwordInput.text.length === 0
                        color: polkitPrompt.faintTextColor
                        font.family: polkitPrompt.textFamily
                        font.pixelSize: Tokens.textBody
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }

                    Text {
                        id: keyboardHint

                        // passwordInput already sits padCard inside the field.
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Enter to confirm · Esc to cancel"
                        color: polkitPrompt.faintTextColor
                        font.family: polkitPrompt.textFamily
                        font.pixelSize: Tokens.textCaption
                        visible: passwordInput.text.length === 0 && PolkitService.awaitingInput
                    }
                }
            }
        }
    }

    onHandoffChanged: {
        if (handoff && shown) {
            fieldGroup.fieldReveal = 0;
            fieldRevealAnimation.restart();
        } else {
            fieldRevealAnimation.stop();
            fieldGroup.fieldReveal = 1;
        }
    }
}
