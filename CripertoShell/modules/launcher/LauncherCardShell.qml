// LauncherCardShell.qml ─── Cascarón visual compartido para AppLauncher y CustomLauncher
import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

Scope {
    id: root

    property bool _destroyed: false
    Component.onDestruction: {
        root._destroyed = true;
        idleUnloadTimer.stop();
        handoverTimer.stop();
        scrollbarCooldownTimer.stop();
        _closeAnimTimer.stop();
    }

    // Estado público del ciclo de vida
    property bool active: false
    property bool sharedHost: false
    property string activeOwnerId: ""
    property bool _windowVisible: false
    property bool _isClosing: false
    property bool _suppressSearchText: false
    property real _popScale: 0.75
    property real _popOpacity: 0.0
    property bool _scrollbarReady: false

    readonly property bool windowVisible: root._windowVisible
    readonly property bool isClosing: root._isClosing
    readonly property bool scrollbarReady: root._scrollbarReady

    // Soporte Multi-Monitor Dinámico
    property alias targetScreen: monitorTracker.targetScreen
    property alias monitorOpacity: monitorTracker.monitorOpacity
    readonly property bool hasFullscreenWindow: (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) ? true : false

    // Configuración de ventana y geometría
    property string layerNamespace: "qs-app-launcher"
    property int pillWidth: 560
    property int pillHeight: 56
    property string pillAnchor: "center"
    property int marginTop: 80
    property int marginBottom: 80
    property int bodyHeight: 0
    property bool expanded: false

    // Apariencia y contraste
    property real bgOpacity: AppService.effectiveBgOpacity
    property int compactRadius: AppService.effectiveCompactRadius
    property int expandedRadius: AppService.effectiveExpandedRadius
    property bool adaptiveHighlightContrast: AppService.adaptive_highlight_contrast
    property bool highContrastHighlight: AppService.high_contrast_highlight
    property string backdropTriggerKey: ""

    readonly property bool isBrightBackdrop: winLoader.item ? winLoader.item.isBrightBackdrop : false
    readonly property bool effectiveHighContrast: root.adaptiveHighlightContrast
        ? root.isBrightBackdrop
        : root.highContrastHighlight

    function selectionFgColor(baseColor) {
        return effectiveHighContrast ? Theme.textOn(Theme.accent) : baseColor;
    }

    // Barra de búsqueda
    property string iconSource: ""
    property string prevIconSource: ""
    property color iconColor: Theme.text
    property real iconOpacity: 0.5
    property bool iconMipmap: false
    property string placeholderText: ""
    property string prevPlaceholderText: ""
    property bool showPlaceholder: root.searchInput ? (root.searchInput.text.length === 0) : true
    property real activeOpacity: 1.0
    property real prevOpacity: 0.0
    property bool passwordMode: false
    property bool sendActive: false
    property bool loading: false
    property bool showBackButton: false
    property bool inputError: false
    property bool altHeld: false

    Behavior on iconOpacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 160 }
    }

    Behavior on activeOpacity {
        id: activeSearchAnim
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150 }
    }

    Behavior on prevOpacity {
        id: prevSearchAnim
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150 }
    }

    // Referencia al ListView hijo para resetear hover/mouseNav al migrar o reabrir
    property var resultsListItem: null

    QtObject {
        id: _fallbackSearchInput
        property string text: ""
        property int prevLength: 0
        property int cursorPosition: 0
        function forceActiveFocus() {}
    }

    // Alias y métricas expuestas a los hijos (seguras cuando LazyLoader está descargado)
    readonly property var searchInput: winLoader.item ? winLoader.item.searchInputItem : _fallbackSearchInput
    readonly property alias contextMenu: sharedContextMenu
    readonly property var windowItem: winLoader.item ? winLoader.item.windowItem : null
    readonly property var pillItem: winLoader.item ? winLoader.item.pillItem : null
    readonly property var cardItem: winLoader.item ? winLoader.item.cardItem : null
    readonly property var bodyParent: winLoader.item ? winLoader.item.bodySlotItem : null
    readonly property var overlayParent: winLoader.item ? winLoader.item.overlaySlotItem : null
    readonly property color cardColor: winLoader.item ? winLoader.item.cardColor : Theme.elevatedSurface(Theme.surface, 0.07, -0.07, root.bgOpacity)
    readonly property bool cardHeightAnimating: winLoader.item ? winLoader.item.cardHeightAnimating : false
    readonly property real windowWidth: winLoader.item ? winLoader.item.windowWidth : 0
    readonly property real windowHeight: winLoader.item ? winLoader.item.windowHeight : 0
    readonly property real pillX: winLoader.item ? winLoader.item.pillX : 0
    readonly property real pillY: winLoader.item ? winLoader.item.pillY : 0
    readonly property real cardHeight: winLoader.item ? winLoader.item.cardHeight : 0

    // Señales hacia el controlador activo (AppLauncher / CustomLauncher)
    signal closed()
    signal handoverFadeOut(string outgoingOwnerId)
    signal handoverAborted(string ownerId)
    signal handoverCleanup(string outgoingOwnerId)
    signal searchTextChanged(string text)
    signal returnPressed()
    signal escapePressed()
    signal upPressed()
    signal downPressed()
    signal leftPressed(var event)
    signal rightPressed(var event)
    signal tabPressed(var event)
    signal backtabPressed(var event)
    signal keyPressed(var event)
    signal sendClicked()
    signal pageUpPressed()
    signal pageDownPressed()
    signal homePressed()
    signal endPressed()
    signal shiftReturnPressed()
    signal altNumberPressed(int slot)
    signal backPressed(bool fromEmptyBackspace)

    onHasFullscreenWindowChanged: {
        if (root._windowVisible && root.searchInput) {
            root.searchInput.forceActiveFocus();
        }
    }

    function resolveFocusedScreen(): ShellScreen {
        return monitorTracker.resolveFocusedScreen();
    }

    function isDifferentMonitor(focused: ShellScreen): bool {
        return monitorTracker.isDifferentMonitor(focused);
    }

    function migrateToMonitor(screen: ShellScreen) {
        monitorTracker.migrateToMonitor(screen);
    }

    function restartScrollbarCooldown() {
        root._scrollbarReady = false;
        scrollbarCooldownTimer.restart();
    }

    function resetSearchInput() {
        root._suppressSearchText = true;
        if (root.searchInput) {
            root.searchInput.text = "";
            root.searchInput.prevLength = 0;
        }
        root._suppressSearchText = false;
    }

    function focusInput() {
        if (root.searchInput) {
            root.searchInput.forceActiveFocus();
        }
    }

    function cleanText(str, ignoreAccents) {
        if (!str) return "";
        if (ignoreAccents === false) return String(str).toLowerCase();
        return String(str).normalize("NFD")
                  .replace(/[\u0300-\u036f]/g, "")
                  .toLowerCase()
                  .replace(/[.,\/#!$%\^&\*;:{}=\-_`~()]/g, "");
    }

    function setSearchOpacityImmediate(activeVal, prevVal) {
        activeSearchAnim.enabled = false;
        root.activeOpacity = activeVal;
        activeSearchAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);

        prevSearchAnim.enabled = false;
        root.prevOpacity = prevVal;
        prevSearchAnim.enabled = Qt.binding(() => Theme.animationsEnabled && !GamemodeService.gamemodeActive);
    }

    function requestOpen(ownerId, onReadyCallback) {
        // Caso 1: Ya abierto y en el mismo dueño
        if (root.active && !root._isClosing && root.activeOwnerId === ownerId) {
            if (handoverTimer.running) {
                // Volvió al dueño actual antes de que terminara el fade-out: abortar handover
                handoverTimer.stop();
                handoverTimer.pendingOwnerId = "";
                handoverTimer.pendingCallback = null;
                root.prevIconSource = "";
                root.prevPlaceholderText = "";
                setSearchOpacityImmediate(1.0, 0.0);
                root.handoverAborted(ownerId);
            }
            if (typeof onReadyCallback === "function") onReadyCallback(root.bodyHeight, root.expanded);
            return;
        }

        // Caso 2: Ventana abierta con otro dueño -> handover fluido manteniendo el fondo abierto
        if (root.active && !root._isClosing) {
            var focused = resolveFocusedScreen();
            if (isDifferentMonitor(focused)) {
                migrateToMonitor(focused);
            }

            if (handoverTimer.running && handoverTimer.pendingOwnerId === ownerId) {
                handoverTimer.pendingCallback = onReadyCallback;
                return;
            }

            if (!handoverTimer.running) {
                root.prevIconSource = root.iconSource;
                root.prevPlaceholderText = root.placeholderText;
                setSearchOpacityImmediate(0.0, 1.0);
                root.prevOpacity = 0.0;
                handoverTimer.capturedBodyHeight = root.bodyHeight;
                handoverTimer.capturedExpanded = root.expanded;
                root.handoverFadeOut(root.activeOwnerId);
            }

            handoverTimer.pendingOwnerId = ownerId;
            handoverTimer.pendingCallback = onReadyCallback;
            handoverTimer.restart();
            return;
        }

        // Caso 3: Cerrado o cerrándose -> apertura normal (o re-apertura inmediata)
        handoverTimer.stop();
        handoverTimer.pendingOwnerId = "";
        handoverTimer.pendingCallback = null;
        handoverTimer.capturedBodyHeight = 0;
        handoverTimer.capturedExpanded = false;

        if (root.activeOwnerId !== "" && root.activeOwnerId !== ownerId) {
            var oldOwner = root.activeOwnerId;
            root.activeOwnerId = "";
            root.handoverCleanup(oldOwner);
        }

        root.resetSearchInput();
        root.loading = false;
        root.showBackButton = false;
        root.inputError = false;
        root.altHeld = false;
        root.prevIconSource = "";
        root.prevPlaceholderText = "";
        setSearchOpacityImmediate(1.0, 0.0);
        root.activeOwnerId = ownerId;

        if (typeof onReadyCallback === "function") {
            onReadyCallback(0, false);
        }
        openShell(true);
    }

    function openShell(forceReopen) {
        var focused = resolveFocusedScreen();
        if (!focused) return;
        idleUnloadTimer.stop();
        if (root.active && root._isClosing) {
            root._isClosing = false;
            _closeAnimTimer.stop();
            if (!forceReopen) {
                root._popScale = 1.0;
                root._popOpacity = 1.0;
                focusInput();
                return;
            }
        }
        targetScreen = focused;
        monitorOpacity = 1.0;
        root._isClosing = false;
        root._scrollbarReady = false;
        scrollbarCooldownTimer.restart();
        root._popScale = 0.75;
        root._popOpacity = 0.0;
        root.active = true;
        root._windowVisible = true;
        Qt.callLater(function() {
            if (root._destroyed) return;
            root._popScale = 1.0;
            root._popOpacity = 1.0;
            if (root.searchInput) root.searchInput.forceActiveFocus();
        });
        if (root.resultsListItem && typeof root.resultsListItem.resetMouseNav === "function") {
            root.resultsListItem.resetMouseNav();
        }
    }

    function closeShell() {
        if (root._isClosing || !root.active) return;
        handoverTimer.stop();
        if (handoverTimer.pendingOwnerId !== "") {
            var pending = handoverTimer.pendingOwnerId;
            handoverTimer.pendingOwnerId = "";
            handoverTimer.pendingCallback = null;
            root.handoverCleanup(pending);
        }
        root._isClosing = true;
        root._scrollbarReady = false;
        root.altHeld = false;
        scrollbarCooldownTimer.stop();
        root._popScale = 0.75;
        root._popOpacity = 0.0;
        _closeAnimTimer.restart();
    }

    function finishClose() {
        var wasActive = root.active || root._windowVisible || root._isClosing;
        var prevOwner = root.activeOwnerId;
        var pending = handoverTimer.pendingOwnerId;
        handoverTimer.stop();
        handoverTimer.pendingOwnerId = "";
        handoverTimer.pendingCallback = null;
        _closeAnimTimer.stop();
        scrollbarCooldownTimer.stop();
        root._isClosing = false;
        root.active = false;
        root._windowVisible = false;
        root._scrollbarReady = false;
        root._popScale = 0.75;
        root._popOpacity = 0.0;
        root.loading = false;
        root.showBackButton = false;
        root.inputError = false;
        root.altHeld = false;
        root.prevIconSource = "";
        root.prevPlaceholderText = "";
        setSearchOpacityImmediate(1.0, 0.0);
        monitorTracker.stopMigration();
        monitorTracker.pendingTargetScreen = null;
        monitorOpacity = 1.0;
        if (root.resultsListItem && typeof root.resultsListItem.resetMouseNav === "function") {
            root.resultsListItem.resetMouseNav();
        }
        if (sharedContextMenu.visible) {
            sharedContextMenu.close();
        }
        root.activeOwnerId = "";
        if (pending !== "" && pending !== prevOwner) {
            root.handoverCleanup(pending);
        }
        if (wasActive) {
            root.closed();
        }
        if (!root.active && !root._windowVisible) {
            idleUnloadTimer.restart();
        }
    }

    function forceHideImmediate() {
        finishClose();
    }

    Timer {
        id: handoverTimer
        interval: 150
        repeat: false
        property string pendingOwnerId: ""
        property var pendingCallback: null
        property int capturedBodyHeight: 0
        property bool capturedExpanded: false
        onTriggered: {
            var oldOwner = root.activeOwnerId;
            var nextOwner = pendingOwnerId;
            var cb = pendingCallback;
            var prevH = capturedBodyHeight;
            var prevExp = capturedExpanded;
            pendingOwnerId = "";
            pendingCallback = null;
            capturedBodyHeight = 0;
            capturedExpanded = false;

            root.activeOwnerId = "";
            if (oldOwner !== "" && oldOwner !== nextOwner) {
                root.handoverCleanup(oldOwner);
            }

            root.resetSearchInput();
            root.loading = false;
            root.showBackButton = false;
            root.inputError = false;
            root.altHeld = false;
            root.prevIconSource = "";
            root.prevPlaceholderText = "";
            root.setSearchOpacityImmediate(0.0, 0.0);
            root.restartScrollbarCooldown();

            root.activeOwnerId = nextOwner;
            if (typeof cb === "function") {
                cb(prevH, prevExp);
            }
            root.activeOpacity = 1.0;
            Qt.callLater(function() {
                if (root._destroyed) return;
                if (root.searchInput) root.searchInput.forceActiveFocus();
            });
            if (root.resultsListItem && typeof root.resultsListItem.resetMouseNav === "function") {
                root.resultsListItem.resetMouseNav();
            }
        }
    }

    LauncherMonitorTracker {
        id: monitorTracker
        active: root.active
        searchInputItem: root.searchInput
        resultsListItem: root.resultsListItem
        onHideForMigrate: root._windowVisible = false
        onShowAfterMigrate: {
            if (root.active) root._windowVisible = true;
        }
    }

    Timer {
        id: scrollbarCooldownTimer
        interval: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 350 : 0
        repeat: false
        onTriggered: {
            if (!root.cardHeightAnimating) {
                root._scrollbarReady = true;
            }
        }
    }

    Timer {
        id: _closeAnimTimer
        interval: 280
        repeat: false
        onTriggered: root.finishClose()
    }

    Timer {
        id: idleUnloadTimer
        interval: 45000
        repeat: false
    }

    LazyLoader {
        id: winLoader
        active: root.active || root._windowVisible || root._isClosing || idleUnloadTimer.running

        PanelWindow {
            id: win

            readonly property alias searchInputItem: searchInput
            readonly property alias windowItem: win
            readonly property alias pillItem: pill
            readonly property alias cardItem: card
            readonly property alias bodySlotItem: bodySlot
            readonly property alias overlaySlotItem: overlaySlot
            readonly property color cardColor: card.color
            readonly property bool cardHeightAnimating: cardHeightAnim.running
            readonly property real windowWidth: win.width
            readonly property real windowHeight: win.height
            readonly property real pillX: pill.x
            readonly property real pillY: pill.y
            readonly property real cardHeight: card.height
            readonly property bool isBrightBackdrop: backdropDetector.isBrightBackdrop

            Component.onCompleted: {
                if (root._windowVisible) {
                    searchInput.forceActiveFocus();
                }
            }

        readonly property real _effectiveWinH: win.height > 0 ? win.height : (win.screen ? win.screen.height : 0)

        screen: root.targetScreen ?? root.resolveFocusedScreen()
        visible: root._windowVisible
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: (root._windowVisible && !root._isClosing)
            ? (root.hasFullscreenWindow ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
            : WlrKeyboardFocus.None
        WlrLayershell.namespace: root.sharedHost
            ? (root.bgOpacity < 0.50 ? "qsf-app-launcher" : "qs-app-launcher")
            : root.layerNamespace
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        LauncherBackdropDetector {
            id: backdropDetector
            enabled: root.adaptiveHighlightContrast
            active: root._windowVisible
            targetScreen: win.screen
            pillX: pill.x
            pillY: pill.y
            pillWidth: pill.width
            pillHeight: card.height
            bgOpacity: root.bgOpacity
            cardColor: card.color
            triggerKey: root.backdropTriggerKey
        }

        onVisibleChanged: {
            if (visible) {
                searchInput.forceActiveFocus();
                Qt.callLater(function() {
                    if (typeof root === "undefined" || !root || root._destroyed || typeof searchInput === "undefined" || !searchInput) return;
                    searchInput.forceActiveFocus();
                });
            } else if (win.activeFocusItem) {
                win.activeFocusItem.focus = false;
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (sharedContextMenu.visible) {
                    sharedContextMenu.close();
                } else {
                    root.escapePressed();
                }
            }
        }

        Item {
            id: pill

            width: Math.min(root.pillWidth, Math.max(240, win.width - 16))
            height: card.height
            opacity: root.monitorOpacity * root._popOpacity
            scale: root._popScale

            anchors.horizontalCenter: parent.horizontalCenter
            y: {
                var maxY = Math.max(8, win._effectiveWinH - pill.height - 8);
                var rawY;
                if (root.pillAnchor === "top") rawY = root.marginTop;
                else if (root.pillAnchor === "bottom") rawY = win._effectiveWinH - pill.height - root.marginBottom;
                else rawY = Math.round((win._effectiveWinH - pill.height) / 2);
                return Math.max(8, Math.min(maxY, rawY));
            }

            Behavior on width {
                enabled: root._windowVisible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation {
                    spring: 10.0
                    damping: 0.65
                    mass: 1.00
                    epsilon: 0.50
                }
            }

            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation {
                    duration: 180
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.15
                }
            }

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation {
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            MouseArea {
                anchors.fill: parent
                z: -1
                onClicked: {
                    if (sharedContextMenu.visible) {
                        sharedContextMenu.close();
                    }
                }
            }

            Rectangle {
                id: card

                readonly property int verticalGap: Math.round(win._effectiveWinH / 8)
                readonly property int maxCardH: {
                    if (root.pillAnchor === "top") return Math.max(200, win._effectiveWinH - root.marginTop - 16);
                    if (root.pillAnchor === "bottom") return Math.max(200, win._effectiveWinH - root.marginBottom - 16);
                    return Math.max(200, win._effectiveWinH - 2 * verticalGap);
                }

                width: parent.width
                height: Math.min(root.pillHeight + root.bodyHeight, maxCardH)
                radius: root.expanded ? root.expandedRadius : root.compactRadius
                color: Theme.elevatedSurface(Theme.surface, 0.07, -0.07, root.bgOpacity)
                border.color: root.inputError
                    ? Theme.danger
                    : Theme.tint(Theme.text, 0.13)
                border.width: 1

                Behavior on border.color {
                    enabled: root._windowVisible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 150 }
                }

                Behavior on height {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        id: cardHeightAnim
                        spring:  10.00
                        damping: 0.65
                        mass:    1.00
                        epsilon: 1.00
                        onRunningChanged: {
                            if (!running && !scrollbarCooldownTimer.running) {
                                root._scrollbarReady = true;
                            }
                        }
                    }
                }

                Behavior on radius {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring:  10.00
                        damping: 0.65
                        mass:    1.00
                        epsilon: 1.00
                    }
                }

                Item {
                    id: searchRow
                    height: root.pillHeight
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                    }

                    Item {
                        id: backBtn
                        visible: root.showBackButton || width > 0.5
                        width: root.showBackButton ? 22 : 0
                        height: 22
                        clip: true
                        opacity: root.showBackButton ? 1.0 : 0.0
                        anchors {
                            left: parent.left
                            leftMargin: root.showBackButton ? 20 : 0
                            verticalCenter: parent.verticalCenter
                        }

                        Behavior on width {
                            enabled: root._windowVisible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }

                        Behavior on anchors.leftMargin {
                            enabled: root._windowVisible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }

                        Behavior on opacity {
                            enabled: root._windowVisible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 22
                            height: 22
                            source: Theme.iconsPath + "chevron-left.svg"
                            sourceSize: Qt.size(22, 22)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            opacity: backMa.containsPress ? 0.85 : (backMa.containsMouse ? 1.0 : 0.65)
                            layer.enabled: root._windowVisible && backBtn.visible
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 160 }
                            }
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: backMa.containsMouse ? Theme.accent : Theme.text
                            }
                        }

                        MouseArea {
                            id: backMa
                            anchors.fill: parent
                            enabled: root.showBackButton
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.backPressed(false)
                        }
                    }

                    Item {
                        id: searchIco
                        readonly property bool hasIcon: root.loading || root.iconSource !== "" || (root.prevIconSource !== "" && root.prevOpacity > 0.001)
                        anchors {
                            left: backBtn.right
                            leftMargin: hasIcon ? (root.showBackButton ? 8 : 20) : 0
                            verticalCenter: parent.verticalCenter
                        }
                        width: hasIcon ? 20 : 0
                        height: 20

                        Behavior on anchors.leftMargin {
                            enabled: root._windowVisible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }

                        Image {
                            visible: root.iconSource !== ""
                            anchors.fill: parent
                            source: root.iconSource
                            sourceSize: Qt.size(20, 20)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: root.iconMipmap
                            opacity: root.loading ? 0 : (root.iconOpacity * root.activeOpacity)
                            layer.enabled: root._windowVisible && root.iconSource !== "" && !root.loading
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: root.iconColor
                            }
                        }

                        Image {
                            visible: !root.loading && root.prevIconSource !== "" && root.prevOpacity > 0.001
                            anchors.fill: parent
                            source: root.prevIconSource
                            sourceSize: Qt.size(20, 20)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: root.iconMipmap
                            opacity: root.loading ? 0 : (root.iconOpacity * root.prevOpacity)
                            layer.enabled: root._windowVisible && !root.loading && root.prevIconSource !== "" && root.prevOpacity > 0.001
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: root.iconColor
                            }
                        }

                        Image {
                            id: loadingIco
                            visible: root.loading && root._windowVisible
                            anchors.fill: parent
                            source: Theme.iconsPath + "loading.svg"
                            sourceSize: Qt.size(20, 20)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            layer.enabled: root._windowVisible && root.loading
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.accent
                            }

                            NumberAnimation on rotation {
                                from: 0
                                to: 360
                                duration: 900
                                loops: Animation.Infinite
                                running: root.loading && root._windowVisible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                onStopped: loadingIco.rotation = 0
                            }
                        }
                    }

                    TextMetrics {
                        id: inputPrefixMetrics
                        font: searchInput.font
                        text: (root.showPlaceholder && !root.passwordMode && searchInput.text.length > 0)
                            ? searchInput.text
                            : ""
                    }

                    TextMetrics {
                        id: inputSpaceMetrics
                        font: searchInput.font
                        text: " "
                    }

                    readonly property real placeholderPrefixPadding: (root.showPlaceholder && !root.passwordMode && searchInput.text.length > 0)
                        ? Math.ceil(inputPrefixMetrics.advanceWidth) + Math.max(8, Math.ceil(inputSpaceMetrics.advanceWidth) + 3)
                        : 0

                    Text {
                        id: placeholderLabel
                        visible: root.showPlaceholder
                        leftPadding: searchRow.placeholderPrefixPadding
                        elide: Text.ElideRight
                        anchors {
                            left: searchIco.right
                            leftMargin: searchIco.hasIcon ? 13 : (root.showBackButton ? 10 : 20)
                            right: sendIco.left
                            rightMargin: 13
                            verticalCenter: parent.verticalCenter
                        }
                        Behavior on anchors.leftMargin {
                            enabled: root._windowVisible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }
                        text: root.placeholderText
                        color: Theme.muted
                        opacity: 1.0 * root.activeOpacity
                        font { pixelSize: Theme.fontSizeTitle; family: Theme.fontFamily }
                    }

                    Text {
                        visible: root.showPlaceholder && root.prevPlaceholderText !== "" && root.prevOpacity > 0.001
                        anchors {
                            left: searchIco.right
                            leftMargin: searchIco.hasIcon ? 13 : (root.showBackButton ? 10 : 20)
                            right: sendIco.left
                            rightMargin: 13
                            verticalCenter: parent.verticalCenter
                        }
                        Behavior on anchors.leftMargin {
                            enabled: root._windowVisible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }
                        text: root.prevPlaceholderText
                        color: Theme.muted
                        opacity: 1.0 * root.prevOpacity
                        font { pixelSize: Theme.fontSizeTitle; family: Theme.fontFamily }
                    }

                    TextInput {
                        id: searchInput
                        property int prevLength: 0

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    sharedContextMenu.open(parent);
                                }
                            }
                        }

                        clip: true
                        maximumLength: root.passwordMode ? 512 : 4096
                        color: Theme.text
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse: true
                        focus: true
                        anchors {
                            left: searchIco.right
                            leftMargin: searchIco.hasIcon ? 13 : (root.showBackButton ? 10 : 20)
                            right: sendIco.left
                            rightMargin: 13
                            verticalCenter: parent.verticalCenter
                        }
                        Behavior on anchors.leftMargin {
                            enabled: root._windowVisible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }
                        font { pixelSize: Theme.fontSizeTitle; family: Theme.fontFamily }
                        CustomTextCursor {}

                        opacity: (root.passwordMode ? 0 : 1) * root.activeOpacity
                        echoMode: root.passwordMode ? TextInput.Password : TextInput.Normal
                        passwordCharacter: "•"

                        onActiveFocusChanged: {
                            if (!activeFocus) {
                                root.altHeld = false;
                            }
                        }

                        onTextChanged: {
                            root.inputError = false;
                            if (!root._suppressSearchText) {
                                root.searchTextChanged(text);
                            }
                            Qt.callLater(function() {
                                if (typeof root === "undefined" || !root || root._destroyed || typeof searchInput === "undefined" || !searchInput) return;
                                searchInput.prevLength = searchInput.text.length;
                            });
                        }

                        Keys.onReturnPressed: (event) => {
                            event.accepted = true;
                            if (event.modifiers & Qt.ShiftModifier) {
                                root.shiftReturnPressed();
                            } else {
                                root.returnPressed();
                            }
                        }
                        Keys.onEnterPressed: (event) => {
                            event.accepted = true;
                            if (event.modifiers & Qt.ShiftModifier) {
                                root.shiftReturnPressed();
                            } else {
                                root.returnPressed();
                            }
                        }
                        Keys.onEscapePressed: (event) => {
                            event.accepted = true;
                            if (sharedContextMenu.visible) {
                                sharedContextMenu.close();
                            } else {
                                root.escapePressed();
                            }
                        }
                        Keys.onUpPressed: root.upPressed()
                        Keys.onDownPressed: root.downPressed()
                        Keys.onLeftPressed: (event) => {
                            if ((event.modifiers & Qt.AltModifier) && !(event.modifiers & Qt.ControlModifier)) {
                                event.accepted = false;
                                return;
                            }
                            event.accepted = false;
                            root.leftPressed(event);
                        }
                        Keys.onRightPressed: (event) => {
                            event.accepted = false;
                            root.rightPressed(event);
                        }
                        Keys.onTabPressed: (event) => {
                            event.accepted = false;
                            root.tabPressed(event);
                        }
                        Keys.onBacktabPressed: (event) => {
                            event.accepted = false;
                            root.backtabPressed(event);
                        }
                        Keys.onPressed: (event) => {
                            root.altHeld = (event.key === Qt.Key_Alt) || Boolean(event.modifiers & Qt.AltModifier);

                            var hasCtrl = Boolean(event.modifiers & Qt.ControlModifier);
                            var hasAlt = Boolean(event.modifiers & Qt.AltModifier);
                            var hasShift = Boolean(event.modifiers & Qt.ShiftModifier);
                            var hasMeta = Boolean(event.modifiers & Qt.MetaModifier);

                            if (hasAlt && !hasCtrl && !hasMeta) {
                                if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                                    root.altNumberPressed(event.key - Qt.Key_1);
                                    event.accepted = true;
                                    return;
                                }
                                if (event.key === Qt.Key_0) {
                                    root.altNumberPressed(9);
                                    event.accepted = true;
                                    return;
                                }
                                if (event.key === Qt.Key_Left) {
                                    root.backPressed(false);
                                    event.accepted = true;
                                    return;
                                }
                            }

                            if (event.key === Qt.Key_Backspace && !hasCtrl && !hasAlt && !hasShift && !hasMeta && searchInput.text === "") {
                                root.backPressed(true);
                                event.accepted = true;
                                return;
                            }

                            if (hasCtrl && !hasAlt && !hasShift && !hasMeta) {
                                if (event.key === Qt.Key_N || event.key === Qt.Key_J) {
                                    root.downPressed();
                                    event.accepted = true;
                                    return;
                                }
                                if (event.key === Qt.Key_P || event.key === Qt.Key_K) {
                                    root.upPressed();
                                    event.accepted = true;
                                    return;
                                }
                                if (event.key === Qt.Key_W) {
                                    var txt = searchInput.text;
                                    var cursor = searchInput.cursorPosition;
                                    if (cursor > 0) {
                                        var i = cursor - 1;
                                        while (i >= 0 && /\s/.test(txt.charAt(i))) i--;
                                        while (i >= 0 && !/\s/.test(txt.charAt(i))) i--;
                                        var startOfWord = i + 1;
                                        searchInput.text = txt.substring(0, startOfWord) + txt.substring(cursor);
                                        searchInput.cursorPosition = startOfWord;
                                    }
                                    event.accepted = true;
                                    return;
                                }
                                if (event.key === Qt.Key_U) {
                                    var txtU = searchInput.text;
                                    var cursorU = searchInput.cursorPosition;
                                    if (cursorU > 0) {
                                        searchInput.text = txtU.substring(cursorU);
                                        searchInput.cursorPosition = 0;
                                    }
                                    event.accepted = true;
                                    return;
                                }
                                if (event.key === Qt.Key_A) {
                                    searchInput.cursorPosition = 0;
                                    event.accepted = true;
                                    return;
                                }
                                if (event.key === Qt.Key_E) {
                                    searchInput.cursorPosition = searchInput.text.length;
                                    event.accepted = true;
                                    return;
                                }
                            }

                            if (!hasCtrl && !hasAlt && !hasMeta) {
                                if (event.key === Qt.Key_PageUp) {
                                    root.pageUpPressed();
                                    event.accepted = true;
                                    return;
                                }
                                if (event.key === Qt.Key_PageDown) {
                                    root.pageDownPressed();
                                    event.accepted = true;
                                    return;
                                }
                            }

                            if (root.expanded && !hasCtrl && !hasAlt && !hasShift && !hasMeta) {
                                if (event.key === Qt.Key_Home) {
                                    root.homePressed();
                                    event.accepted = true;
                                    return;
                                }
                                if (event.key === Qt.Key_End) {
                                    root.endPressed();
                                    event.accepted = true;
                                    return;
                                }
                            }

                            event.accepted = false;
                            root.keyPressed(event);
                        }
                        Keys.onReleased: (event) => {
                            if (event.key === Qt.Key_Alt || !(event.modifiers & Qt.AltModifier)) {
                                root.altHeld = false;
                            }
                        }
                    }

                    Item {
                        id: pwdDotsClip
                        visible: root.passwordMode && searchInput.text.length > 0
                        clip: true
                        opacity: root.activeOpacity
                        anchors {
                            left: searchIco.right
                            leftMargin: searchIco.hasIcon ? 13 : (root.showBackButton ? 10 : 20)
                            right: sendIco.left
                            rightMargin: 13
                            verticalCenter: parent.verticalCenter
                        }
                        Behavior on anchors.leftMargin {
                            enabled: root._windowVisible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                        }
                        height: 12

                        Row {
                            id: pwdRow
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.min(0, pwdDotsClip.width - implicitWidth)
                            spacing: 3

                            Repeater {
                                model: searchInput.text.length
                                delegate: Rectangle {
                                    id: pwdDot
                                    required property int index

                                    readonly property bool isNew:
                                        index === searchInput.text.length - 1 &&
                                        searchInput.text.length > searchInput.prevLength

                                    width: 12
                                    height: 12
                                    radius: 6
                                    color: Theme.text
                                    scale: isNew ? 0 : 1

                                    Component.onCompleted: {
                                        if (isNew) {
                                            if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) pwdDot.scale = 1;
                                            else pwdDotAnim.start();
                                        }
                                    }

                                    NumberAnimation {
                                        id: pwdDotAnim
                                        target: pwdDot
                                        property: "scale"
                                        from: 0
                                        to: 1
                                        duration: 220
                                        easing.type: Easing.OutBack
                                        easing.overshoot: 2.5
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        id: sendIco
                        width: 22
                        height: 22
                        anchors {
                            right: parent.right
                            rightMargin: 20
                            verticalCenter: parent.verticalCenter
                        }

                        Image {
                            anchors.fill: parent
                            source: Theme.iconsPath + "send.svg"
                            sourceSize: Qt.size(22, 22)
                            opacity: root.sendActive ? 1.0 : 0.30
                            layer.enabled: root._windowVisible
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 160 }
                            }
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: root.sendActive ? Theme.accent : Theme.muted
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.sendClicked()
                        }
                    }
                }

                Item {
                    id: bodySlot
                    anchors {
                        top: searchRow.bottom
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                }
            }
        }

        Item {
            id: overlaySlot
            anchors.fill: parent
        }
    }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
