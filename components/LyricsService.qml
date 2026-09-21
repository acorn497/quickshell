pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Synced lyrics for the currently-playing track, via lrclib.net - Spotify
// only. lrclib matches by artist/title/duration, and Spotify's metadata is
// clean enough for that to actually hit; SoundCloud's remix/bootleg titles
// mostly won't, so scoping to the one source that works beats a feature that
// silently fails most of the time. Follows PlayerTargetService.player
// (whatever the rest of the control center's media UI is already showing),
// not a second independent "current player" - if that player isn't Spotify,
// status just reports "not-spotify" instead of chasing a different track.
//
// Fetch is a Process running scripts/lyrics-fetch.sh (curl + jq), same
// external-data shape as WeatherService, including the on-disk cache (lyrics
// for a given artist/title/album never change, so no TTL needed there).
//
// Usage from any file: `LyricsService.lines`, `.status`, `.currentIndex`.
Singleton {
    id: root

    readonly property var player: PlayerTargetService.player
    readonly property bool isSpotify: !!player && PlayerTargetService.identifierOf(player).indexOf("spotify") !== -1

    // "idle" | "loading" | "synced" | "plain" | "not-found" | "error" | "not-spotify"
    property string status: "idle"
    // [{ time: seconds, text: string, translation: string }], sorted
    // ascending. translation is "" when the line carries none. Only
    // meaningful when status === "synced".
    property var lines: []
    // Only meaningful when status === "plain" (lrclib had lyrics but no
    // line timestamps for this track).
    property string plainText: ""

    // Last artist/title/album triple actually fetched - guards against
    // refetching the same track if refresh() is reached from more than one
    // binding in the same tick (isSpotify and currentKey can both change at
    // once on an app switch).
    property string _fetchedKey: ""

    readonly property string currentKey: player ? ((player.trackArtist || "") + "␟" + (player.trackTitle || "") + "␟" + (player.trackAlbum || "")) : ""

    // Index into `lines` for the line that should be highlighted right now,
    // given the player's current position. -1 when not synced or position
    // isn't known yet. Linear scan - lines is at most a few hundred entries,
    // and this only needs to run on the ~250ms poll the Lyrics tab already
    // drives while it's open.
    readonly property int currentIndex: {
        if (status !== "synced" || !player || !player.positionSupported)
            return -1;

        const pos = player.position;
        if (!isFinite(pos) || pos < 0)
            return -1;

        let idx = -1;
        for (let i = 0; i < lines.length; i++) {
            if (lines[i].time <= pos)
                idx = i;
            else
                break;
        }
        return idx;
    }

    function refresh() {
        if (!isSpotify) {
            status = "not-spotify";
            lines = [];
            plainText = "";
            _fetchedKey = "";
            return;
        }

        if (!player || (player.trackTitle || "").length === 0) {
            status = "idle";
            lines = [];
            plainText = "";
            _fetchedKey = "";
            return;
        }

        if (currentKey === _fetchedKey)
            return;

        _fetchedKey = currentKey;
        status = "loading";
        lines = [];
        plainText = "";

        const durationSeconds = player.lengthSupported && isFinite(player.length) && player.length > 0 ? String(Math.round(player.length)) : "";
        fetchProcess.exec(["/home/hyprhyunwoo/.config/quickshell/scripts/lyrics-fetch.sh", player.trackArtist || "", player.trackTitle || "", player.trackAlbum || "", durationSeconds]);
    }

    // Minimal LRC parser: `[mm:ss.xx]text`, tolerating multiple timestamp
    // tags on one line (repeated hooks) and lines with no tag (ignored).
    // Community-submitted lrclib entries often pack a translation onto the
    // same line as `original^translation` - split that out here so it's
    // structured data by the time it reaches the UI, rather than a raw '^'
    // the caller has to know to look for.
    function parseLrc(text) {
        const tagRe = /\[(\d+):(\d+(?:\.\d+)?)\]/g;
        const result = [];
        const rawLines = text.split("\n");
        for (let li = 0; li < rawLines.length; li++) {
            const raw = rawLines[li];
            const content = raw.replace(tagRe, "").trim();
            const splitAt = content.indexOf("^");
            const original = splitAt >= 0 ? content.slice(0, splitAt).trim() : content;
            const translation = splitAt >= 0 ? content.slice(splitAt + 1).trim() : "";
            tagRe.lastIndex = 0;
            let m;
            while ((m = tagRe.exec(raw)) !== null) {
                result.push({
                    "time": parseInt(m[1], 10) * 60 + parseFloat(m[2]),
                    "text": original,
                    "translation": translation
                });
            }
        }
        result.sort((a, b) => a.time - b.time);
        return result;
    }

    onCurrentKeyChanged: refresh()
    onIsSpotifyChanged: refresh()
    Component.onCompleted: refresh()

    Process {
        id: fetchProcess

        stdout: StdioCollector {
            onStreamFinished: {
                const nlIndex = text.indexOf("\n");
                const tag = nlIndex >= 0 ? text.slice(0, nlIndex) : text;
                const body = nlIndex >= 0 ? text.slice(nlIndex + 1) : "";

                if (tag === "SYNCED") {
                    root.lines = root.parseLrc(body);
                    root.status = root.lines.length > 0 ? "synced" : "not-found";
                } else if (tag === "PLAIN") {
                    root.plainText = body.trim();
                    root.status = root.plainText.length > 0 ? "plain" : "not-found";
                } else if (tag === "NOT_FOUND") {
                    root.status = "not-found";
                } else {
                    root.status = "error";
                }
            }
        }
    }
}
