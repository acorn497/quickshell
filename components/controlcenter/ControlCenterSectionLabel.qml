import QtQuick
import ".."

Item {
    id: sectionLabel

    property var host
    property string label: ""
    property string countText: ""

    implicitHeight: Tokens.space4

    Text {
        anchors.left: parent.left
        anchors.right: countLabel.left
        anchors.rightMargin: sectionLabel.countText.length > 0 ? Tokens.space2 : 0
        anchors.verticalCenter: parent.verticalCenter
        text: sectionLabel.label.toUpperCase()
        color: sectionLabel.host.faintTextColor
        font.family: sectionLabel.host.textFamily
        font.pixelSize: Tokens.textCaption
        font.weight: Tokens.weightTitle
        font.letterSpacing: Tokens.sectionLetterSpacing
        font.features: { "tnum": 1 }
        elide: Text.ElideRight
    }

    Text {
        id: countLabel

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: sectionLabel.countText
        color: sectionLabel.host.faintTextColor
        font.family: sectionLabel.host.monoFamily
        font.pixelSize: Tokens.textCaption
        font.features: { "tnum": 1 }
    }
}
