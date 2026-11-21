import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: root

    property string imgSrc: ""
    property string appIcon: ""
    property int iconSize: 24
    property int badgedBoxSize: 33
    property int badgeSize: 18
    property int badgeRadius: 5
    property int imageFillMode: Image.PreserveAspectCrop
    property bool asynchronous: true
    property bool cache: false

    readonly property bool bothPresent: root.imgSrc !== "" && root.appIcon !== ""

    Layout.preferredWidth: bothPresent ? root.badgedBoxSize : root.iconSize
    Layout.preferredHeight: bothPresent ? root.badgedBoxSize : root.iconSize
    Layout.alignment: Qt.AlignVCenter
    visible: root.imgSrc !== "" || root.appIcon !== ""

    ClippingRectangle {
        width: root.iconSize
        height: root.iconSize
        x: 0
        y: 0
        radius: 6
        color: "transparent"

        Image {
            anchors.fill: parent
            sourceSize: Qt.size(root.iconSize, root.iconSize)
            asynchronous: root.asynchronous
            cache: root.cache
            fillMode: root.imageFillMode
            smooth: true
            source: {
                var s = root.imgSrc
                if (s !== "") {
                    return s.startsWith("/") ? ("file://" + s) : s
                }
                var ic = root.appIcon
                if (!ic || ic === "") return ""
                return NotificationStore.resolveIconUrl(ic)
            }
        }
    }

    Rectangle {
        visible: root.bothPresent
        width: root.badgeSize
        height: root.badgeSize
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        radius: root.badgeRadius
        clip: true
        color: Theme.surface
        border.color: Qt.rgba(0, 0, 0, 0.35)
        border.width: 1

        Image {
            anchors.fill: parent
            anchors.margins: 1
            source: (!root.appIcon || root.appIcon === "") ? "" : NotificationStore.resolveIconUrl(root.appIcon)
            sourceSize: Qt.size(root.badgeSize, root.badgeSize)
            fillMode: Image.PreserveAspectFit
            smooth: true
        }
    }
}
