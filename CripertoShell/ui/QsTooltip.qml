import QtQuick
import QtQuick.Controls
import CripertoShell 1.0

// QsTooltip.qml — Unified styled tooltip using design system surface/border tokens.
ToolTip {
    id: root

    delay: 350
    topPadding: Theme.spaceXs + 2
    bottomPadding: Theme.spaceXs + 2
    leftPadding: Theme.spaceMd
    rightPadding: Theme.spaceMd

    background: Rectangle {
        radius: Theme.radiusSm
        color: Theme.surfaceCard
        border.width: 1
        border.color: Theme.borderDefault
    }

    contentItem: Text {
        text: root.text
        color: Theme.text
        wrapMode: Text.WordWrap
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
    }
}
