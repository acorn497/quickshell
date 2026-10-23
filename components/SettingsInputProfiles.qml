import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: profilePanel

    required property var settings
    property string activeProfile: "balanced"
    property string statusText: "Restoring saved input profile…"
    property bool statusOk: true
    readonly property bool busy: profileProcess.running
    readonly property var profiles: [
        {
            "value": "balanced",
            "label": "Balanced",
            "description": "Adaptive pointer · standard scroll"
        },
        {
            "value": "precision",
            "label": "Precision",
            "description": "Slower linear pointer · natural scroll"
        },
        {
            "value": "gaming",
            "label": "Gaming",
            "description": "Faster linear pointer · standard scroll"
        }
    ]

    implicitHeight: profileContent.implicitHeight

    function profileLabel(value) {
        for (let index = 0; index < profiles.length; index++) {
            if (profiles[index].value === value)
                return profiles[index].label;
        }
        return "Unknown";
    }

    function profileDescription(value) {
        for (let index = 0; index < profiles.length; index++) {
            if (profiles[index].value === value)
                return profiles[index].description;
        }
        return "Input profile status unavailable";
    }

    function runApply(profile) {
        if (busy)
            return;
        profileProcess.requestedProfile = profile;
        statusText = "Applying " + profileLabel(profile) + "…";
        statusOk = true;
        profileProcess.exec([Quickshell.shellDir + "/scripts/input-profile-manager.sh", "apply", profile]);
    }

    function restoreSavedProfile() {
        if (busy)
            return;
        profileProcess.requestedProfile = "";
        statusText = "Restoring saved input profile…";
        statusOk = true;
        profileProcess.exec([Quickshell.shellDir + "/scripts/input-profile-manager.sh", "apply"]);
    }

    function handleProcessExit(exitCode) {
        const raw = profileStdout.text.trim();
        let response = null;
        try {
            response = JSON.parse(raw);
        } catch (error) {
        }

        if (exitCode === 0 && response && response.ok) {
            activeProfile = String(response.profile || "balanced");
            statusText = String(response.message || "Input profile applied.");
            statusOk = true;
            return;
        }

        statusText = response && response.message
            ? String(response.message)
            : "Could not apply the input profile.";
        statusOk = false;
    }

    Component.onCompleted: restoreSavedProfile()

    Process {
        id: profileProcess

        property string requestedProfile: ""
        onExited: function(exitCode) { profilePanel.handleProcessExit(exitCode); }

        stdout: StdioCollector {
            id: profileStdout
            waitForEnd: true
        }

        stderr: StdioCollector {
            waitForEnd: true
        }
    }

    Column {
        id: profileContent

        width: parent.width
        spacing: Tokens.space3

        SectionLabel {
            text: "Input Profiles"
            textColor: settings.textColor
            textFamily: settings.textFamily
        }

        SettingsCard {
            width: parent.width
            height: 132
            fillColor: settings.cardColor

            Column {
                anchors.fill: parent
                anchors.leftMargin: Tokens.settingsRowInset
                anchors.rightMargin: Tokens.settingsRowInset
                anchors.topMargin: Tokens.padPanel
                anchors.bottomMargin: Tokens.padPanel
                spacing: Tokens.space2

                Row {
                    width: parent.width
                    height: 38
                    spacing: Tokens.space2

                    Row {
                        width: parent.width - currentProfile.width - Tokens.space2
                        height: parent.height
                        spacing: Tokens.settingsIconGap

                        SvgIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: "mouse"
                            iconColor: settings.textColor
                            iconSize: Tokens.iconSmall
                            opacity: 0.74
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            // Row leftovers: icon gap + status chip + the chip gap (the chip sits outside the nested row).
                            width: parent.width - Tokens.iconSmall - Tokens.settingsIconGap
                            spacing: Tokens.space0

                            Text {
                                width: parent.width
                                text: "Pointer & Touchpad"
                                color: settings.textColor
                                font.family: settings.titleFamily
                                font.weight: Tokens.weightEmphasis
                                font.pixelSize: Tokens.textBodyLarge
                            }

                            Text {
                                width: parent.width
                                text: profilePanel.profileDescription(profilePanel.activeProfile)
                                color: settings.mutedTextColor
                                font.family: settings.textFamily
                                font.weight: Tokens.weightBody
                                font.pixelSize: Tokens.textSmall
                                elide: Text.ElideRight
                            }
                        }
                    }

                    Rectangle {
                        id: currentProfile

                        anchors.verticalCenter: parent.verticalCenter
                        width: 82
                        height: Tokens.controlSmall
                        radius: height / 2
                        color: settings.mutedCardColor

                        Text {
                            anchors.fill: parent
                            text: profilePanel.busy ? "Applying…" : profilePanel.profileLabel(profilePanel.activeProfile)
                            color: settings.textColor
                            font.family: settings.textFamily
                            font.weight: Tokens.weightEmphasis
                            font.pixelSize: Tokens.textSmall
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }
                    }
                }

                Row {
                    width: parent.width
                    height: 28
                    spacing: Tokens.space2

                    Repeater {
                        model: profilePanel.profiles

                        PillButton {
                            required property var modelData

                            width: (parent.width - Tokens.space2 * 2) / 3
                            label: modelData.label
                            selected: profilePanel.activeProfile === modelData.value
                            interactive: !profilePanel.busy
                            selectedColor: settings.activeFillColor
                            backgroundColor: settings.mutedCardColor
                            selectedTextColor: settings.textColor
                            mutedTextColor: settings.mutedTextColor
                            textFamily: settings.textFamily
                            textSize: Tokens.textSmall
                            onClicked: profilePanel.runApply(modelData.value)
                        }
                    }
                }

                Text {
                    width: parent.width
                    height: 18
                    text: profilePanel.statusText
                    color: profilePanel.statusOk ? settings.mutedTextColor : settings.warningColor
                    font.family: settings.textFamily
                    font.weight: Tokens.weightBody
                    font.pixelSize: Tokens.textSmall
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
            }
        }
    }
}
