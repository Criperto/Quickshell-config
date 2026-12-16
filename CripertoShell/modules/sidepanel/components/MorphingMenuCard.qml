import QtQuick
import CripertoShell 1.0

Rectangle {
    id: cardRoot

    required property Item panelRoot
    required property Item mainContentLayer
    property Item topSectionGroup: null

    property bool menuOpen: false
    property bool elevated: false

    property real collapsedX: 0
    property real collapsedY: 0
    property real collapsedWidth: 45
    property real collapsedHeight: 4
    property real collapsedRadius: 16

    property real expandedX: 16
    property real expandedY: 16
    property real expandedWidth: 300
    property real expandedHeight: 400
    property real expandedRadius: SidePanelConfig.effectiveCornerRadius

    property bool fadeFromZero: false
    property bool fadeOutToZeroOnClose: false
    property bool fadeMainLayer: true
    property real mainLayerOpacityOnOpen: 0
    property bool fadeTopSection: false
    property bool restoreMainLayerOnClose: true
    property bool keepVisibleWhenClosed: false
    property bool useOpacityForVisible: false
    property bool dynamicHeightSpring: false
    property bool absorbClicks: false
    property real detailMargins: 16
    property bool hasButtonContent: false
    property bool requirePageZeroForVisible: false
    property int activePage: 0
    property bool hideSurfaceWhenDetailReady: false

    property color contentTextColor: Theme.text
    property alias detailViewItem: detailView
    property alias buttonContentItem: buttonHolder
    property alias detailChildren: detailView.data
    property alias buttonChildren: buttonHolder.data

    property var onBeforeOpen: null
    property var onAfterClose: null

    readonly property bool animating: openAnim.running || closeAnim.running
    readonly property bool inputBlockingActive: menuOpen || detailView.visible
    readonly property bool _hideForExternalDetail: hideSurfaceWhenDetailReady && menuOpen && !animating && detailView.opacity >= 0.99

    Item {
        id: dummyAnimTarget
        visible: false
    }

    z: elevated ? 15 : 5
    clip: true
    x: menuOpen ? expandedX : collapsedX
    y: menuOpen ? expandedY : collapsedY
    width: menuOpen ? expandedWidth : collapsedWidth
    height: menuOpen ? expandedHeight : collapsedHeight
    radius: menuOpen ? expandedRadius : collapsedRadius
    opacity: _hideForExternalDetail ? 0 : (useOpacityForVisible ? ((elevated || animating) ? 1 : 0) : (elevated ? 1 : 0))
    visible: (useOpacityForVisible ? (opacity > 0) : (elevated || animating)) && (!requirePageZeroForVisible || activePage === 0)

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
    }
    Behavior on contentTextColor {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 200 }
    }
    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !cardRoot.fadeFromZero
        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
    }
    Behavior on height {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && cardRoot.dynamicHeightSpring && cardRoot.menuOpen && !cardRoot.animating
        SpringAnimation { spring: 3.8; damping: 0.35; epsilon: 0.25 }
    }

    function _restoreExpandedBindings() {
        cardRoot.x = Qt.binding(function() { return cardRoot.expandedX })
        cardRoot.y = Qt.binding(function() { return cardRoot.expandedY })
        cardRoot.width = Qt.binding(function() { return cardRoot.expandedWidth })
        cardRoot.height = Qt.binding(function() { return cardRoot.expandedHeight })
        cardRoot.radius = Qt.binding(function() { return cardRoot.expandedRadius })
        cardRoot.opacity = Qt.binding(function() {
            return cardRoot._hideForExternalDetail
                ? 0
                : (cardRoot.useOpacityForVisible ? ((cardRoot.elevated || cardRoot.animating) ? 1 : 0) : (cardRoot.elevated ? 1 : 0))
        })
    }

    function _restoreCollapsedBindings() {
        cardRoot.x = Qt.binding(function() { return cardRoot.menuOpen ? cardRoot.expandedX : cardRoot.collapsedX })
        cardRoot.y = Qt.binding(function() { return cardRoot.menuOpen ? cardRoot.expandedY : cardRoot.collapsedY })
        cardRoot.width = Qt.binding(function() { return cardRoot.menuOpen ? cardRoot.expandedWidth : cardRoot.collapsedWidth })
        cardRoot.height = Qt.binding(function() { return cardRoot.menuOpen ? cardRoot.expandedHeight : cardRoot.collapsedHeight })
        cardRoot.radius = Qt.binding(function() { return cardRoot.menuOpen ? cardRoot.expandedRadius : cardRoot.collapsedRadius })
    }

    function open() {
        if (menuOpen) return
        menuOpen = true
        elevated = true
        closeAnim.stop()
        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
            visible = true
            if (onBeforeOpen)
                onBeforeOpen()
            detailView.visible = true
            detailView.enabled = true
            detailView.opacity = 1
            if (fadeMainLayer && mainContentLayer)
                mainContentLayer.opacity = mainLayerOpacityOnOpen
            if (fadeTopSection && topSectionGroup)
                topSectionGroup.opacity = 0
            if (hasButtonContent)
                buttonHolder.opacity = 0
            _restoreExpandedBindings()
            return
        }
        x = collapsedX
        y = collapsedY
        width = collapsedWidth
        height = collapsedHeight
        radius = collapsedRadius
        if (fadeFromZero)
            opacity = fadeOutToZeroOnClose ? 0 : 1
        else
            opacity = Qt.binding(function() {
                return cardRoot._hideForExternalDetail
                    ? 0
                    : (cardRoot.useOpacityForVisible ? ((cardRoot.elevated || cardRoot.animating) ? 1 : 0) : (cardRoot.elevated ? 1 : 0))
            })
        visible = true
        if (onBeforeOpen)
            onBeforeOpen()
        openAnim.restart()
    }

    function _finishCloseImmediate() {
        detailView.visible = false
        detailView.enabled = false
        detailView.opacity = 0
        if (hasButtonContent)
            buttonHolder.opacity = 1
        if (fadeTopSection && topSectionGroup)
            topSectionGroup.opacity = 1
        if (restoreMainLayerOnClose && mainContentLayer)
            mainContentLayer.opacity = Qt.binding(function() { return cardRoot.panelRoot.mainContentTargetOpacity })
        if (keepVisibleWhenClosed) {
            visible = true
        } else {
            opacity = 0
            visible = false
        }
        menuOpen = false
        elevated = false
        _restoreCollapsedBindings()
        if (onAfterClose)
            onAfterClose()
    }

    function close() {
        if (!menuOpen) return
        var curX = x
        var curY = y
        var curW = width
        var curH = height
        var curR = radius
        openAnim.stop()
        menuOpen = false
        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
            closeAnim.stop()
            _finishCloseImmediate()
            return
        }
        x = curX
        y = curY
        width = curW
        height = curH
        radius = curR
        if (hideSurfaceWhenDetailReady) {
            opacity = 1
        }
        closeAnim.restart()
    }

    function snapFinishClose() {
        if (!closeAnim.running) return
        closeAnim.stop()
        _finishCloseImmediate()
    }

    Connections {
        target: GamemodeService
        function onGamemodeActiveChanged() {
            if (GamemodeService.gamemodeActive) {
                if (openAnim.running) {
                    openAnim.stop()
                    detailView.visible = true
                    detailView.enabled = true
                    detailView.opacity = 1
                    if (cardRoot.fadeMainLayer && cardRoot.mainContentLayer)
                        cardRoot.mainContentLayer.opacity = cardRoot.mainLayerOpacityOnOpen
                    if (cardRoot.fadeTopSection && cardRoot.topSectionGroup)
                        cardRoot.topSectionGroup.opacity = 0
                    if (cardRoot.hasButtonContent)
                        buttonHolder.opacity = 0
                    cardRoot._restoreExpandedBindings()
                }
                if (closeAnim.running) {
                    closeAnim.stop()
                    cardRoot._finishCloseImmediate()
                }
            }
        }
    }

    function resetState() {
        openAnim.stop()
        closeAnim.stop()
        menuOpen = false
        elevated = false
        detailView.opacity = 0
        detailView.visible = false
        detailView.enabled = false
        if (hasButtonContent)
            buttonHolder.opacity = 1
        if (keepVisibleWhenClosed) {
            visible = true
        } else {
            opacity = 0
            visible = false
        }
        _restoreCollapsedBindings()
    }

    MouseArea {
        anchors.fill: parent
        enabled: cardRoot.absorbClicks && cardRoot.inputBlockingActive
        visible: enabled
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onPressed: (mouse) => { mouse.accepted = true }
        onReleased: (mouse) => { mouse.accepted = true }
        onClicked: (mouse) => { mouse.accepted = true }
        onWheel: (wheel) => { wheel.accepted = true }
    }

    Item {
        id: buttonHolder
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: cardRoot.collapsedHeight
        z: 10
        visible: cardRoot.hasButtonContent
    }

    Item {
        id: detailView
        z: 20
        anchors.fill: parent
        anchors.margins: cardRoot.detailMargins
        opacity: 0
        visible: false
    }

    SequentialAnimation {
        id: openAnim

        ScriptAction {
            script: {
                cardRoot.visible = true
                if (cardRoot.hasButtonContent)
                    buttonHolder.opacity = 1
                detailView.visible = true
                detailView.enabled = true
                detailView.opacity = 0
            }
        }

        ParallelAnimation {
            SpringAnimation { target: cardRoot; property: "x"; to: cardRoot.expandedX; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: cardRoot; property: "y"; to: cardRoot.expandedY; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: cardRoot; property: "width"; to: cardRoot.expandedWidth; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: cardRoot; property: "height"; to: cardRoot.expandedHeight; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: cardRoot; property: "radius"; to: cardRoot.expandedRadius; spring: 5.5; damping: 0.42; epsilon: 0.25 }

            NumberAnimation {
                target: (cardRoot.fadeFromZero || cardRoot.fadeOutToZeroOnClose) ? cardRoot : dummyAnimTarget
                property: "opacity"
                to: 1
                duration: cardRoot.fadeOutToZeroOnClose ? 160 : (cardRoot.fadeFromZero ? 140 : 0)
                easing.type: Easing.OutCubic
            }

            NumberAnimation {
                target: cardRoot.fadeMainLayer ? cardRoot.mainContentLayer : dummyAnimTarget
                property: "opacity"
                to: cardRoot.mainLayerOpacityOnOpen
                duration: cardRoot.fadeMainLayer ? 140 : 0
                easing.type: Easing.OutCubic
            }

            NumberAnimation {
                target: (cardRoot.fadeTopSection && cardRoot.topSectionGroup) ? cardRoot.topSectionGroup : dummyAnimTarget
                property: "opacity"
                to: 0
                duration: (cardRoot.fadeTopSection && cardRoot.topSectionGroup) ? 140 : 0
                easing.type: Easing.OutCubic
            }

            NumberAnimation {
                target: cardRoot.hasButtonContent ? buttonHolder : dummyAnimTarget
                property: "opacity"
                to: 0
                duration: cardRoot.hasButtonContent ? 120 : 0
                easing.type: Easing.OutCubic
            }

            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: detailView
                    property: "opacity"
                    to: 1
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }

        ScriptAction {
            script: Qt.callLater(function() {
                // Restaura el binding cuando animating ya es false para evitar saltos bruscos si la altura cambió por carga asíncrona
                if (cardRoot && cardRoot.menuOpen && !cardRoot.animating)
                    cardRoot._restoreExpandedBindings()
            })
        }
    }

    SequentialAnimation {
        id: closeAnim

        ScriptAction {
            script: {
                detailView.enabled = false
                if (!cardRoot.fadeTopSection && cardRoot.topSectionGroup)
                    cardRoot.topSectionGroup.opacity = 1
            }
        }

        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: detailView
                    property: "opacity"
                    to: 0
                    duration: 80
                    easing.type: Easing.OutCubic
                }
                ScriptAction {
                    script: {
                        detailView.visible = false
                    }
                }
            }

            SpringAnimation { target: cardRoot; property: "x"; to: cardRoot.collapsedX; spring: 6.0; damping: 0.45; epsilon: 0.25 }
            SpringAnimation { target: cardRoot; property: "y"; to: cardRoot.collapsedY; spring: 6.0; damping: 0.45; epsilon: 0.25 }
            SpringAnimation { target: cardRoot; property: "width"; to: cardRoot.collapsedWidth; spring: 6.0; damping: 0.45; epsilon: 0.25 }
            SpringAnimation { target: cardRoot; property: "height"; to: cardRoot.collapsedHeight; spring: 6.0; damping: 0.45; epsilon: 0.25 }
            SpringAnimation { target: cardRoot; property: "radius"; to: cardRoot.collapsedRadius; spring: 6.0; damping: 0.45; epsilon: 0.25 }

            NumberAnimation {
                target: cardRoot.fadeOutToZeroOnClose ? cardRoot : dummyAnimTarget
                property: "opacity"
                to: 0
                duration: cardRoot.fadeOutToZeroOnClose ? 180 : 0
                easing.type: Easing.OutCubic
            }

            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation {
                    target: (cardRoot.fadeTopSection && cardRoot.topSectionGroup) ? cardRoot.topSectionGroup : dummyAnimTarget
                    property: "opacity"
                    to: 1
                    duration: (cardRoot.fadeTopSection && cardRoot.topSectionGroup) ? 180 : 0
                    easing.type: Easing.OutCubic
                }
            }

            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation {
                    target: cardRoot.restoreMainLayerOnClose ? cardRoot.mainContentLayer : dummyAnimTarget
                    property: "opacity"
                    to: 1
                    duration: cardRoot.restoreMainLayerOnClose ? 180 : 0
                    easing.type: Easing.OutCubic
                }
            }

            SequentialAnimation {
                PauseAnimation { duration: 60 }
                NumberAnimation {
                    target: cardRoot.hasButtonContent ? buttonHolder : dummyAnimTarget
                    property: "opacity"
                    to: 1
                    duration: cardRoot.hasButtonContent ? 140 : 0
                    easing.type: Easing.OutCubic
                }
            }
        }

        ScriptAction {
            script: {
                detailView.visible = false
                detailView.enabled = false
                if (cardRoot.keepVisibleWhenClosed) {
                    cardRoot.visible = true
                } else {
                    cardRoot.visible = false
                    cardRoot.opacity = 0
                }
                if (cardRoot.hasButtonContent)
                    buttonHolder.opacity = 1
                if (cardRoot.fadeTopSection && cardRoot.topSectionGroup)
                    cardRoot.topSectionGroup.opacity = 1
                if (cardRoot.restoreMainLayerOnClose)
                    cardRoot.mainContentLayer.opacity = Qt.binding(function() { return cardRoot.panelRoot.mainContentTargetOpacity })
                cardRoot.menuOpen = false
                cardRoot.elevated = false
                cardRoot._restoreCollapsedBindings()
                if (cardRoot.onAfterClose)
                    cardRoot.onAfterClose()
            }
        }
    }
}
