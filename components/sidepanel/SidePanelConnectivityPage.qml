import QtQuick
import ".."

Column {
    id: connectivityPage

    property var panel

    readonly property bool passwordPromptVisible: panel.connectivityMode === "wifi" && ConnectivityService.wifiPasswordSsid.length > 0
    readonly property bool statusVisible: ConnectivityService.actionStatus.length > 0

    spacing: Tokens.space3

    Connections {
        function onWifiPasswordRequested() {
            passwordInput.text = "";
            passwordInput.forceActiveFocus();
        }

        target: ConnectivityService
    }

    // Same vertical metrics as SidePanelPageHeader-based pages: back button,
    // gap, then an 82px header band, so the card below starts at
    // Tokens.pageContentTop just like Activity/Volume/Notifications.
    Item {
        width: parent.width
        height: Tokens.backButtonHeight + Tokens.space3 + Tokens.pageHeaderHeight

        SidePanelBackButton {
            id: connectivityBackButton

            panel: connectivityPage.panel
            width: Tokens.backButtonWidth
            anchors.left: parent.left
            anchors.top: parent.top
            onClicked: panel.closeConnectivityManager()
        }

        Column {
            id: connectivityTitleBlock

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: connectivityBackButton.bottom
            anchors.topMargin: Tokens.space3 + Math.max(0, Math.round((Tokens.pageHeaderHeight - height) / 2))
            spacing: Tokens.space0

            Text {
                width: parent.width
                text: panel.connectivityMode === "wifi" ? "Wi-Fi Networks" : "Bluetooth Devices"
                color: panel.textColor
                font.family: panel.titleFamily
                font.pixelSize: Tokens.textHeading
                font.weight: Tokens.weightTitle
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: panel.connectivityMode === "wifi" ? ConnectivityService.wifiStatusText + (ConnectivityService.networkConnected && !ConnectivityService.wifiConnected ? " · " + ConnectivityService.networkStatusText : "") : BluetoothService.statusText
                color: panel.mutedTextColor
                font.family: panel.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightBody
                elide: Text.ElideRight
            }
        }

        Row {
            id: connectionActions

            anchors.right: parent.right
            anchors.top: parent.top
            spacing: Tokens.space2

            SidePanelIconButton {
                panel: connectivityPage.panel
                buttonSize: Tokens.controlMedium
                iconName: panel.connectivityMode === "wifi" ? (ConnectivityService.wifiEnabled ? "wifi" : "wifi-off") : "bluetooth"
                iconSize: Tokens.iconMedium
                backgroundColor: panel.panelMutedCardColor
                tooltipText: panel.connectivityMode === "wifi" ? (ConnectivityService.wifiEnabled ? "Turn off" : "Turn on") : (BluetoothService.enabled ? "Turn off" : "Turn on")
                onClicked: panel.connectivityMode === "wifi" ? ConnectivityService.toggleWifi() : BluetoothService.toggleRadio()
            }

            SidePanelIconButton {
                panel: connectivityPage.panel
                buttonSize: Tokens.controlMedium
                iconName: "rotate-ccw"
                iconSize: Tokens.iconMedium
                backgroundColor: panel.panelMutedCardColor
                tooltipText: panel.connectivityMode === "wifi" ? "Refresh" : "Scan"
                onClicked: panel.connectivityMode === "wifi" ? ConnectivityService.refreshWifiNetworks(true) : BluetoothService.startDiscovery()
            }

            SidePanelIconButton {
                panel: connectivityPage.panel
                buttonSize: Tokens.controlMedium
                visible: panel.connectivityMode === "wifi"
                iconName: "settings"
                iconSize: Tokens.iconMedium
                backgroundColor: panel.panelMutedCardColor
                tooltipText: "Connections"
                onClicked: ConnectivityService.openWifiEditor()
            }
        }
    }

    SidePanelCard {
        panel: connectivityPage.panel
        width: parent.width
        height: parent.height - Tokens.pageContentTop
        clip: true

        Column {
            id: connectivityCardContent

            anchors.fill: parent
            anchors.margins: Tokens.padCard
            spacing: Tokens.space3

            Text {
                id: connectionStatusText

                width: parent.width
                height: connectivityPage.statusVisible ? Tokens.space4 : 0
                visible: height > 0
                clip: true
                text: ConnectivityService.actionStatus
                color: panel.mutedTextColor
                font.family: panel.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightBody
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter

                Behavior on height {
                    NumberAnimation {
                        duration: Tokens.durMedium
                        easing.type: Tokens.easeStandard
                    }
                }
            }

            Rectangle {
                id: passwordPrompt

                width: parent.width
                height: connectivityPage.passwordPromptVisible ? passwordPromptContent.implicitHeight + Tokens.padRow * 2 : 0
                visible: height > 0
                clip: true
                radius: Tokens.radiusRow
                color: panel.panelMutedCardColor
                border.color: panel.panelActiveBorderColor
                border.width: Tokens.borderThin

                Behavior on height {
                    NumberAnimation {
                        duration: Tokens.durMedium
                        easing.type: Tokens.easeStandard
                    }
                }

                Column {
                    id: passwordPromptContent

                    anchors.fill: parent
                    anchors.margins: Tokens.padRow
                    spacing: Tokens.space2

                    Text {
                        width: parent.width
                        height: Tokens.iconSmall
                        text: ConnectivityService.wifiPasswordError.length > 0 ? ConnectivityService.wifiPasswordError : "Password for " + ConnectivityService.wifiPasswordSsid
                        color: ConnectivityService.wifiPasswordError.length > 0 ? panel.warningColor : panel.mutedTextColor
                        font.family: panel.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.weight: Tokens.weightBody
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter

                        Behavior on color {
                            ColorAnimation {
                                duration: Tokens.durFast
                                easing.type: Tokens.easeStandard
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: Tokens.controlMedium
                        radius: Tokens.radiusTile
                        color: panel.panelBackgroundAltColor
                        border.color: passwordInput.activeFocus ? panel.accentColor : panel.softBorderColor
                        border.width: Tokens.borderThin

                        TextInput {
                            id: passwordInput

                            property bool revealed: false

                            anchors.fill: parent
                            anchors.leftMargin: Tokens.padRow
                            anchors.rightMargin: Tokens.padRow
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: revealed ? TextInput.Normal : TextInput.Password
                            color: panel.textColor
                            selectionColor: panel.panelActiveFillColor
                            selectedTextColor: panel.textColor
                            font.family: panel.textFamily
                            font.pixelSize: Tokens.textBody
                            clip: true
                            selectByMouse: true
                            onActiveFocusChanged: panel.englishInputFocusChanged(activeFocus)
                            onAccepted: ConnectivityService.submitWifiPassword(text)
                            Keys.onEscapePressed: ConnectivityService.closeWifiPasswordPrompt()

                            Text {
                                anchors.fill: parent
                                text: "Network password"
                                color: panel.mutedTextColor
                                font.family: panel.textFamily
                                font.pixelSize: Tokens.textBody
                                verticalAlignment: Text.AlignVCenter
                                opacity: parent.text.length === 0 ? 0.58 : 0
                                visible: opacity > 0
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        spacing: Tokens.space1

                        PillButton {
                            label: passwordInput.revealed ? "Hide" : "Show"
                            interactive: true
                            backgroundColor: panel.panelCardColor
                            selectedColor: panel.panelActiveFillColor
                            selectedTextColor: panel.textColor
                            mutedTextColor: panel.mutedTextColor
                            textFamily: panel.textFamily
                            textSize: Tokens.textCaption
                            onClicked: passwordInput.revealed = !passwordInput.revealed
                        }

                        PillButton {
                            label: "Cancel"
                            interactive: true
                            backgroundColor: panel.panelCardColor
                            selectedColor: panel.panelActiveFillColor
                            selectedTextColor: panel.textColor
                            mutedTextColor: panel.mutedTextColor
                            textFamily: panel.textFamily
                            textSize: Tokens.textCaption
                            onClicked: ConnectivityService.closeWifiPasswordPrompt()
                        }

                        PillButton {
                            label: ConnectivityService.wifiBusy ? "Wait" : "Connect"
                            interactive: !ConnectivityService.wifiBusy
                            selected: !ConnectivityService.wifiBusy
                            backgroundColor: panel.panelCardColor
                            selectedColor: panel.panelActiveFillColor
                            selectedTextColor: panel.textColor
                            mutedTextColor: panel.mutedTextColor
                            textFamily: panel.textFamily
                            textSize: Tokens.textCaption
                            onClicked: ConnectivityService.submitWifiPassword(passwordInput.text)
                        }
                    }
                }
            }

            // The reservations are taken from the siblings' own (animated)
            // height/visible rather than the raw flags, so this Flickable
            // resizes in lockstep with the status text and password prompt
            // as they expand/collapse instead of snapping ahead of them.
            Flickable {
                width: parent.width
                height: parent.height - (connectionStatusText.visible ? connectionStatusText.height + connectivityCardContent.spacing : 0) - (passwordPrompt.visible ? passwordPrompt.height + connectivityCardContent.spacing : 0)
                clip: true
                contentHeight: connectionList.height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: connectionList

                    width: parent.width
                    spacing: Tokens.space2

                    Repeater {
                        model: panel.connectivityMode === "wifi" ? ConnectivityService.wifiNetworks : BluetoothService.devices

                        DeviceRow {
                            width: connectionList.width
                            panel: connectivityPage.panel
                            iconName: panel.connectivityMode === "wifi" ? (modelData.secured ? "lock" : "wifi") : "bluetooth"
                            title: panel.connectivityMode === "wifi" ? modelData.ssid : modelData.name
                            subtitle: panel.connectivityMode === "wifi" ? (modelData.saved ? "Saved · " : "") + modelData.security + " · " + modelData.signal + "%" : modelData.connected ? "Connected" : modelData.paired ? "Paired" : "Available"
                            active: panel.connectivityMode === "wifi" ? modelData.active : modelData.connected
                            // Pins the "in progress" state to the exact row the user acted
                            // on, so a second click reads as ignored rather than dead.
                            busy: panel.connectivityMode === "wifi" && ConnectivityService.wifiBusy && ConnectivityService.wifiPendingSsid === modelData.ssid
                            actionText: busy ? (active ? "Disconnecting…" : "Connecting…") : (active ? "Disconnect" : "Connect")
                            showForget: panel.connectivityMode === "wifi" && modelData.saved
                            onClicked: {
                                if (panel.connectivityMode === "wifi")
                                    ConnectivityService.connectWifi(modelData);
                                else
                                    BluetoothService.connectDevice(modelData.path, modelData.connected, modelData.name);
                            }
                            onForgetRequested: ConnectivityService.forgetWifi(modelData.ssid)
                        }
                    }

                    Text {
                        width: parent.width
                        height: Tokens.rowHeightCompact
                        visible: panel.connectivityMode === "wifi" ? ConnectivityService.wifiNetworks.length === 0 : BluetoothService.devices.length === 0
                        text: panel.connectivityMode === "wifi" ? (ConnectivityService.wifiListMessage.length > 0 ? ConnectivityService.wifiListMessage : "No networks found") : "No devices found"
                        color: panel.mutedTextColor
                        font.family: panel.textFamily
                        font.pixelSize: Tokens.textBody
                        font.weight: Tokens.weightBody
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }

    component DeviceRow: Rectangle {
        id: deviceRow

        property var panel
        property string iconName: ""
        property string title: ""
        property string subtitle: ""
        property string actionText: ""
        property bool active: false
        property bool showForget: false
        property bool busy: false

        signal clicked()
        signal forgetRequested()

        height: Tokens.rowHeight
        radius: Tokens.radiusRow
        color: active ? panel.panelActiveFillColor : deviceMouse.pressed ? panel.panelBackgroundAltColor : deviceMouse.containsMouse ? panel.panelMutedCardColor : panel.panelCardColor
        border.color: active || deviceMouse.containsMouse ? panel.panelActiveBorderColor : panel.softBorderColor
        border.width: Tokens.borderThin

        Behavior on color {
            ColorAnimation {
                duration: Tokens.durFast
                easing.type: Tokens.easeStandard
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Tokens.durFast
                easing.type: Tokens.easeStandard
            }
        }

        // Declared before the row so the forget button on top of it keeps its
        // own clicks instead of them landing on the row.
        MouseArea {
            id: deviceMouse

            anchors.fill: parent
            // Disabled (not just ignored) while this row's own action is in
            // flight, so a repeat click can't queue a second request and the
            // hover/press colors stop reacting until it resolves.
            enabled: !deviceRow.busy
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: deviceRow.clicked()
        }

        Row {
            anchors.fill: parent
            anchors.margins: Tokens.padRow
            spacing: Tokens.space2

            Rectangle {
                width: Tokens.tileSmall
                height: Tokens.tileSmall
                anchors.verticalCenter: parent.verticalCenter
                radius: Tokens.radiusTile
                color: active ? panel.panelBackgroundAltColor : panel.panelMutedCardColor

                SvgIcon {
                    anchors.centerIn: parent
                    iconName: deviceRow.iconName
                    iconSize: Tokens.iconMedium
                    opacity: active ? 0.9 : 0.72
                }
            }

            Column {
                width: parent.width - Tokens.tileSmall - Tokens.space2 * 2 - deviceAction.width - (deviceRow.showForget ? deviceForget.buttonSize + Tokens.space2 : 0)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space0

                Text {
                    width: parent.width
                    text: deviceRow.title
                    color: panel.textColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightEmphasis
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: deviceRow.subtitle
                    color: panel.mutedTextColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    elide: Text.ElideRight
                }
            }

            SidePanelIconButton {
                id: deviceForget

                panel: deviceRow.panel
                visible: deviceRow.showForget
                anchors.verticalCenter: parent.verticalCenter
                buttonSize: Tokens.controlSmall
                iconName: "trash-2"
                iconSize: Tokens.iconSmall
                backgroundColor: panel.panelBackgroundAltColor
                tooltipText: "Forget network"
                onClicked: deviceRow.forgetRequested()
            }

            Text {
                id: deviceAction

                width: 70
                anchors.verticalCenter: parent.verticalCenter
                text: deviceRow.actionText
                color: active ? panel.textColor : panel.mutedTextColor
                font.family: panel.textFamily
                font.pixelSize: Tokens.textCaption
                font.weight: Tokens.weightEmphasis
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
            }
        }
    }
}
