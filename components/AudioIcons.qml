pragma Singleton

import QtQuick
import Quickshell

// What a speaker glyph means, in one place. The OSD and the control center's
// slider are the same value shown twice - a drag has both on screen at once -
// so the mapping cannot be allowed to drift between them.
Singleton {
    id: root

    // Lucide's volume set is a wave count, so the glyph carries the level the
    // same way a bar would. The silent-but-unmuted glyph is deliberately
    // distinct from volume-x: one is a level, the other is a state you have to
    // undo.
    function forLevel(level, muted) {
        if (muted)
            return "volume-x";

        const value = Math.max(0, Math.min(1, level));
        return value < 0.005 ? "volume" : value < 0.5 ? "volume-1" : "volume-2";
    }
}
