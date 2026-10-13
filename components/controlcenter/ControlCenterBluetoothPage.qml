import QtQuick
import Quickshell.Bluetooth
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
    readonly property int connectedCount: devices.filter(d => d.connected).length
    readonly property bool discoverable: radioOn && adapter.discoverable
    property string pendingPath: ""
    property string selectedAddress: ""
    readonly property var selectedDevice: devices.find(d => d.address === selectedAddress) || null

    onSelectedDeviceChanged: {
        if (!selectedDevice) selectedAddress = "";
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

    function deviceType(icon) {
        if (icon.indexOf("headset") >= 0 || icon.indexOf("headphone") >= 0) return "Headphones";
        if (icon.indexOf("mouse") >= 0) return "Mouse";
        if (icon.indexOf("keyboard") >= 0) return "Keyboard";
        if (icon.indexOf("audio") >= 0 || icon.indexOf("speaker") >= 0) return "Speaker";
        if (icon.indexOf("phone") >= 0) return "Phone";
        if (icon.indexOf("computer") >= 0) return "Computer";
        return "Bluetooth device";
    }

    function deviceIcon(icon) {
        if (icon.indexOf("keyboard") >= 0) return "keyboard";
        if (icon.indexOf("speaker") >= 0 || icon === "audio-card") return "volume-2";
        if (icon.indexOf("computer") >= 0) return "monitor";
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

        Item {
            width: radioLabel.implicitWidth + Tokens.space2 + radioToggle.width
            height: Tokens.tileSmall

            Text {
                id: radioLabel
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Bluetooth"
                color: bluetoothPage.host.mutedTextColor
                font.family: bluetoothPage.host.textFamily
                font.pixelSize: Tokens.textCaption
            }

            ToggleSwitch {
                id: radioToggle
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.controlMedium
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
            anchors.top: linkLabel.bottom
            anchors.topMargin: Tokens.space4
            anchors.horizontalCenter: parent.horizontalCenter
            width: Tokens.space6 * 3
            height: width
            opacity: bluetoothPage.radioOn ? 1 : Tokens.disabledControlOpacity

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: Tokens.borderThin
                border.color: bluetoothPage.host.softBorderColor
            }
            Rectangle {
                anchors.centerIn: parent
                width: Tokens.space6 * 2
                height: width
                radius: width / 2
                color: "transparent"
                border.width: Tokens.borderThin
                border.color: bluetoothPage.host.softBorderColor
            }
            SvgIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                iconName: "bluetooth"
                iconSize: Tokens.tileSmall
                iconColor: bluetoothPage.radioOn ? bluetoothPage.host.accentColor : bluetoothPage.host.faintTextColor
            }
            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: Tokens.space4
                width: Tokens.space1 + Tokens.space0
                height: width
                radius: width / 2
                visible: bluetoothPage.connectedCount > 0
                color: bluetoothPage.host.accentColor
            }
        }

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: emblem.bottom
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padCard
            spacing: Tokens.space3

            Text {
                width: parent.width
                height: Tokens.space5
                text: bluetoothPage.radioOn ? bluetoothPage.connectedCount + (bluetoothPage.connectedCount === 1 ? " device connected" : " devices connected") : "Bluetooth is off"
                color: bluetoothPage.radioOn ? bluetoothPage.host.accentColor : bluetoothPage.host.mutedTextColor
                font.family: bluetoothPage.host.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightTitle
                font.features: { "tnum": 1 }
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
            SummaryRow {
                width: parent.width
                label: "CONNECTED"
                value: bluetoothPage.countText(bluetoothPage.connectedCount)
                valueColor: bluetoothPage.radioOn ? bluetoothPage.host.accentColor : bluetoothPage.host.faintTextColor
            }
            SummaryRow {
                width: parent.width
                label: "ADAPTER"
                value: bluetoothPage.adapter ? bluetoothPage.adapter.adapterId : "Unavailable"
            }
            Rectangle {
                width: parent.width
                height: Tokens.borderThin
                color: bluetoothPage.host.softBorderColor
            }
            Text {
                width: parent.width
                text: bluetoothPage.adapter ? bluetoothPage.adapter.name : "No Bluetooth adapter"
                color: bluetoothPage.host.mutedTextColor
                font.family: bluetoothPage.host.textFamily
                font.pixelSize: Tokens.textCaption
                elide: Text.ElideRight
            }
            SummaryRow {
                width: parent.width
                label: "DISCOVERABLE"
                value: bluetoothPage.discoverable ? "ON" : "OFF"
                valueColor: bluetoothPage.discoverable ? bluetoothPage.host.accentColor : bluetoothPage.host.faintTextColor
            }
            Rectangle {
                width: parent.width
                height: Tokens.space1
                radius: height / 2
                color: bluetoothPage.host.panelOffFillColor
                Rectangle {
                    width: bluetoothPage.discoverable ? parent.width : 0
                    height: parent.height
                    radius: height / 2
                    color: bluetoothPage.host.accentColor
                }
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
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: devicesLabel.bottom
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.padCard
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

                            Column {
                                id: batterySlot
                                anchors.right: deviceAction.left
                                anchors.rightMargin: Tokens.space2
                                anchors.verticalCenter: parent.verticalCenter
                                width: Tokens.rowHeightCompact
                                spacing: Tokens.space1
                                visible: deviceRow.batteries.length > 0
                                Text {
                                    width: parent.width
                                    text: Math.round(deviceRow.batteryLevel * 100) + "%"
                                    horizontalAlignment: Text.AlignRight
                                    color: bluetoothPage.host.accentColor
                                    font.family: bluetoothPage.host.monoFamily
                                    font.pixelSize: Tokens.textCaption
                                    font.features: { "tnum": 1 }
                                }
                                Rectangle {
                                    width: parent.width
                                    height: Tokens.borderThick
                                    color: bluetoothPage.host.panelOffFillColor
                                    Rectangle {
                                        width: parent.width * deviceRow.batteryLevel
                                        height: parent.height
                                        color: bluetoothPage.host.accentColor
                                    }
                                }
                            }

                            ControlCenterSmallButton {
                                id: deviceAction
                                anchors.right: parent.right
                                anchors.rightMargin: Tokens.padCard
                                anchors.verticalCenter: parent.verticalCenter
                                host: bluetoothPage.host
                                label: deviceRow.modelData.connected ? "Disconnect" : "Connect"
                                iconName: deviceRow.modelData.connected ? "x" : "circle-plus"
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

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Tokens.barHeight
                visible: deviceFlickable.contentHeight > deviceFlickable.height + Tokens.borderThin
                    && deviceFlickable.contentY < deviceFlickable.contentHeight - deviceFlickable.height - Tokens.borderThin
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(bluetoothPage.host.panelBackgroundColor, 0) }
                    GradientStop { position: 0.5; color: Qt.alpha(bluetoothPage.host.panelBackgroundColor, bluetoothPage.host.panelBackgroundColor.a / 2) }
                    GradientStop { position: 1; color: bluetoothPage.host.panelBackgroundColor }
                }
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
            font.family: bluetoothPage.host.monoFamily
            font.pixelSize: Tokens.textCaption
            font.features: { "tnum": 1 }
        }
    }
}
