import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import ".."

Item {
    id: bluetoothPage

    property var host
    // The existing discovery/actions target hci0, so the summary and list
    // must describe that adapter even on systems with multiple radios.
    readonly property var adapter: Bluetooth.adapters.values.find(a => a.adapterId === "hci0") || null
    readonly property bool radioOn: BluetoothService.enabled && adapter !== null && adapter.enabled
    // Nameless devices expose only their address as an alias and are mostly BLE beacons that cannot be paired from here.
    readonly property var devices: radioOn ? adapter.devices.values.slice().filter(d =>
        d.paired || d.bonded || d.connected || d.pairing || (d.deviceName || "").length > 0).sort((a, b) =>
        Number(b.connected) - Number(a.connected) || Number(b.paired) - Number(a.paired) || a.name.localeCompare(b.name)) : []
    readonly property var connectedDevices: devices.filter(d => d.connected)
    readonly property int connectedCount: connectedDevices.length
    readonly property int pairedCount: devices.filter(d => d.paired || d.bonded).length
    readonly property string headline: !radioOn ? "Bluetooth is off" : connectedCount === 0 ? "No device connected"
        : connectedDevices[0].name + (connectedCount > 1 ? " +" + (connectedCount - 1) : "")
    readonly property bool discoverable: radioOn && adapter.discoverable
    readonly property bool pageActive: visible && !!host && host.active
    // Audio link: only when the default sink is a Bluetooth node.
    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property var sinkProps: audioSink && audioSink.ready ? audioSink.properties : ({})
    readonly property bool audioLinkShown: radioOn && String(sinkProps["api.bluez5.address"] || "").length > 0
    readonly property string audioCodec: String(sinkProps["api.bluez5.codec"] || "").toUpperCase()
    readonly property string audioProfile: {
        const raw = String(sinkProps["api.bluez5.profile"] || "");
        if (raw === "a2dp-sink")
            return "A2DP (hi-fi)";
        if (raw === "headset-head-unit" || raw.indexOf("hfp") === 0 || raw.indexOf("hsp") === 0)
            return "HFP (call)";
        return raw;
    }
    readonly property int audioRate: Number(sinkProps["audio.rate"] || 0)
    property string pendingPath: ""
    property string selectedAddress: ""
    readonly property var selectedDevice: devices.find(d => d.address === selectedAddress) || null

    onSelectedDeviceChanged: {
        if (!selectedDevice) selectedAddress = "";
    }

    PwObjectTracker {
        objects: bluetoothPage.pageActive && bluetoothPage.audioSink ? [bluetoothPage.audioSink] : []
    }

    Binding {
        target: BluetoothBatteryService
        property: "watchedDevice"
        value: bluetoothPage.visible && bluetoothPage.host && bluetoothPage.host.active ? bluetoothPage.selectedDevice : null
    }

    function deviceBusy(device) {
        return !!device && ((pendingPath === device.dbusPath && ConnectivityService.actionStatus.length > 0)
            || device.pairing || device.state === BluetoothDeviceState.Connecting || device.state === BluetoothDeviceState.Disconnecting);
    }

    function activateDevice(device) {
        if (!device || !radioOn || deviceBusy(device) || ConnectivityService.actionStatus.length > 0) return;
        pendingPath = device.dbusPath;
        BluetoothService.connectDevice(device.dbusPath, device.connected, device.name);
    }

    function countText(count) { return String(count).padStart(2, "0"); }

    // BlueZ Icon strings; order matters (audio-headset before generic audio).
    function iconHas(icon, words) {
        const key = (icon || "").toLowerCase();
        return words.some(w => key.indexOf(w) >= 0);
    }

    function deviceType(icon) {
        if (iconHas(icon, ["headset", "headphone"])) return "Headphones";
        if (iconHas(icon, ["audio-card", "speaker"])) return "Speaker";
        if (iconHas(icon, ["phone"])) return "Phone";
        if (iconHas(icon, ["keyboard"])) return "Keyboard";
        if (iconHas(icon, ["mouse", "tablet", "pointing"])) return "Mouse";
        if (iconHas(icon, ["gaming", "joystick"])) return "Game controller";
        if (iconHas(icon, ["computer"])) return "Computer";
        if (iconHas(icon, ["video-display", "tv"])) return "Display";
        if (iconHas(icon, ["watch", "wearable"])) return "Watch";
        if (iconHas(icon, ["audio"])) return "Speaker";
        return "Bluetooth device";
    }

    function deviceIcon(icon) {
        if (iconHas(icon, ["headset", "headphone"])) return "headphones";
        if (iconHas(icon, ["audio-card", "speaker"])) return "speaker";
        if (iconHas(icon, ["phone"])) return "smartphone";
        if (iconHas(icon, ["keyboard"])) return "keyboard";
        if (iconHas(icon, ["mouse", "tablet", "pointing"])) return "mouse";
        if (iconHas(icon, ["gaming", "joystick"])) return "gamepad-2";
        if (iconHas(icon, ["computer"])) return "laptop";
        if (iconHas(icon, ["video-display", "tv"])) return "monitor";
        if (iconHas(icon, ["watch", "wearable"])) return "watch";
        return "bluetooth";
    }

    Connections {
        target: ConnectivityService
        function onActionStatusChanged() {
            if (ConnectivityService.actionStatus.length === 0)
                bluetoothPage.pendingPath = "";
        }
    }

    ControlCenterPageHeader {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        host: bluetoothPage.host
        title: bluetoothPage.selectedDevice ? "Device details" : "Bluetooth"

        ControlCenterSmallButton {
            host: bluetoothPage.host
            visible: bluetoothPage.selectedDevice !== null
            label: "Back"
            iconName: "arrow-left"
            onClicked: bluetoothPage.selectedAddress = ""
        }

        ControlCenterSmallButton {
            host: bluetoothPage.host
            visible: bluetoothPage.selectedDevice === null
            label: "Scan"
            iconName: "refresh-cw"
            enabled: bluetoothPage.radioOn
            onClicked: BluetoothService.startDiscovery()
        }

        ToggleSwitch {
            id: radioToggle
            width: Tokens.controlLarge
            height: Tokens.space5
            checked: bluetoothPage.radioOn
            interactive: BluetoothService.available
            onColor: bluetoothPage.host.accentColor
            offColor: bluetoothPage.host.panelOffFillColor
            knobColor: checked ? bluetoothPage.host.panelBackgroundColor : bluetoothPage.host.mutedTextColor
            activeFocusOnTab: true
            Accessible.role: Accessible.CheckBox
            Accessible.name: "Bluetooth radio"
            Accessible.checked: checked
            Accessible.onPressAction: { if (interactive) BluetoothService.toggleRadio(); }
            Keys.onPressed: event => {
                if (interactive && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                    BluetoothService.toggleRadio();
                    event.accepted = true;
                }
            }
            onToggled: BluetoothService.toggleRadio()
            Rectangle {
                anchors.fill: parent
                anchors.margins: -Tokens.borderThick
                radius: Tokens.radiusTile
                color: "transparent"
                border.width: Tokens.borderThin
                border.color: bluetoothPage.host.accentColor
                visible: radioToggle.activeFocus
            }
        }
    }

    ControlCenterCard {
        id: summaryCard
        visible: bluetoothPage.selectedDevice === null
        anchors.left: parent.left
        anchors.top: header.bottom
        anchors.topMargin: Tokens.space3
        anchors.bottom: parent.bottom
        width: Tokens.space6 * 6
        host: bluetoothPage.host

        ControlCenterSectionLabel {
            id: linkLabel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padCard
            host: bluetoothPage.host
            label: "Device link"
        }

        Item {
            id: emblem
            // The emblem and the optional Audio link card form one stack,
            // centred in the gap between the label and the info block.
            readonly property real freeTop: linkLabel.y + linkLabel.height
            readonly property real freeHeight: infoBlock.y - freeTop
            readonly property real stackHeight: height + (bluetoothPage.audioLinkShown ? Tokens.space3 + audioLink.height : 0)
            y: freeTop + Math.max(0, (freeHeight - stackHeight) / 2)
            anchors.horizontalCenter: parent.horizontalCenter
            // Grows to fill the gap when there is no Audio link card.
            width: bluetoothPage.audioLinkShown ? Tokens.space6 * 2 : Tokens.space6 * 4
            height: width
            opacity: bluetoothPage.radioOn ? 1 : Tokens.disabledControlOpacity

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: Tokens.borderThin
                border.color: Qt.alpha(bluetoothPage.host.accentColor, bluetoothPage.radioOn ? 0.30 : 0.12)
            }
            Rectangle {
                anchors.centerIn: parent
                width: emblem.width * 2 / 3
                height: width
                radius: width / 2
                color: "transparent"
                border.width: Tokens.borderThin
                border.color: Qt.alpha(bluetoothPage.host.accentColor, bluetoothPage.radioOn ? 0.18 : 0.08)
            }
            SvgIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                iconName: "bluetooth"
                iconSize: Tokens.tileSmall
                iconColor: bluetoothPage.radioOn ? bluetoothPage.host.accentColor : bluetoothPage.host.faintTextColor
            }

            // One dot per connected device (max 4) on the outer ring, starting at top-right.
            Repeater {
                model: bluetoothPage.radioOn ? Math.min(bluetoothPage.connectedCount, 4) : 0

                Item {
                    id: peer
                    required property int index
                    readonly property real angle: (-45 + index * 90) * Math.PI / 180
                    readonly property real ringRadius: emblem.width / 2
                    // Halo is twice the dot; the pulse only runs while visible and the radio is on.
                    readonly property real dotSize: Tokens.space1 + Tokens.space0
                    property real haloScale: 1
                    x: emblem.width / 2 + Math.cos(angle) * ringRadius
                    y: emblem.height / 2 + Math.sin(angle) * ringRadius

                    SequentialAnimation on haloScale {
                        running: bluetoothPage.visible && bluetoothPage.radioOn && bluetoothPage.host.active
                        loops: Animation.Infinite
                        NumberAnimation { to: 1.35; duration: Tokens.durSlow * 5; easing.type: Tokens.easeInOut }
                        NumberAnimation { to: 1; duration: Tokens.durSlow * 5; easing.type: Tokens.easeInOut }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: peer.dotSize * 2 * peer.haloScale
                        height: width
                        radius: width / 2
                        color: Qt.alpha(bluetoothPage.host.secondaryAccentColor, 0.25)
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: peer.dotSize
                        height: width
                        radius: width / 2
                        color: bluetoothPage.host.secondaryAccentColor
                    }
                }
            }
        }

        // Audio link card height: label + gap + up to three rows.
        // 16 + 4 + 3 * 16 = 68; stack with the 64 emblem and a 12 gap = 144,
        // inside the ~178 gap above the 120 info block (page 394 - 44 header - 12).
        Column {
            id: audioLink
            visible: bluetoothPage.audioLinkShown
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Tokens.padCard
            anchors.rightMargin: Tokens.padCard
            y: emblem.y + emblem.height + Tokens.space3
            spacing: Tokens.space0

            Text {
                width: parent.width
                height: Tokens.space4
                text: "Audio link"
                color: bluetoothPage.host.mutedTextColor
                font.family: bluetoothPage.host.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightTitle
                verticalAlignment: Text.AlignVCenter
            }
            SummaryRow {
                width: parent.width
                visible: bluetoothPage.audioCodec.length > 0
                label: "Codec"
                value: bluetoothPage.audioCodec
            }
            SummaryRow {
                width: parent.width
                visible: bluetoothPage.audioProfile.length > 0
                label: "Profile"
                value: bluetoothPage.audioProfile
            }
            SummaryRow {
                width: parent.width
                visible: bluetoothPage.audioRate > 0
                label: "Sample rate"
                value: (bluetoothPage.audioRate / 1000) + " kHz"
            }
        }

        Column {
            id: infoBlock
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padCard
            spacing: Tokens.space2

            Text {
                width: parent.width
                height: Tokens.space5
                text: bluetoothPage.headline
                color: bluetoothPage.radioOn && bluetoothPage.connectedCount > 0 ? bluetoothPage.host.accentColor : bluetoothPage.host.mutedTextColor
                font.family: bluetoothPage.host.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightTitle
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                elide: Text.ElideRight
            }
            SummaryRow {
                width: parent.width
                label: "Connected"
                value: bluetoothPage.connectedCount + " / " + bluetoothPage.pairedCount
            }
            SummaryRow {
                width: parent.width
                label: "Adapter"
                value: bluetoothPage.adapter ? bluetoothPage.adapter.adapterId : "Unavailable"
            }
            SummaryRow {
                width: parent.width
                label: "Local name"
                value: bluetoothPage.adapter ? bluetoothPage.adapter.name : "—"
            }
            SummaryRow {
                width: parent.width
                label: "Discoverable"
                value: bluetoothPage.discoverable ? "On" : "Off"
                valueColor: bluetoothPage.discoverable ? bluetoothPage.host.accentColor : bluetoothPage.host.faintTextColor
            }
        }
    }

    ControlCenterCard {
        visible: bluetoothPage.selectedDevice === null
        anchors.left: summaryCard.right
        anchors.leftMargin: Tokens.space3
        anchors.right: parent.right
        anchors.top: summaryCard.top
        anchors.bottom: summaryCard.bottom
        host: bluetoothPage.host

        ControlCenterSectionLabel {
            id: devicesLabel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padCard
            host: bluetoothPage.host
            label: "Paired & nearby"
            countText: bluetoothPage.countText(bluetoothPage.devices.length)
        }

        Item {
            id: viewport
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: devicesLabel.bottom
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padCard
            // Alpha fade instead of painted panel colour, which would show as a band on the translucent card.
            readonly property bool fadeTop: deviceFlickable.contentY > Tokens.borderThin
            readonly property bool fadeBottom: deviceFlickable.contentHeight > deviceFlickable.height + Tokens.borderThin
                && deviceFlickable.contentY < deviceFlickable.contentHeight - deviceFlickable.height - Tokens.borderThin
            layer.enabled: fadeTop || fadeBottom
            layer.effect: OpacityMask {
                maskSource: Item {
                    width: viewport.width
                    height: viewport.height
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0; color: viewport.fadeTop ? "transparent" : "black" }
                            GradientStop { position: Math.min(0.5, Tokens.space4 / Math.max(1, viewport.height)); color: "black" }
                            GradientStop { position: Math.max(0.5, 1 - Tokens.space4 / Math.max(1, viewport.height)); color: "black" }
                            GradientStop { position: 1; color: viewport.fadeBottom ? "transparent" : "black" }
                        }
                    }
                }
            }
            clip: true

            Flickable {
                id: deviceFlickable
                anchors.fill: parent
                contentHeight: deviceList.height
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                Column {
                    id: deviceList
                    width: parent.width
                    spacing: Tokens.space2

                    Repeater {
                        model: bluetoothPage.devices

                        Rectangle {
                            id: deviceRow
                            required property var modelData
                            readonly property bool pending: bluetoothPage.pendingPath === modelData.dbusPath && ConnectivityService.actionStatus.length > 0
                            readonly property bool busy: bluetoothPage.deviceBusy(modelData)
                            readonly property var batteries: BluetoothBatteryService.batteriesFor(modelData)
                            readonly property real batteryLevel: batteries.length > 0 ? Math.min(...batteries.map(b => b.level)) : 0
                            width: deviceList.width
                            height: Tokens.rowHeight
                            radius: Tokens.radiusRow
                            color: modelData.connected ? bluetoothPage.host.panelActiveFillColor : bluetoothPage.host.panelMutedCardColor
                            border.width: Tokens.borderThin
                            border.color: modelData.connected || busy ? bluetoothPage.host.panelActiveBorderColor : bluetoothPage.host.softBorderColor

                            MouseArea {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.right: deviceAction.left
                                cursorShape: Qt.PointingHandCursor
                                onClicked: bluetoothPage.selectedAddress = deviceRow.modelData.address
                            }

                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: "Details for " + modelData.name
                            Accessible.onPressAction: bluetoothPage.selectedAddress = modelData.address
                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    bluetoothPage.selectedAddress = modelData.address;
                                    event.accepted = true;
                                }
                            }

                            SvgIcon {
                                id: deviceGlyph
                                anchors.left: parent.left
                                anchors.leftMargin: Tokens.padCard
                                iconName: bluetoothPage.deviceIcon(deviceRow.modelData.icon)
                                iconSize: Tokens.iconSmall
                                iconColor: deviceRow.modelData.connected || deviceRow.busy ? bluetoothPage.host.accentColor : bluetoothPage.host.mutedTextColor
                            }

                            Column {
                                anchors.left: deviceGlyph.right
                                anchors.leftMargin: Tokens.space2
                                anchors.right: batterySlot.visible ? batterySlot.left : deviceAction.left
                                anchors.rightMargin: Tokens.space2
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Tokens.space0
                                Text {
                                    width: parent.width
                                    text: deviceRow.modelData.name
                                    color: bluetoothPage.host.textColor
                                    font.family: bluetoothPage.host.textFamily
                                    font.pixelSize: Tokens.textSmall
                                    font.weight: Tokens.weightTitle
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: parent.width
                                    text: deviceRow.pending && BluetoothService.pairingPasskey.length > 0 ? (BluetoothService.pairingNeedsTyping ? "Type " : "Confirm ") + BluetoothService.pairingPasskey + " on the device" : (deviceRow.modelData.pairing ? "Pairing…" : deviceRow.pending ? (deviceRow.modelData.connected ? "Disconnecting…" : deviceRow.modelData.paired ? "Connecting…" : "Pairing / connecting…") : deviceRow.modelData.state === BluetoothDeviceState.Connecting ? "Connecting…" : deviceRow.modelData.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…" : deviceRow.modelData.connected ? "Connected" : "Available") + " · " + bluetoothPage.deviceType(deviceRow.modelData.icon)
                                    color: deviceRow.busy ? bluetoothPage.host.accentColor : bluetoothPage.host.mutedTextColor
                                    font.family: bluetoothPage.host.textFamily
                                    font.pixelSize: Tokens.textCaption
                                    elide: Text.ElideRight
                                }
                            }

                            ControlCenterBatteryChip {
                                id: batterySlot
                                anchors.right: deviceAction.left
                                anchors.rightMargin: Tokens.space2
                                anchors.verticalCenter: parent.verticalCenter
                                host: bluetoothPage.host
                                level: deviceRow.batteryLevel
                                visible: deviceRow.batteries.length > 0
                            }

                            ControlCenterSmallButton {
                                id: deviceAction
                                anchors.right: parent.right
                                anchors.rightMargin: Tokens.padCard
                                anchors.verticalCenter: parent.verticalCenter
                                host: bluetoothPage.host
                                label: deviceRow.modelData.connected ? "Disconnect" : "Connect"
                                iconName: deviceRow.modelData.connected ? "x" : "circle-plus"
                                danger: deviceRow.modelData.connected
                                accessibleName: label + " " + deviceRow.modelData.name
                                enabled: bluetoothPage.radioOn && !deviceRow.busy && ConnectivityService.actionStatus.length === 0
                                onClicked: bluetoothPage.activateDevice(deviceRow.modelData)
                                onActiveFocusChanged: {
                                    if (activeFocus)
                                        deviceFlickable.contentY = Math.max(0, Math.min(deviceFlickable.contentHeight - deviceFlickable.height,
                                            Math.max(deviceRow.y + deviceRow.height - deviceFlickable.height, Math.min(deviceFlickable.contentY, deviceRow.y))));
                                }
                            }
                        }
                    }

                    Item {
                        width: 1
                        height: Tokens.space2
                    }
                }
            }

            Text {
                anchors.fill: parent
                visible: bluetoothPage.devices.length === 0
                text: !bluetoothPage.adapter ? "No Bluetooth adapter" : !bluetoothPage.radioOn ? "Bluetooth is off" : bluetoothPage.adapter.discovering ? "Searching for devices…" : "No devices found"
                color: bluetoothPage.host.mutedTextColor
                font.family: bluetoothPage.host.textFamily
                font.pixelSize: Tokens.textBody
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

        }
    }

    ControlCenterBluetoothDevicePage {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.topMargin: Tokens.space3
        anchors.bottom: parent.bottom
        visible: bluetoothPage.selectedDevice !== null
        host: bluetoothPage.host
        device: bluetoothPage.selectedDevice
        deviceType: device ? bluetoothPage.deviceType(device.icon) : ""
        iconName: device ? bluetoothPage.deviceIcon(device.icon) : "bluetooth"
        busy: bluetoothPage.deviceBusy(device)
        actionEnabled: bluetoothPage.radioOn && !busy && ConnectivityService.actionStatus.length === 0
        onActionRequested: bluetoothPage.activateDevice(device)
    }

    component SummaryRow: Item {
        property string label
        property string value
        property color valueColor: bluetoothPage.host.textColor
        height: Tokens.space4
        Text {
            anchors.left: parent.left
            anchors.right: summaryValue.left
            anchors.rightMargin: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            text: parent.label
            color: bluetoothPage.host.faintTextColor
            font.family: bluetoothPage.host.textFamily
            font.pixelSize: Tokens.textCaption
            elide: Text.ElideRight
        }
        Text {
            id: summaryValue
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: parent.value
            color: parent.valueColor
            font.family: bluetoothPage.host.textFamily
            font.pixelSize: Tokens.textCaption
            font.features: { "tnum": 1 }
        }
    }
}
