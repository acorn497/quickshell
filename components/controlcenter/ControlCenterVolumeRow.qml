import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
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
    // Stream cards with room to spare (one column) put name and title on one line.
    property bool wide: false
    // Pill capsule (space4) plus borderThick each side for the focus outline.
    readonly property int sliderHeight: Tokens.space4 + Tokens.space1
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

    // Input card: 36 (mute button) + 2 + 16 (device) + 8 + 20 (slider) + padding.
    height: streamMode ? Tokens.rowHeight * 2 + Tokens.space4
        : Tokens.controlLarge + Tokens.space0 + Tokens.space4 + Tokens.space2 + sliderHeight + Tokens.padCard * 2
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

    component MicToggle: Rectangle {
        id: largeMute
        required property var host
        property PwNode node: null
        property string accessibleName: "Audio"
        readonly property bool muted: !!(node && node.audio && node.audio.muted)

        width: Tokens.space6 * 3
        height: Tokens.controlLarge
        radius: Tokens.radiusTile
        color: muted ? Qt.alpha(host.warningColor, largeMouse.pressed ? 0.26 : largeMouse.containsMouse ? 0.2 : 0.12)
            : largeMouse.pressed ? host.panelBackgroundAltColor
            : largeMouse.containsMouse ? host.panelMutedCardColor : host.panelOffFillColor
        border.width: activeFocus ? Tokens.borderThick : Tokens.borderThin
        border.color: activeFocus ? host.accentColor : muted ? Qt.alpha(host.warningColor, 0.45) : host.softBorderColor
        enabled: !!(node && node.ready && node.audio && node.audio.volumes.length > 0)
        activeFocusOnTab: true
        opacity: enabled ? 1 : Tokens.disabledControlOpacity
        Accessible.role: Accessible.CheckBox
        Accessible.name: accessibleName + " mute"
        Accessible.checked: muted
        Accessible.onPressAction: { if (enabled) host.toggleNodeMute(node); }
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                host.toggleNodeMute(node);
                event.accepted = true;
            }
        }

        Row {
            anchors.centerIn: parent
            spacing: Tokens.space2

            SvgIcon {
                iconName: "mic"
                iconSize: Tokens.iconMedium
                iconColor: largeMute.muted ? largeMute.host.warningColor : largeMute.host.mutedTextColor
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: largeMute.muted ? "Muted" : "Mute"
                color: largeMute.muted ? largeMute.host.warningColor : largeMute.host.textColor
                font.family: largeMute.host.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightTitle
            }
        }

        MouseArea {
            id: largeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                largeMute.forceActiveFocus(Qt.MouseFocusReason);
                largeMute.host.toggleNodeMute(largeMute.node);
            }
        }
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

        // Wide cards put "App · title" on one line; half-width cards keep the
        // title on its own line below the name.
        Text {
            id: appNameText
            anchors.left: appBadge.right
            anchors.leftMargin: Tokens.space2
            height: Tokens.tileSmall
            width: volumeRow.wide
                ? Math.min(implicitWidth, streamMute.x - x - Tokens.space1)
                : streamMute.x - x - Tokens.space1
            text: volumeRow.appName
            color: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.textColor
            font.family: volumeRow.host.textFamily
            font.pixelSize: Tokens.textSmall
            font.weight: Tokens.weightTitle
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        Text {
            anchors.left: volumeRow.wide ? appNameText.right : parent.left
            anchors.leftMargin: volumeRow.wide ? Tokens.space1 : 0
            anchors.right: volumeRow.wide ? streamMute.left : parent.right
            anchors.rightMargin: volumeRow.wide ? Tokens.space1 : 0
            anchors.top: volumeRow.wide ? appBadge.top : appBadge.bottom
            anchors.topMargin: volumeRow.wide ? 0 : Tokens.space2
            height: volumeRow.wide ? Tokens.tileSmall : implicitHeight
            visible: volumeRow.mediaTitle.length > 0
            text: (volumeRow.wide ? "· " : "") + volumeRow.mediaTitle
            textFormat: Text.PlainText
            color: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.mutedTextColor
            font.family: volumeRow.host.textFamily
            font.pixelSize: Tokens.textCaption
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
            anchors.bottom: streamSlider.top
            text: volumeRow.hasNode ? Math.round(volumeRow.volumeLevel * 100) + "%" : "—"
            color: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.secondaryAccentColor
            font.family: volumeRow.host.textFamily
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

    // Input card: title row with the large mute toggle, the device name on its
    // own line, then the pill slider with its readout.
    Item {
        id: inputLayout
        anchors.fill: parent
        anchors.margins: Tokens.padCard
        visible: !volumeRow.streamMode

        Rectangle {
            id: inputBadge
            width: Tokens.tileSmall
            height: Tokens.tileSmall
            anchors.verticalCenter: inputMute.verticalCenter
            radius: Tokens.radiusTile
            color: volumeRow.muted ? volumeRow.host.panelOffFillColor : volumeRow.host.panelActiveFillColor

            SvgIcon {
                anchors.centerIn: parent
                iconName: volumeRow.iconName
                iconSize: Tokens.iconMedium
                iconColor: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.secondaryAccentColor
            }
        }

        Text {
            anchors.left: inputBadge.right
            anchors.leftMargin: Tokens.space2
            anchors.right: inputMute.left
            anchors.rightMargin: Tokens.space2
            anchors.verticalCenter: inputMute.verticalCenter
            text: volumeRow.title
            color: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.textColor
            font.family: volumeRow.host.textFamily
            font.pixelSize: Tokens.textBody
            font.weight: Tokens.weightTitle
            elide: Text.ElideRight
        }

        MicToggle {
            id: inputMute
            anchors.right: parent.right
            anchors.top: parent.top
            host: volumeRow.host
            node: volumeRow.node
            accessibleName: volumeRow.title
        }

        Text {
            id: inputDevice
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: inputMute.bottom
            anchors.topMargin: Tokens.space0
            height: Tokens.space4
            text: volumeRow.host.nodeTitle(volumeRow.node)
            color: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.mutedTextColor
            font.family: volumeRow.host.textFamily
            font.pixelSize: Tokens.textCaption
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        Text {
            id: inputReading
            anchors.right: parent.right
            anchors.verticalCenter: inputSlider.verticalCenter
            width: Tokens.space6 + Tokens.space1
            horizontalAlignment: Text.AlignRight
            text: volumeRow.hasNode ? Math.round(volumeRow.volumeLevel * 100) + "%" : "—"
            color: volumeRow.muted ? volumeRow.host.faintTextColor : volumeRow.host.secondaryAccentColor
            font.family: volumeRow.host.textFamily
            font.pixelSize: Tokens.textSmall
            font.weight: Tokens.weightEmphasis
            font.features: { "tnum": 1 }
        }

        VolumeSlider {
            id: inputSlider
            anchors.left: parent.left
            anchors.right: inputReading.left
            anchors.rightMargin: Tokens.space2
            anchors.top: inputDevice.bottom
            anchors.topMargin: Tokens.space2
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
        property color activeColor: host.secondaryAccentColor
        property string accessibleName: "Volume"
        readonly property bool muted: !!(node && node.audio && node.audio.muted)
        signal focusEntered()

        // Capsule (space4) plus room for the focus outline on both sides.
        height: Tokens.space4 + Tokens.space1
        padding: 0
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

        background: Item {
            // Sibling of the capsule, not a child: it must stay out of the
            // layer it masks. `clip` would not round the fill's corners.
            Rectangle {
                id: capsuleMask
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: Tokens.space4
                radius: height / 2
                visible: false
                layer.enabled: true
            }

            Rectangle {
                id: capsule
                anchors.fill: capsuleMask
                radius: capsuleMask.radius
                color: volumeSlider.host.panelOffFillColor
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: capsuleMask
                }

                Rectangle {
                    id: capsuleFill
                    width: parent.width * volumeSlider.visualPosition
                    height: parent.height
                    radius: parent.radius
                    color: volumeSlider.muted ? volumeSlider.host.faintTextColor : volumeSlider.activeColor

                    // Slim inner knob, inset from the end of the fill.
                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: Tokens.space1 + Tokens.borderThin
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.borderThick
                        height: Tokens.space3
                        radius: width / 2
                        color: volumeSlider.host.textColor
                        visible: capsuleFill.width > Tokens.space4
                    }
                }
            }

            Rectangle {
                anchors.fill: capsuleMask
                anchors.margins: -Tokens.borderThick
                radius: height / 2
                color: "transparent"
                border.width: Tokens.borderThick
                border.color: volumeSlider.host.accentColor
                visible: volumeSlider.activeFocus
            }
        }

        handle: Item {}
    }
}
