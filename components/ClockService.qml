pragma Singleton

import QtQuick
import Quickshell

// The one second-aligned clock every time label binds to.
Singleton {
    id: root

    property date now: new Date()

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
        onDateChanged: root.now = clock.date
    }
}
