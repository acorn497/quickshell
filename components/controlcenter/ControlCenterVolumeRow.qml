import QtQuick
import QtQuick.Controls
import Quickshell.Services.Pipewire
import ".."

Rectangle {
    id: volumeRow

    property var host
    property PwNode node: null
    property string iconName: "volume-2"
    property string title: ""
    property bool streamMode: false
    property var scrollViewport: null
    readonly property bool hasNode: !!(node && node.ready && node.audio && node.audio.volumes.length > 0)
    readonly property bool muted: hasNode && node.audio.muted
    readonly property real volumeLevel: hasNode ? host.clamp01(node.audio.volume) : 0
    readonly property var nodeProperties: node && node.ready ? node.properties : ({})
    readonly property string appName: applicationName()
    readonly property string mediaTitle: String(nodeProperties["media.name"] || [nodeProperties["media.artist"], nodeProperties["media.title"]].filter(Boolean).join(" · ") || "")
    // PwNodeAudio keeps one numeric volume per channel, with the same length
    // as its channel map; counting doesn't need to interpret the enum list.
    readonly property int channelCount: hasNode ? node.audio.volumes.length : 0
    readonly property string channelText: channelCount === 1 ? "MONO" : channelCount === 2 ? "STEREO" : channelCount > 0 ? channelCount + " CH" : "—"

    height: streamMode ? Tokens.rowHeight * 2 + Tokens.space4 : Tokens.rowHeight
    radius: Tokens.radiusRow
    color: host.panelCardColor
    border.color: host.softBorderColor
    border.width: Tokens.borderThin

    function applicationName() {
        const app = String(nodeProperties["application.name"] || "");
        const binary = String(nodeProperties["application.process.binary"] || "");
        // ALSA clients can publish a backend name instead of the application.
        if (/soundcloud(?:[-_ ]desktop)?/i.test(app + " " + binary))
            return "SoundCloud";
        return app || String(nodeProperties["media.name"] || nodeProperties["node.description"] || "")
            || title || host.nodeTitle(node);
    }

    function reveal() {
        if (!scrollViewport || !streamMode)
            return;
        const top = mapToItem(scrollViewport.contentItem, 0, 0).y;
        const bottom = top + height;
        if (top < scrollViewport.contentY)
            scrollViewport.contentY = top;
        else if (bottom > scrollViewport.contentY + scrollViewport.height)
            scrollViewport.contentY = bottom - scrollViewport.height;
    }

    Item {
        anchors.fill: parent
        anchors.margins: Tokens.padCard
        visible: volumeRow.streamMode

        Rectangle {
            id: appBadge
            width: Tokens.tileSmall
            height: Tokens.tileSmall
            radius: Tokens.radiusTile
            color: volumeRow.muted ? volumeRow.host.panelOffFillColor : volumeRow.host.panelActiveFillColor

            NotificationAppIcon {
                anchors.centerIn: parent
                appIcon: String(volumeRow.nodeProperties["application.icon-name"] || "")
                fallbackIcon: "app-window"
                fallbackColor: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.accentColor
                iconSize: Tokens.iconMedium
            }
        }

        Text {
            anchors.left: appBadge.right
            anchors.leftMargin: Tokens.space2
            anchors.right: streamMute.left
            anchors.rightMargin: Tokens.space1
            height: Tokens.tileSmall
            text: volumeRow.appName
            color: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.textColor
            font.family: volumeRow.host.textFamily
            font.pixelSize: Tokens.textSmall
            font.weight: Tokens.weightTitle
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        MuteButton {
            id: streamMute
            anchors.right: parent.right
            host: volumeRow.host
            node: volumeRow.node
            accessibleName: volumeRow.appName
            onFocusEntered: volumeRow.reveal()
        }

        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: appBadge.bottom
            anchors.topMargin: Tokens.space2
            text: volumeRow.mediaTitle
            color: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.mutedTextColor
            font.family: volumeRow.host.textFamily
            font.pixelSize: Tokens.textCaption
            elide: Text.ElideRight
        }

        Text {
            anchors.left: parent.left
            anchors.bottom: streamSlider.top
            text: volumeRow.hasNode ? Math.round(volumeRow.volumeLevel * 100) + "%" : "—"
            color: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.accentColor
            font.family: volumeRow.host.monoFamily
            font.pixelSize: Tokens.textHeading
            font.weight: Tokens.weightEmphasis
            font.features: { "tnum": 1 }
        }

        Text {
            anchors.right: parent.right
            anchors.bottom: streamSlider.top
            anchors.bottomMargin: Tokens.space1
            text: volumeRow.channelText
            color: volumeRow.host.faintTextColor
            font.family: volumeRow.host.textFamily
            font.pixelSize: Tokens.textCaption
            font.features: { "tnum": 1 }
        }

        VolumeSlider {
            id: streamSlider
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            host: volumeRow.host
            node: volumeRow.node
            accessibleName: volumeRow.appName + " volume"
            onFocusEntered: volumeRow.reveal()
        }
    }

    Item {
        anchors.fill: parent
        anchors.margins: Tokens.padCard
        visible: !volumeRow.streamMode

        MuteButton {
            id: inputMute
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            host: volumeRow.host
            node: volumeRow.node
            iconName: volumeRow.iconName
            accessibleName: volumeRow.title
        }

        Text {
            anchors.left: inputMute.right
            anchors.leftMargin: Tokens.space2
            anchors.right: inputReading.left
            anchors.rightMargin: Tokens.space1
            height: Tokens.space4
            text: volumeRow.title + " · " + volumeRow.host.nodeTitle(volumeRow.node)
            color: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.mutedTextColor
            font.family: volumeRow.host.textFamily
            font.pixelSize: Tokens.textCaption
            elide: Text.ElideRight
        }

        Text {
            id: inputReading
            anchors.right: parent.right
            text: volumeRow.hasNode ? Math.round(volumeRow.volumeLevel * 100) + "%" : "—"
            color: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.secondaryAccentColor
            font.family: volumeRow.host.monoFamily
            font.pixelSize: Tokens.textCaption
            font.features: { "tnum": 1 }
        }

        VolumeSlider {
            anchors.left: inputMute.right
            anchors.leftMargin: Tokens.space2
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            host: volumeRow.host
            node: volumeRow.node
            activeColor: volumeRow.host.secondaryAccentColor
            accessibleName: volumeRow.title + " volume"
        }
    }

    component MuteButton: Rectangle {
        id: muteButton
        required property var host
        property PwNode node: null
        property string iconName: "volume-2"
        property string accessibleName: "Audio"
        readonly property bool muted: !!(node && node.audio && node.audio.muted)
        signal focusEntered()

        width: Tokens.tileSmall
        height: Tokens.tileSmall
        radius: Tokens.radiusChip
        color: activeFocus || mouse.containsMouse ? host.panelMutedCardColor : "transparent"
        border.width: activeFocus ? Tokens.borderThin : 0
        border.color: host.accentColor
        enabled: !!(node && node.ready && node.audio && node.audio.volumes.length > 0)
        activeFocusOnTab: true
        opacity: enabled ? 1 : Tokens.disabledControlOpacity
        Accessible.role: Accessible.CheckBox
        Accessible.name: accessibleName + " mute"
        Accessible.checked: muted
        Accessible.onPressAction: { if (enabled) host.toggleNodeMute(node); }
        onActiveFocusChanged: { if (activeFocus) focusEntered(); }
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                host.toggleNodeMute(node);
                event.accepted = true;
            }
        }

        SvgIcon {
            anchors.centerIn: parent
            iconName: muteButton.muted ? "volume-x" : muteButton.iconName
            iconSize: Tokens.iconSmall
            iconColor: muteButton.muted ? muteButton.host.faintTextColor : muteButton.host.mutedTextColor
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                muteButton.forceActiveFocus(Qt.MouseFocusReason);
                muteButton.host.toggleNodeMute(muteButton.node);
            }
        }
    }

    component VolumeSlider: Slider {
        id: volumeSlider
        required property var host
        property PwNode node: null
        property color activeColor: host.accentColor
        property string accessibleName: "Volume"
        readonly property bool muted: !!(node && node.audio && node.audio.muted)
        signal focusEntered()

        height: Tokens.controlSmall
        padding: 0
        leftPadding: Tokens.space1
        rightPadding: Tokens.space1
        from: 0
        to: 1
        stepSize: 0.01
        value: enabled ? host.clamp01(node.audio.volume) : 0
        enabled: !!(node && node.ready && node.audio && node.audio.volumes.length > 0)
        activeFocusOnTab: true
        opacity: enabled ? 1 : Tokens.disabledControlOpacity
        Accessible.name: accessibleName
        onMoved: host.setNodeVolume(node, value)
        onActiveFocusChanged: { if (activeFocus) focusEntered(); }

        background: Rectangle {
            x: volumeSlider.leftPadding
            y: (volumeSlider.height - height) / 2
            width: volumeSlider.availableWidth
            height: Tokens.space1
            radius: Tokens.radiusChip
            color: volumeSlider.host.softBorderColor

            Rectangle {
                width: parent.width * volumeSlider.visualPosition
                height: parent.height
                radius: parent.radius
                color: volumeSlider.muted ? volumeSlider.host.faintTextColor : volumeSlider.activeColor
            }
        }

        handle: Rectangle {
            x: volumeSlider.leftPadding + volumeSlider.visualPosition * volumeSlider.availableWidth - width / 2
            y: (volumeSlider.height - height) / 2
            width: Tokens.space2
            height: Tokens.space2
            radius: Tokens.radiusChip
            color: volumeSlider.muted ? volumeSlider.host.faintTextColor : volumeSlider.activeColor
            border.width: volumeSlider.activeFocus ? Tokens.borderThick : Tokens.borderThin
            border.color: volumeSlider.host.textColor
        }
    }
}
