import QtQuick

Text {
    id: shortcutKey

    property color hintColor: "white"
    property color hintOutlineColor: "transparent"
    property string hintFontFamily: ""
    property int hintFontSize: Tokens.textCaption
    property real pressOffsetX: 0
    property real pressOffsetY: 0
    property real pressTargetX: 0
    property real pressTargetY: 0
    property real pressScale: 1
    property real pressTargetScale: 1.08

    color: shortcutKey.hintColor
    font.family: shortcutKey.hintFontFamily
    font.pixelSize: shortcutKey.hintFontSize
    style: Text.Outline
    styleColor: shortcutKey.hintOutlineColor
    transform: Translate {
        x: shortcutKey.pressOffsetX
        y: shortcutKey.pressOffsetY
    }
    scale: shortcutKey.pressScale

    function press(xDirection, yDirection) {
        pressTargetX = xDirection * Tokens.space1;
        pressTargetY = yDirection * Tokens.space1;
        pressOffsetX = 0;
        pressOffsetY = 0;
        pressScale = 1;
        feedbackAnimation.restart();
    }

    SequentialAnimation {
        id: feedbackAnimation

        ParallelAnimation {
            NumberAnimation {
                target: shortcutKey
                property: "pressOffsetX"
                to: shortcutKey.pressTargetX
                duration: Math.max(1, Math.round(Tokens.durFast / 2))
                easing.type: Tokens.easeStandard
            }
            NumberAnimation {
                target: shortcutKey
                property: "pressOffsetY"
                to: shortcutKey.pressTargetY
                duration: Math.max(1, Math.round(Tokens.durFast / 2))
                easing.type: Tokens.easeStandard
            }
            NumberAnimation {
                target: shortcutKey
                property: "pressScale"
                to: shortcutKey.pressTargetScale
                duration: Math.max(1, Math.round(Tokens.durFast / 2))
                easing.type: Tokens.easeStandard
            }
        }

        ParallelAnimation {
            NumberAnimation {
                target: shortcutKey
                property: "pressOffsetX"
                to: 0
                duration: Math.max(1, Math.round(Tokens.durFast / 2))
                easing.type: Tokens.easeExit
            }
            NumberAnimation {
                target: shortcutKey
                property: "pressOffsetY"
                to: 0
                duration: Math.max(1, Math.round(Tokens.durFast / 2))
                easing.type: Tokens.easeExit
            }
            NumberAnimation {
                target: shortcutKey
                property: "pressScale"
                to: 1
                duration: Math.max(1, Math.round(Tokens.durFast / 2))
                easing.type: Tokens.easeExit
            }
        }
    }
}
