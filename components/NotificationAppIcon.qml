import QtQuick
import Quickshell

Item {
    id: root

    property string appIcon: ""
    property string fallbackIcon: "bell"
    property color fallbackColor: "transparent"
    property int iconSize: Tokens.iconSmall
    readonly property bool showingAppIcon: appImage.status === Image.Ready

    function resolveIcon(value) {
        const icon = value.trim();
        if (!icon)
            return "";
        if (icon.startsWith("/"))
            return "file://" + icon.split("/").map(encodeURIComponent).join("/");
        if (/^[a-z][a-z0-9+.-]*:/i.test(icon))
            return icon;
        const resolved = Quickshell.iconPath(icon, true);
        return resolved || "";
    }

    width: iconSize
    height: iconSize

    Image {
        id: appImage

        anchors.fill: parent
        source: root.resolveIcon(root.appIcon)
        sourceSize.width: root.iconSize * 2
        sourceSize.height: root.iconSize * 2
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        visible: root.showingAppIcon
    }

    SvgIcon {
        anchors.centerIn: parent
        iconName: root.fallbackIcon
        iconSize: root.iconSize
        iconColor: root.fallbackColor
        visible: !root.showingAppIcon
    }
}
