import QtQuick

Column {
    id: lyricsBarColumn

    property color textColor
    property color mutedTextColor
    property string textFamily

    spacing: Tokens.space0
    // Never bound - only ever touched by lyricsSwapAnim
    // below: a binding and an animation fighting over the
    // same property means the animation's first write
    // permanently severs the binding. "Hidden" is handled by
    // each Text's own `visible: text.length > 0`, not by
    // this opacity.
    opacity: 1

    // What *should* be showing right now, vs. what the Texts
    // below actually display. A `Behavior on text` looked
    // like the obvious tool for this fade, but a Behavior
    // only gets to react *after* the property it watches has
    // already changed - it can decorate the change with an
    // animation, it can't delay it. That showed up as text
    // swapping instantly with the fade playing after the
    // fact, backwards from the intended crossfade. Routing
    // the actual Text.text writes through
    // lyricsSwapAnim's ScriptAction instead means the old
    // line stays on screen, fully opaque, until the fade-out
    // finishes - only then does the content change, right as
    // it's invisible.
    property string pendingText: ""
    property string pendingTranslation: ""

    Component.onCompleted: {
        lyricsBarText.text = pendingText;
        lyricsBarTranslation.text = pendingTranslation;
    }

    onPendingTextChanged: lyricsSwapAnim.restart()

    // ~130ms round trip: quick enough that it reads as a
    // line *changing* rather than a new element entering.
    // Both lines swap together, keyed off the original
    // line's own change since that's the one guaranteed to
    // change every time the highlighted line does (unlike
    // the translation, which is often empty).
    SequentialAnimation {
        id: lyricsSwapAnim

        NumberAnimation { target: lyricsBarColumn; property: "opacity"; to: 0; duration: 65; easing.type: Tokens.easeStandard }
        ScriptAction {
            script: {
                lyricsBarText.text = lyricsBarColumn.pendingText;
                lyricsBarTranslation.text = lyricsBarColumn.pendingTranslation;
            }
        }
        NumberAnimation { target: lyricsBarColumn; property: "opacity"; to: 1; duration: 65; easing.type: Tokens.easeStandard }
    }

    Text {
        id: lyricsBarText

        width: parent.width
        visible: text.length > 0
        textFormat: Text.PlainText
        color: lyricsBarColumn.textColor
        font.family: lyricsBarColumn.textFamily
        font.weight: Tokens.weightBody
        font.pixelSize: Tokens.textCaption
        horizontalAlignment: Text.AlignLeft
        wrapMode: Text.NoWrap
        elide: Text.ElideRight
    }

    // lrclib community translations (see
    // LyricsService.parseLrc's '^' split) render as a second,
    // muted line under the original instead of a raw '^' in
    // the middle of the sentence.
    Text {
        id: lyricsBarTranslation

        width: parent.width
        visible: text.length > 0
        textFormat: Text.PlainText
        color: lyricsBarColumn.mutedTextColor
        font.family: lyricsBarColumn.textFamily
        font.weight: Tokens.weightBody
        font.pixelSize: Tokens.textCaption
        font.italic: true
        horizontalAlignment: Text.AlignLeft
        wrapMode: Text.NoWrap
        elide: Text.ElideRight
    }
}
