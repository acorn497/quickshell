pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Which MPRIS client the shell's media widgets follow.
//
// A singleton rather than state on either widget because both the collapsed
// bar (MediaVinyl) and the control center's player have to resolve the *same*
// player - the selector lives in one of them and the disc in the other, and a
// panel whose two halves disagree about what is playing is worse than one that
// cannot choose at all.
//
// The choice used to be a hardcoded "prefer Spotify" inside MediaVinyl, with
// the control center's Spotify/All chip changing nothing.
//
// Usage from any file: `PlayerTargetService.player`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    id: root

    // Cycling order, and the substring each target is recognised by. The token
    // is matched against identity + desktopEntry + dbusName lowercased, so it
    // catches "SoundCloud Desktop" and org.mpris.MediaPlayer2.soundcloud_desktop
    // alike without either app having to be installed for the entry to exist.
    // "All" carries an empty token, which is what makes it the "no preference"
    // case rather than a fourth code path.
    readonly property var targets: [{
        "label": "Spotify",
        "token": "spotify"
    }, {
        "label": "SoundCloud",
        "token": "soundcloud"
    }, {
        "label": "All",
        "token": ""
    }]

    property string mode: "Spotify"

    readonly property int modeIndex: {
        for (let i = 0; i < targets.length; i++) {
            if (targets[i].label === mode)
                return i;

        }
        return 0;
    }

    readonly property string token: targets[modeIndex].token

    function cycle() {
        mode = targets[(modeIndex + 1) % targets.length].label;
    }

    function identifierOf(player) {
        return ((player.identity || "") + " " + (player.desktopEntry || "") + " " + (player.dbusName || "")).toLowerCase();
    }

    // Falls back to whatever is playing (then to whatever exists) when the
    // targeted app is not running. Deliberate: a panel that goes blank because
    // Spotify is closed is worse than one showing the browser, and the chip
    // above it still says which app it is *trying* to follow.
    readonly property var player: {
        const players = Mpris.players.values || [];
        let playing = null;
        let fallback = null;
        for (let i = 0; i < players.length; i++) {
            const candidate = players[i];
            if (token.length > 0 && identifierOf(candidate).indexOf(token) !== -1)
                return candidate;

            if (candidate.isPlaying && playing === null)
                playing = candidate;

            if (fallback === null)
                fallback = candidate;

        }
        return playing || fallback;
    }

}
