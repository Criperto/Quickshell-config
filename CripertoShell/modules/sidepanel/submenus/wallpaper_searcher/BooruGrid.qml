// BooruGrid.qml — Grid responsivo de BooruCards con scroll vertical.
//
// Estados especiales:
// • loading + posts vacíos → spinner centrado
//   • posts vacíos sin loading → empty state
// • errorMessage no vacío → banner arriba

import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects

Item {
    id: root

    property real topPadding: 4
    property real bottomPadding: 4
    property real leftPadding: 16
    property real rightPadding: 16
    property bool isResizing: false

    readonly property int cellGap: 8
    readonly property real _halfGap: cellGap / 2

    property int _stableCols: 2
    readonly property real _usableWidth: Math.max(
        100,
        width - Math.max(0, leftPadding - _halfGap) - Math.max(0, rightPadding - _halfGap) - (vbar ? vbar.reservedSpace : 0)
    )
    readonly property int cols: isResizing ? _stableCols : Math.max(2, Math.floor(_usableWidth / 220))
    readonly property real cellW: Math.floor(_usableWidth / cols)
    readonly property real cardW: Math.max(60, cellW - cellGap)
    readonly property real cellH: Math.round(cardW / 0.85) + cellGap

    Component.onCompleted: {
        _stableCols = Math.max(2, Math.floor(_usableWidth / 220))
    }

    onIsResizingChanged: {
        if (!isResizing) {
            _stableCols = Math.max(2, Math.floor(_usableWidth / 220))
        }
    }

    // Banner de error
    Rectangle {
        id: errBanner
        visible: BooruService.errorMessage !== "" && BooruService.posts.length === 0 && !BooruService.loading
        anchors {
            left: parent.left; right: parent.right; top: parent.top
            leftMargin: 12; rightMargin: 12; topMargin: root.topPadding + 12
        }
        radius: 8
        color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.18)
        border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.45)
        border.width: 1
        implicitHeight: errText.implicitHeight + 16
        Text {
            id: errText
            anchors {
                left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                leftMargin: 12; rightMargin: 12
            }
            text: BooruService.errorMessage
            color: Theme.warning
            wrapMode: Text.WordWrap
            font { pixelSize: 12; family: Theme.fontFamily }
        }
    }

    // Spinner de carga inicial
    Item {
        id: loadingContainer
        visible: BooruService.loading && BooruService.posts.length === 0
        anchors.fill: parent
        Image {
            id: loadingSpinner
            anchors.centerIn: parent
            sourceSize.width: 32; sourceSize.height: 32
            width: 32; height: 32
            source: Theme.iconsPath + "loading.svg"
            opacity: 0.55
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.muted
            }
            NumberAnimation {
                target: loadingSpinner
                property: "rotation"
                from: 0; to: 360
                duration: 900
                loops: Animation.Infinite
                running: loadingContainer.visible && (loadingContainer.Window.window ? loadingContainer.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                onStopped: loadingSpinner.rotation = 0
            }
        }
    }

    // Empty state
    ColumnLayout {
        visible: !BooruService.loading && BooruService.posts.length === 0 && BooruService.errorMessage === ""
        anchors.centerIn: parent
        spacing: 8
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: "✨"
            opacity: 0.3
            font { pixelSize: 40; family: Theme.fontFamily }
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: I18n.t("common.states.no_results", "Sin resultados")
            color: Theme.muted
            font { pixelSize: 13; family: Theme.fontFamily }
        }
    }

    // Scroll + Grid virtualizado
    GridView {
        id: gridView
        anchors.fill: parent
        leftMargin: Math.max(0, root.leftPadding - root._halfGap)
        rightMargin: Math.max(0, root.rightPadding - root._halfGap) + (vbar ? vbar.reservedSpace : 0)
        topMargin: root.topPadding
        bottomMargin: root.bottomPadding
        cellWidth: root.cellW
        cellHeight: root.cellH
        cacheBuffer: Math.max(200, Math.round(root.cellH * 2))
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 600
        maximumFlickVelocity: 8000
        visible: BooruService.posts.length > 0
        ScrollBar.vertical: CustomScrollBar {
            id: vbar
        }

        model: BooruService.posts
        delegate: Item {
            id: cardCell
            required property var modelData
            width: gridView.cellWidth
            height: gridView.cellHeight
            z: cardItem.z

            BooruCard {
                id: cardItem
                anchors.centerIn: parent
                post: cardCell.modelData
                width: root.cardW
                height: Math.min(parent.height - root.cellGap, width / ratio)
                isResizing: root.isResizing
            }
        }

        // Reset scroll al cambiar de página/búsqueda
        Connections {
            target: BooruService
            function onPostsChanged() { gridView.contentY = -gridView.topMargin }
        }
    }
}
