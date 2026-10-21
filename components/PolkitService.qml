pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Polkit

// The session's polkit authentication agent. GUI programs that ask polkit for
// privileges get no prompt at all unless some agent is registered; this is it.
// The prompt itself is PolkitPrompt, a state of the top bar.
//
// The password is checked by polkit's own setuid helper through the PAM
// service "polkit-1", which is system-auth here: the same pam_faillock that
// guards the lock screen counts these attempts too (3 failures lock the
// account for 10 minutes), so nothing here retries on its own.
Singleton {
    id: service

    // A request is on screen: a real one from polkit, or the canned one.
    readonly property bool active: demoActive || agent.isActive
    readonly property bool registered: agent.isRegistered
    readonly property string message: demoActive ? demoMessage : (flow ? flow.message : "")
    readonly property string actionId: demoActive ? "org.example.demo" : (flow ? flow.actionId : "")
    // The account whose password is asked for.
    readonly property string identityName: demoActive ? "demo"
        : (flow && flow.selectedIdentity ? flow.selectedIdentity.displayName : "")
    readonly property bool awaitingInput: demoActive ? !demoChecking && !demoDone : (flow ? flow.isResponseRequired : false)
    readonly property bool responseVisible: !demoActive && flow ? flow.responseVisible : false
    // At least one attempt of this request was rejected.
    readonly property bool failed: demoActive ? demoFailed : (flow ? flow.failed : false)
    // What PAM had to say (a faillock notice, for one), verbatim.
    readonly property string notice: !demoActive && flow ? flow.supplementaryMessage : ""
    readonly property bool noticeIsError: !demoActive && flow ? flow.supplementaryIsError : false
    readonly property bool succeeded: demoActive ? demoDone : (flow ? flow.isSuccessful : false)

    readonly property var flow: agent.flow
    readonly property string demoMessage: "Authentication is required to try this prompt"
    property bool demoActive: false
    property bool demoChecking: false
    property bool demoFailed: false
    property bool demoDone: false

    function submit(response) {
        if (demoActive) {
            if (!awaitingInput)
                return;
            demoChecking = true;
            demoResponse = response;
            demoCheckTimer.restart();
            return;
        }

        if (flow && flow.isResponseRequired)
            flow.submit(response);
    }

    function cancel() {
        if (demoActive) {
            endDemo();
            return;
        }

        if (flow)
            flow.cancelAuthenticationRequest();
    }

    // A canned request that never reaches polkit or PAM: "fail" is rejected,
    // anything else is accepted. A real request takes over from it.
    function demo() {
        if (agent.isActive)
            return;

        demoChecking = false;
        demoFailed = false;
        demoDone = false;
        demoActive = true;
    }

    function endDemo() {
        demoCheckTimer.stop();
        demoCloseTimer.stop();
        demoActive = false;
        demoChecking = false;
        demoFailed = false;
        demoDone = false;
        demoResponse = "";
    }

    property string demoResponse: ""

    PolkitAgent {
        id: agent

        onIsActiveChanged: {
            if (isActive && service.demoActive)
                service.endDemo();
        }
    }

    Timer {
        id: demoCheckTimer

        interval: 700
        onTriggered: {
            service.demoChecking = false;
            if (service.demoResponse === "fail") {
                service.demoFailed = true;
            } else {
                service.demoDone = true;
                demoCloseTimer.restart();
            }
            service.demoResponse = "";
        }
    }

    Timer {
        id: demoCloseTimer

        interval: 500
        onTriggered: service.endDemo()
    }
}
