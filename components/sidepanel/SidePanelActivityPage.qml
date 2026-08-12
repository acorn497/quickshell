import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Column {
    id: activityPage

    property var panel
    property var applications: []
    property bool loading: false
    property bool actionRunning: false
    property string actionStatus: ""
    property bool statusError: false
    property int armedPid: 0
    property string armedStarttime: ""
    readonly property string managerPath: Quickshell.shellDir + "/scripts/app-activity-manager.sh"

    spacing: Tokens.space3

    function refresh() {
        if (listProcess.running)
            return;
        loading = true;
        listProcess.exec([managerPath, "list"]);
    }

    function parseApplications(rawText) {
        const parsed = [];
        const validModes = {
            "normal": true,
            "paused": true,
            "external-paused": true
        };
        const lines = rawText.trim().length > 0 ? rawText.trim().split("\n") : [];
        for (let index = 0; index < lines.length; index++) {
            const parts = lines[index].split("\t");
            if (parts.length < 8)
                continue;
            const pid = Number(parts[0]);
            const cpu = Number(parts[3]);
            const memory = Number(parts[4]);
            const niceValue = Number(parts[5]);
            const mode = parts[6];
            const starttime = parts[7];
            if (!isFinite(pid) || pid <= 1 || !isFinite(cpu) || !isFinite(memory) ||
                    !isFinite(niceValue) || !validModes[mode] || !/^\d+$/.test(starttime))
                continue;
            parsed.push({
                "pid": Math.round(pid),
                "appClass": parts[1].slice(0, 96),
                "title": parts[2].slice(0, 96),
                "cpu": Math.max(0, cpu),
                "memory": Math.max(0, Math.round(memory)),
                "nice": Math.round(niceValue),
                "mode": mode,
                "starttime": starttime
            });
        }
        parsed.sort(function(left, right) {
            if (left.mode !== "normal" && right.mode === "normal")
                return -1;
            if (left.mode === "normal" && right.mode !== "normal")
                return 1;
            return right.cpu - left.cpu;
        });
        applications = parsed;
    }

    function runAction(action, appData) {
        if (actionRunning || !appData || (action !== "pause" && action !== "resume"))
            return;
        actionRunning = true;
        statusError = false;
        actionStatus = action === "pause" ? "Pausing application safely…" : "Resuming application safely…";
        actionProcess.exec([managerPath, action, String(appData.pid), appData.starttime]);
    }

    function requestPause(appData) {
        if (!appData || actionRunning || appData.mode === "external-paused")
            return;
        if (appData.mode === "paused") {
            clearArmedPause();
            runAction("resume", appData);
            return;
        }
        if (armedPid === appData.pid && armedStarttime === appData.starttime) {
            clearArmedPause();
            runAction("pause", appData);
            return;
        }
        armedPid = appData.pid;
        armedStarttime = appData.starttime;
        statusError = false;
        actionStatus = "Press Sure? to pause " + (appData.appClass.length > 0 ? appData.appClass : "this app") + ".";
        armTimer.restart();
    }

    function clearArmedPause() {
        armedPid = 0;
        armedStarttime = "";
        armTimer.stop();
    }

    function rowActionLabel(appData) {
        if (appData.mode === "paused")
            return "Play";
        if (appData.mode === "external-paused")
            return "External";
        return armedPid === appData.pid && armedStarttime === appData.starttime ? "Sure?" : "Pause";
    }

    onVisibleChanged: {
        if (visible)
            refresh();
        else
            clearArmedPause();
    }

    Component.onCompleted: {
        if (visible)
            refresh();
    }

    Process {
        id: listProcess

        onExited: function(exitCode) {
            activityPage.loading = false;
            if (exitCode === 0) {
                activityPage.parseApplications(listStdout.text);
                if (activityPage.actionStatus.length === 0)
                    activityPage.statusError = false;
            } else {
                activityPage.statusError = true;
                const message = listStderr.text.trim();
                activityPage.actionStatus = message.length > 0 ? message : "Could not read application activity.";
            }
        }

        stdout: StdioCollector {
            id: listStdout
            waitForEnd: true
        }

        stderr: StdioCollector {
            id: listStderr
            waitForEnd: true
        }
    }

    Process {
        id: actionProcess

        onExited: function(exitCode) {
            activityPage.actionRunning = false;
            const message = (exitCode === 0 ? actionStdout.text : actionStderr.text).trim();
            activityPage.statusError = exitCode !== 0;
            activityPage.actionStatus = message.length > 0 ? message : (exitCode === 0 ? "Activity state changed." : "The activity action failed.");
            statusClearTimer.restart();
            refreshDelay.restart();
        }

        stdout: StdioCollector {
            id: actionStdout
            waitForEnd: true
        }

        stderr: StdioCollector {
            id: actionStderr
            waitForEnd: true
        }
    }

    Timer {
        id: refreshTimer

        interval: 4000
        repeat: true
        running: activityPage.visible
        onTriggered: activityPage.refresh()
    }

    Timer {
        id: refreshDelay

        interval: 260
        repeat: false
        onTriggered: activityPage.refresh()
    }

    Timer {
        id: statusClearTimer

        interval: 2600
        repeat: false
        onTriggered: {
            if (!activityPage.actionRunning) {
                activityPage.actionStatus = "";
                activityPage.statusError = false;
            }
        }
    }

    Timer {
        id: armTimer

        interval: 3000
        repeat: false
        onTriggered: {
            activityPage.armedPid = 0;
            activityPage.armedStarttime = "";
            if (!activityPage.actionRunning) {
                activityPage.actionStatus = "";
                activityPage.statusError = false;
            }
        }
    }

    SidePanelBackButton {
        id: activityBackButton

        width: Tokens.backButtonWidth
        panel: activityPage.panel
        onClicked: panel.closeLaunchPage()
    }

    SidePanelPageHeader {
        id: activityHeader

        width: parent.width
        panel: activityPage.panel
        iconName: "activity"
        showIcon: false
        title: "App Activity"
        subtitle: "Live CPU and memory · managed pause controls"
    }

    SidePanelCard {
        width: parent.width
        height: Math.max(0, parent.height - activityBackButton.height - activityHeader.height - activityPage.spacing * 2)
        panel: activityPage.panel
        clip: true

        Column {
            id: activityCardContent

            anchors.fill: parent
            anchors.margins: Tokens.padCard
            spacing: Tokens.space3

            Item {
                id: activityStatusRow

                width: parent.width
                height: Tokens.controlMedium

                Text {
                    anchors.left: parent.left
                    anchors.right: refreshButton.left
                    anchors.rightMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    text: activityPage.loading ? "Refreshing activity…" : activityPage.actionStatus.length > 0 ? activityPage.actionStatus : activityPage.applications.length + " visible app" + (activityPage.applications.length === 1 ? "" : "s")
                    textFormat: Text.PlainText
                    color: activityPage.statusError ? panel.warningColor : panel.mutedTextColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }

                SidePanelIconButton {
                    id: refreshButton

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    panel: activityPage.panel
                    buttonSize: Tokens.controlMedium
                    iconName: "rotate-ccw"
                    iconSize: Tokens.iconMedium
                    enabled: !activityPage.loading && !activityPage.actionRunning
                    opacity: enabled ? 1 : 0.45
                    tooltipText: "Refresh activity"
                    onClicked: activityPage.refresh()
                }
            }

            Rectangle {
                id: activityHintBanner

                width: parent.width
                height: Tokens.controlMedium
                radius: Tokens.radiusRow
                color: panel.panelMutedCardColor
                border.color: panel.softBorderColor
                border.width: Tokens.borderThin

                Text {
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padRow
                    anchors.rightMargin: Tokens.padRow
                    text: "Two-click Pause · Play only managed apps"
                    color: panel.mutedTextColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
            }

            Flickable {
                width: parent.width
                height: Math.max(0, parent.height - activityStatusRow.height - activityHintBanner.height - activityCardContent.spacing * 2)
                clip: true
                contentHeight: appList.height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: appList

                    width: parent.width
                    spacing: Tokens.space2

                    Repeater {
                        model: activityPage.applications

                        ActivityRow {
                            required property var modelData

                            width: appList.width
                            panel: activityPage.panel
                            appData: modelData
                            busy: activityPage.actionRunning
                            actionLabel: activityPage.rowActionLabel(modelData)
                            onActionRequested: activityPage.requestPause(modelData)
                        }
                    }

                    Text {
                        width: parent.width
                        height: activityPage.applications.length === 0 ? 120 : 0
                        visible: activityPage.applications.length === 0
                        text: activityPage.loading ? "Reading application activity…" : "No visible applications"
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

    component ActivityRow: Rectangle {
        id: activityRow

        property var panel
        property var appData
        property bool busy: false
        property string actionLabel: "Pause"

        signal actionRequested()

        // A standard row plus one extra metadata line, so it sits a step above
        // Tokens.rowHeight instead of carrying its own magic number.
        height: Tokens.rowHeight + Tokens.space4
        radius: Tokens.radiusRow
        color: appData.mode === "paused" ? panel.panelActiveFillColor : appData.mode === "external-paused" ? Qt.rgba(panel.warningColor.r, panel.warningColor.g, panel.warningColor.b, 0.12) : panel.panelMutedCardColor
        border.color: appData.mode === "paused" ? panel.panelActiveBorderColor : appData.mode === "external-paused" ? Qt.rgba(panel.warningColor.r, panel.warningColor.g, panel.warningColor.b, 0.52) : panel.softBorderColor
        border.width: Tokens.borderThin

        Row {
            anchors.fill: parent
            anchors.margins: Tokens.padRow
            spacing: Tokens.space2

            Rectangle {
                width: Tokens.tileSmall
                height: Tokens.tileSmall
                anchors.verticalCenter: parent.verticalCenter
                radius: Tokens.radiusTile
                color: activityRow.appData.mode === "normal" ? panel.panelCardColor : panel.panelBackgroundAltColor

                SvgIcon {
                    anchors.centerIn: parent
                    iconName: "activity"
                    iconSize: Tokens.iconMedium
                    opacity: 0.82
                }
            }

            Column {
                width: Math.max(70, parent.width - Tokens.tileSmall - Tokens.space2 * 2 - activityRowButton.width)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space0

                Text {
                    width: parent.width
                    text: activityRow.appData.appClass.length > 0 ? activityRow.appData.appClass : "Application"
                    textFormat: Text.PlainText
                    color: panel.textColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightEmphasis
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: activityRow.appData.title.length > 0 ? activityRow.appData.title : "PID " + activityRow.appData.pid
                    textFormat: Text.PlainText
                    color: panel.mutedTextColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: activityRow.appData.mode === "external-paused" ? "Paused outside this panel" : activityRow.appData.cpu.toFixed(1) + "% CPU · " + activityRow.appData.memory + " MiB" + (activityRow.appData.mode === "paused" ? " · paused" : "")
                    textFormat: Text.PlainText
                    color: activityRow.appData.mode === "normal" ? panel.mutedTextColor : panel.textColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    elide: Text.ElideRight
                }
            }

            ActivityButton {
                id: activityRowButton

                panel: activityRow.panel
                width: 60
                anchors.verticalCenter: parent.verticalCenter
                text: activityRow.actionLabel
                active: activityRow.appData.mode === "paused" || activityRow.actionLabel === "Sure?"
                enabled: !activityRow.busy && activityRow.appData.mode !== "external-paused"
                onClicked: activityRow.actionRequested()
            }
        }
    }

    component ActivityButton: Rectangle {
        id: activityButton

        property var panel
        property string text: ""
        property bool active: false
        signal clicked()

        height: Tokens.controlSmall
        radius: Tokens.radiusChip
        opacity: enabled ? 1 : 0.42
        color: active ? panel.panelBackgroundAltColor : buttonMouse.pressed ? panel.panelBackgroundAltColor : buttonMouse.containsMouse ? panel.panelCardColor : panel.panelMutedCardColor
        border.color: active || buttonMouse.containsMouse ? panel.panelActiveBorderColor : panel.softBorderColor
        border.width: Tokens.borderThin

        Text {
            anchors.fill: parent
            text: activityButton.text
            color: panel.textColor
            font.family: panel.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: Tokens.weightEmphasis
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        MouseArea {
            id: buttonMouse

            anchors.fill: parent
            enabled: activityButton.enabled
            hoverEnabled: true
            cursorShape: activityButton.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: activityButton.clicked()
        }
    }
}
