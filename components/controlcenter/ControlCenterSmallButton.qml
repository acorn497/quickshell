import QtQuick
import ".."

Rectangle {
    id: button

    property var host
    property string label: ""
    property string iconName: ""
    property string accessibleName: label
    property bool selected: false
    property bool primary: false
    property bool outlined: true
    property bool monospace: false
    property color activeColor: host.accentColor
    signal clicked()

    implicitWidth: contents.implicitWidth + Tokens.padCard * 2
    implicitHeight: Tokens.tileSmall
    radius: primary ? Tokens.radiusTile : Tokens.radiusChip
    color: primary ? activeColor : mouse.pressed ? host.panelBackgroundAltColor
        : selected ? host.panelActiveFillColor : mouse.containsMouse ? host.panelMutedCardColor : "transparent"
    border.color: activeFocus || selected ? activeColor : host.softBorderColor
    border.width: activeFocus ? Tokens.borderThick : outlined || selected ? Tokens.borderThin : 0
    opacity: enabled ? 1 : Tokens.disabledControlOpacity
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: accessibleName
    Accessible.onPressAction: { if (enabled) clicked(); }

    Keys.onPressed: event => {
        if (enabled && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            clicked();
            event.accepted = true;
        }
    }

    Row {
        id: contents

        anchors.centerIn: parent
        spacing: Tokens.space2

        SvgIcon {
            visible: button.iconName.length > 0
            iconName: button.iconName
            iconSize: Tokens.iconSmall
            iconColor: button.primary ? button.host.panelBackgroundColor : button.selected ? button.activeColor : button.host.mutedTextColor
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: button.label.length > 0
            text: button.label
            color: button.primary ? button.host.panelBackgroundColor : button.selected ? button.activeColor : button.host.mutedTextColor
            font.family: button.monospace ? button.host.monoFamily : button.host.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: button.primary ? Tokens.weightTitle : Tokens.weightBody
            font.features: { "tnum": 1 }
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            button.forceActiveFocus(Qt.MouseFocusReason);
            button.clicked();
        }
    }
}
