// DependencyDialog.qml — Toast no bloqueante y modal de diagnóstico de dependencias
import CripertoShell 1.0
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    property bool _linger: false
    property bool _modalAllowed: false
    readonly property bool _effectiveDialogOpen: DependencyService.dialogOpen && root._modalAllowed && !OverlayManager.isLocked
    readonly property bool _wantActive: DependencyService.bannerVisible || root._effectiveDialogOpen

    function _syncModalOwnership() {
        if (DependencyService.dialogOpen) {
            if (OverlayManager.requestOpen("dependency_dialog")) {
                if (!root._modalAllowed) root._modalAllowed = true;
            } else if (root._modalAllowed) {
                root._modalAllowed = false;
            }
        } else {
            if (root._modalAllowed) root._modalAllowed = false;
            OverlayManager.release("dependency_dialog");
        }
    }

    Connections {
        target: DependencyService
        function onDialogOpenChanged() {
            root._syncModalOwnership();
        }
    }

    Connections {
        target: OverlayManager
        function onHasSystemBlockerChanged() {
            if (DependencyService.dialogOpen && !root._modalAllowed && !OverlayManager.hasSystemBlocker) {
                root._syncModalOwnership();
            }
        }
        function onIsLockedChanged() {
            if (DependencyService.dialogOpen && !root._modalAllowed && !OverlayManager.isLocked) {
                root._syncModalOwnership();
            }
        }
    }

    on_WantActiveChanged: {
        if (_wantActive) {
            lingerTimer.stop();
            _linger = true;
        } else if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
            lingerTimer.restart();
        } else {
            lingerTimer.stop();
            _linger = false;
        }
    }

    Timer {
        id: lingerTimer
        interval: 220
        repeat: false
        onTriggered: root._linger = false
    }

    Component.onCompleted: {
        OverlayManager.register("dependency_dialog", function() {
            if (root._modalAllowed) root._modalAllowed = false;
            if (DependencyService.dialogOpen) DependencyService.dialogOpen = false;
        }, OverlayManager.tierInteractive);
        if (DependencyService.dialogOpen) {
            root._syncModalOwnership();
        }
    }

    Component.onDestruction: {
        lingerTimer.stop();
        OverlayManager.unregister("dependency_dialog");
    }

    LazyLoader {
        active: root._wantActive || root._linger

        PanelWindow {
            id: win

            readonly property ShellScreen focusedScreen: HyprlandEvents.resolveFocusedScreen()
            readonly property var targetBannerItems: (DependencyService.activeContextMissing && DependencyService.activeContextMissing.length > 0)
                ? DependencyService.activeContextMissing
                : (DependencyService.missingCore || [])
            readonly property var allMissingItems: (DependencyService.missingCore || []).concat(DependencyService.missingOptional || [])
            readonly property var bannerPkgs: DependencyService.collectUniquePkgs(targetBannerItems)
            readonly property var allMissingPkgs: DependencyService.collectUniquePkgs(allMissingItems)
            readonly property string installCmd: DependencyService.buildInstallCommand(allMissingPkgs)
            readonly property bool allOk: (DependencyService.missingCore || []).length === 0
                && (DependencyService.missingOptional || []).length === 0
                && (DependencyService.missingAssets || []).length === 0

            readonly property color surfaceBg: Theme.elevatedSurface(Theme.surface, 0.06, -0.04, GamemodeService.gamemodeActive ? 1.0 : 0.94)
            readonly property color cardBg: Theme.elevatedSurface(Theme.surface, 0.12, -0.07, GamemodeService.gamemodeActive ? 1.0 : 0.96)
            readonly property color accentReadable: Theme.readableOn(Theme.accent, win.surfaceBg, 4.5)
            readonly property color statusColor: DependencyService.hasCoreIssues ? Theme.danger : Theme.warning
            readonly property color statusReadable: Theme.readableOn(win.statusColor, win.surfaceBg, 4.5)
            readonly property color successReadable: Theme.readableOn(Theme.success, win.surfaceBg, 4.5)
            readonly property int cardRadius: Math.max(12, Math.min(20, HyprlandConfig.rounding > 0 ? HyprlandConfig.rounding : 14))

            property bool copiedFeedback: false

            Timer {
                id: copiedResetTimer
                interval: 1800
                repeat: false
                onTriggered: win.copiedFeedback = false
            }

            Component.onDestruction: {
                copiedResetTimer.stop();
            }

            screen: focusedScreen
            visible: true
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "qs-dependency-dialog"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root._effectiveDialogOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            color: root._effectiveDialogOpen
                ? (GamemodeService.gamemodeActive ? "#88000000" : "#55000000")
                : "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Region { id: emptyRegion }
            Region { id: bannerRegion; item: bannerCard }
            Region { id: modalRegion; item: rootArea }

            mask: root._effectiveDialogOpen
                ? modalRegion
                : (DependencyService.bannerVisible ? bannerRegion : emptyRegion)

            Item {
                id: rootArea
                anchors.fill: parent
                focus: root._effectiveDialogOpen

                Keys.onEscapePressed: {
                    if (DependencyService.dialogOpen) {
                        DependencyService.dialogOpen = false;
                    }
                }

                // Backdrop click closes modal mode
                MouseArea {
                    anchors.fill: parent
                    enabled: root._effectiveDialogOpen
                    visible: root._effectiveDialogOpen
                    onClicked: DependencyService.dialogOpen = false
                }

                // ─────────────────────────────────────────────────────────────
                // 1. Compact toast / banner mode (top-right, non-blocking)
                // ─────────────────────────────────────────────────────────────
                Rectangle {
                    id: bannerCard

                    readonly property real topOffset: (!BarStyleConfig.barAtBottom && !BarStyleConfig.autoHide && !BarStyleConfig.forceHidden)
                        ? (BarStyleConfig.effectiveExclusionZone + HyprlandConfig.gapsOut)
                        : HyprlandConfig.gapsOut
                    readonly property real sideOffset: HyprlandConfig.gapsOut

                    visible: !root._effectiveDialogOpen && (DependencyService.bannerVisible || opacity > 0.01)
                    opacity: (!root._effectiveDialogOpen && DependencyService.bannerVisible) ? 1.0 : 0.0

                    width: Math.min(420, Math.max(280, rootArea.width - sideOffset * 2))
                    height: bannerCol.implicitHeight + 24
                    x: Math.max(sideOffset, rootArea.width - width - sideOffset)
                    y: topOffset
                    radius: win.cardRadius
                    color: win.surfaceBg
                    border.width: 1
                    border.color: Qt.rgba(win.statusColor.r, win.statusColor.g, win.statusColor.b, 0.42)

                    Behavior on opacity {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                    }

                    Behavior on y {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.00; epsilon: 0.30 }
                    }

                    layer.enabled: win.visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect {
                        shadowEnabled: !GamemodeService.gamemodeActive
                        shadowColor: "#B0000000"
                        shadowBlur: 0.65
                        shadowVerticalOffset: 8
                        shadowHorizontalOffset: 0
                    }

                    HoverHandler {
                        onHoveredChanged: {
                            if (hovered) DependencyService.pauseBannerDismiss();
                            else DependencyService.resumeBannerDismiss();
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        z: -1
                    }

                    ColumnLayout {
                        id: bannerCol
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Image {
                                source: Theme.iconsPath + (DependencyService.hasCoreIssues ? "error.svg" : "alert.svg")
                                width: 18
                                height: 18
                                sourceSize: Qt.size(18, 18)
                                layer.enabled: win.visible
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: win.statusReadable
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: DependencyService.hasCoreIssues
                                    ? I18n.t("common.deps.banner_core_title", "Faltan dependencias críticas")
                                    : I18n.t("common.deps.banner_optional_title", "Dependencia opcional faltante")
                                color: Theme.text
                                elide: Text.ElideRight
                                font {
                                    family: Theme.fontFamilyDisplay
                                    pixelSize: Theme.fontSizeTitle
                                    bold: true
                                }
                            }

                            Rectangle {
                                width: 24
                                height: 24
                                radius: 12
                                color: bannerCloseMa.containsMouse
                                    ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                                    : "transparent"

                                Image {
                                    anchors.centerIn: parent
                                    source: Theme.iconsPath + "close.svg"
                                    width: 13
                                    height: 13
                                    sourceSize: Qt.size(13, 13)
                                    layer.enabled: win.visible
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: Theme.muted
                                    }
                                }

                                MouseArea {
                                    id: bannerCloseMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: DependencyService.dismissBanner()
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            color: Theme.muted
                            font {
                                family: Theme.fontFamily
                                pixelSize: Theme.fontSizeBodySecondary
                            }
                            text: {
                                var items = win.targetBannerItems || [];
                                if (items.length === 0) {
                                    return I18n.t("common.deps.banner_core_subtitle", "Faltan paquetes necesarios para el funcionamiento del shell.");
                                }
                                var parts = [];
                                var limit = Math.min(items.length, 3);
                                for (var i = 0; i < limit; i++) {
                                    var it = items[i];
                                    if (!it) continue;
                                    var label = (it.pkg || it.bin || "");
                                    if (it.feature && it.feature !== "") {
                                        label += " (" + it.feature + ")";
                                    }
                                    parts.push(label);
                                }
                                if (items.length > limit) {
                                    parts.push("+" + (items.length - limit));
                                }
                                return I18n.t("common.deps.pkg_label", "Paquete") + ": " + parts.join(" · ");
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Item { Layout.fillWidth: true }

                            Rectangle {
                                visible: win.bannerPkgs.length > 0 || !DependencyService.qsHelperAvailable
                                height: 28
                                radius: 8
                                implicitWidth: bannerRepairRow.implicitWidth + 20
                                color: bannerRepairMa.pressed
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.42)
                                    : (bannerRepairMa.containsMouse
                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30)
                                        : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20))

                                RowLayout {
                                    id: bannerRepairRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Image {
                                        source: Theme.iconsPath + "terminal.svg"
                                        width: 14
                                        height: 14
                                        sourceSize: Qt.size(14, 14)
                                        layer.enabled: win.visible
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: win.accentReadable
                                        }
                                    }

                                    Text {
                                        text: I18n.t("common.deps.repair_terminal", "Reparar en terminal")
                                        color: win.accentReadable
                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeBodySecondary
                                            bold: true
                                        }
                                    }
                                }

                                MouseArea {
                                    id: bannerRepairMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: DependencyService.openRepairTerminal(win.bannerPkgs, !DependencyService.qsHelperAvailable)
                                }
                            }

                            Rectangle {
                                height: 28
                                radius: 8
                                implicitWidth: bannerDetailsLbl.implicitWidth + 18
                                color: bannerDetailsMa.containsMouse
                                    ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
                                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                                Text {
                                    id: bannerDetailsLbl
                                    anchors.centerIn: parent
                                    text: I18n.t("common.deps.details_repair", "Detalles / Reparar")
                                    color: Theme.text
                                    font {
                                        family: Theme.fontFamily
                                        pixelSize: Theme.fontSizeBodySecondary
                                        bold: true
                                    }
                                }

                                MouseArea {
                                    id: bannerDetailsMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: DependencyService.dialogOpen = true
                                }
                            }

                            Rectangle {
                                height: 28
                                radius: 8
                                implicitWidth: bannerDismissLbl.implicitWidth + 16
                                color: bannerDismissMa.containsMouse
                                    ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                                    : "transparent"

                                Text {
                                    id: bannerDismissLbl
                                    anchors.centerIn: parent
                                    text: I18n.t("common.deps.close", "Cerrar")
                                    color: Theme.muted
                                    font {
                                        family: Theme.fontFamily
                                        pixelSize: Theme.fontSizeBodySecondary
                                    }
                                }

                                MouseArea {
                                    id: bannerDismissMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: DependencyService.dismissBanner()
                                }
                            }
                        }
                    }
                }

                // ─────────────────────────────────────────────────────────────
                // 2. Full diagnostic modal mode
                // ─────────────────────────────────────────────────────────────
                Rectangle {
                    id: modalCard

                    visible: root._effectiveDialogOpen || opacity > 0.01
                    opacity: root._effectiveDialogOpen ? 1.0 : 0.0

                    width: Math.min(640, Math.max(320, rootArea.width * 0.90))
                    height: Math.min(660, Math.max(320, modalContentCol.implicitHeight + 170), rootArea.height * 0.86)
                    x: Math.round((rootArea.width - width) / 2)
                    y: Math.round((rootArea.height - height) / 2)
                    radius: win.cardRadius + 2
                    color: win.surfaceBg
                    border.width: 1
                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

                    Behavior on opacity {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }

                    layer.enabled: win.visible && root._effectiveDialogOpen && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect {
                        shadowEnabled: !GamemodeService.gamemodeActive
                        shadowColor: "#CC000000"
                        shadowBlur: 0.8
                        shadowVerticalOffset: 12
                        shadowHorizontalOffset: 0
                    }

                    // Absorb clicks inside modal so backdrop doesn't close
                    MouseArea {
                        anchors.fill: parent
                        z: -1
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 14

                        // Modal Header
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Image {
                                source: Theme.iconsPath + (win.allOk ? "check.svg" : (DependencyService.hasCoreIssues ? "error.svg" : "alert.svg"))
                                width: 22
                                height: 22
                                sourceSize: Qt.size(22, 22)
                                layer.enabled: win.visible
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: win.allOk ? win.successReadable : win.statusReadable
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: I18n.t("common.deps.modal_title", "Diagnóstico de dependencias")
                                color: Theme.text
                                elide: Text.ElideRight
                                font {
                                    family: Theme.fontFamilyDisplay
                                    pixelSize: Theme.fontSizeTitleLarge
                                    bold: true
                                }
                            }

                            Rectangle {
                                height: 24
                                radius: 12
                                implicitWidth: statusPillTxt.implicitWidth + 16
                                color: win.allOk
                                    ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.18)
                                    : Qt.rgba(win.statusColor.r, win.statusColor.g, win.statusColor.b, 0.20)

                                Text {
                                    id: statusPillTxt
                                    anchors.centerIn: parent
                                    color: win.allOk ? win.successReadable : win.statusReadable
                                    font {
                                        family: Theme.fontFamily
                                        pixelSize: Theme.fontSizeSmall
                                        bold: true
                                    }
                                    text: {
                                        if (win.allOk) return I18n.t("common.deps.status_ok", "Todo listo");
                                        var c = (DependencyService.missingCore || []).length;
                                        var o = (DependencyService.missingOptional || []).length;
                                        if (c > 0) return c + " " + I18n.t("common.deps.status_core_issues", "Críticas");
                                        return o + " " + I18n.t("common.deps.status_optional_issues", "Opcionales");
                                    }
                                }
                            }

                            Rectangle {
                                width: 28
                                height: 28
                                radius: 14
                                color: modalCloseMa.containsMouse
                                    ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
                                    : "transparent"

                                Image {
                                    anchors.centerIn: parent
                                    source: Theme.iconsPath + "close.svg"
                                    width: 15
                                    height: 15
                                    sourceSize: Qt.size(15, 15)
                                    layer.enabled: win.visible
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: Theme.muted
                                    }
                                }

                                MouseArea {
                                    id: modalCloseMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: DependencyService.dialogOpen = false
                                }
                            }
                        }

                        // Scrollable diagnostic body
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Flickable {
                                id: modalFlick
                                anchors.fill: parent
                                clip: true
                                contentWidth: width
                                contentHeight: modalContentCol.implicitHeight
                                boundsBehavior: Flickable.StopAtBounds

                                ColumnLayout {
                                    id: modalContentCol
                                    width: modalFlick.width - modalVbar.reservedSpace
                                    spacing: 12

                                    // No terminal warning + TTY instructions
                                    Rectangle {
                                        visible: DependencyService.detectedTerminal === ""
                                            && (win.allMissingPkgs.length > 0 || !DependencyService.qsHelperAvailable)
                                        Layout.fillWidth: true
                                        implicitHeight: noTermCol.implicitHeight + 20
                                        radius: 10
                                        color: Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.14)
                                        border.width: 1
                                        border.color: Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.35)

                                        ColumnLayout {
                                            id: noTermCol
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 4

                                            Text {
                                                Layout.fillWidth: true
                                                text: I18n.t("common.deps.no_terminal_title", "No se detectó emulador de terminal")
                                                color: Theme.readableOn(Theme.warning, win.surfaceBg, 4.5)
                                                wrapMode: Text.WordWrap
                                                font {
                                                    family: Theme.fontFamily
                                                    pixelSize: Theme.fontSizeBody
                                                    bold: true
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: I18n.t("common.deps.no_terminal_body", "No hay una terminal gráfica instalada para ejecutar la reparación automática. Abrí una TTY (Ctrl+Alt+F3), iniciá sesión y ejecutá:")
                                                color: Theme.text
                                                wrapMode: Text.WordWrap
                                                font {
                                                    family: Theme.fontFamily
                                                    pixelSize: Theme.fontSizeBodySecondary
                                                }
                                            }
                                        }
                                    }

                                    // All OK state
                                    Rectangle {
                                        visible: win.allOk
                                        Layout.fillWidth: true
                                        implicitHeight: allOkRow.implicitHeight + 24
                                        radius: 10
                                        color: Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.12)
                                        border.width: 1
                                        border.color: Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.30)

                                        RowLayout {
                                            id: allOkRow
                                            anchors.fill: parent
                                            anchors.margins: 12
                                            spacing: 10

                                            Image {
                                                source: Theme.iconsPath + "check.svg"
                                                width: 18
                                                height: 18
                                                sourceSize: Qt.size(18, 18)
                                                layer.enabled: win.visible
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: win.successReadable
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: I18n.t("common.deps.all_ok", "Todas las dependencias y recursos requeridos están instalados.")
                                                color: Theme.text
                                                wrapMode: Text.WordWrap
                                                font {
                                                    family: Theme.fontFamily
                                                    pixelSize: Theme.fontSizeBody
                                                }
                                            }
                                        }
                                    }

                                    // Tier 1 Core Section
                                    Text {
                                        visible: (DependencyService.missingCore || []).length > 0
                                        Layout.fillWidth: true
                                        text: I18n.t("common.deps.section_core", "Dependencias críticas (Tier 1)")
                                        color: Theme.readableOn(Theme.danger, win.surfaceBg, 4.5)
                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeBody
                                            bold: true
                                        }
                                    }

                                    Repeater {
                                        model: DependencyService.missingCore || []

                                        delegate: Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: coreItemRow.implicitHeight + 16
                                            radius: 10
                                            color: win.cardBg
                                            border.width: 1
                                            border.color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.30)

                                            RowLayout {
                                                id: coreItemRow
                                                anchors.fill: parent
                                                anchors.margins: 8
                                                spacing: 10

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: (modelData.bin || "") + "  →  " + (modelData.pkg || "")
                                                        color: Theme.text
                                                        elide: Text.ElideRight
                                                        font {
                                                            family: Theme.fontFamilyMonospace
                                                            pixelSize: Theme.fontSizeBody
                                                            bold: true
                                                        }
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.feature || ""
                                                        color: Theme.muted
                                                        wrapMode: Text.WordWrap
                                                        font {
                                                            family: Theme.fontFamily
                                                            pixelSize: Theme.fontSizeBodySecondary
                                                        }
                                                    }
                                                }

                                                Rectangle {
                                                    height: 22
                                                    radius: 6
                                                    implicitWidth: coreRepoTxt.implicitWidth + 12
                                                    color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.16)

                                                    Text {
                                                        id: coreRepoTxt
                                                        anchors.centerIn: parent
                                                        text: (modelData.repo || "pacman").toUpperCase()
                                                        color: Theme.readableOn(Theme.danger, win.cardBg, 4.5)
                                                        font {
                                                            family: Theme.fontFamilyMonospace
                                                            pixelSize: Theme.fontSizeSmall
                                                            bold: true
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Tier 2/3 Optional Section
                                    Text {
                                        visible: (DependencyService.missingOptional || []).length > 0
                                        Layout.fillWidth: true
                                        Layout.topMargin: 4
                                        text: I18n.t("common.deps.section_optional", "Dependencias opcionales")
                                        color: Theme.readableOn(Theme.warning, win.surfaceBg, 4.5)
                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeBody
                                            bold: true
                                        }
                                    }

                                    Repeater {
                                        model: DependencyService.missingOptional || []

                                        delegate: Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: optItemRow.implicitHeight + 16
                                            radius: 10
                                            color: win.cardBg
                                            border.width: 1
                                            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                                            RowLayout {
                                                id: optItemRow
                                                anchors.fill: parent
                                                anchors.margins: 8
                                                spacing: 10

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: (modelData.bin || "") + "  →  " + (modelData.pkg || "")
                                                        color: Theme.text
                                                        elide: Text.ElideRight
                                                        font {
                                                            family: Theme.fontFamilyMonospace
                                                            pixelSize: Theme.fontSizeBody
                                                            bold: true
                                                        }
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.feature || ""
                                                        color: Theme.muted
                                                        wrapMode: Text.WordWrap
                                                        font {
                                                            family: Theme.fontFamily
                                                            pixelSize: Theme.fontSizeBodySecondary
                                                        }
                                                    }
                                                }

                                                Rectangle {
                                                    height: 22
                                                    radius: 6
                                                    implicitWidth: optRepoTxt.implicitWidth + 12
                                                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)

                                                    Text {
                                                        id: optRepoTxt
                                                        anchors.centerIn: parent
                                                        text: (modelData.repo || "pacman").toUpperCase()
                                                        color: Theme.readableOn(Theme.accent, win.cardBg, 4.5)
                                                        font {
                                                            family: Theme.fontFamilyMonospace
                                                            pixelSize: Theme.fontSizeSmall
                                                            bold: true
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Runtime Assets Section
                                    Text {
                                        visible: (DependencyService.missingAssets || []).length > 0
                                        Layout.fillWidth: true
                                        Layout.topMargin: 4
                                        text: I18n.t("common.deps.section_assets", "Recursos y entorno")
                                        color: Theme.text
                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeBody
                                            bold: true
                                        }
                                    }

                                    Repeater {
                                        model: DependencyService.missingAssets || []

                                        delegate: Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: assetCol.implicitHeight + 16
                                            radius: 10
                                            color: win.cardBg
                                            border.width: 1
                                            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                                            ColumnLayout {
                                                id: assetCol
                                                anchors.fill: parent
                                                anchors.margins: 8
                                                spacing: 2

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: (modelData.id || "") + (modelData.feature ? (" — " + modelData.feature) : "")
                                                    color: Theme.text
                                                    wrapMode: Text.WordWrap
                                                    font {
                                                        family: Theme.fontFamily
                                                        pixelSize: Theme.fontSizeBody
                                                        bold: true
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.path || ""
                                                    color: Theme.muted
                                                    elide: Text.ElideMiddle
                                                    font {
                                                        family: Theme.fontFamilyMonospace
                                                        pixelSize: Theme.fontSizeSmall
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Environment metadata summary card
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.topMargin: 4
                                        implicitHeight: envGrid.implicitHeight + 20
                                        radius: 10
                                        color: win.cardBg
                                        border.width: 1
                                        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                                        GridLayout {
                                            id: envGrid
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            columns: 2
                                            columnSpacing: 12
                                            rowSpacing: 6

                                            Text {
                                                text: I18n.t("common.deps.env_qs_helper", "Helper nativo")
                                                color: Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: DependencyService.qsHelperAvailable
                                                    ? I18n.t("common.deps.env_qs_helper_ok", "Disponible")
                                                    : I18n.t("common.deps.env_qs_helper_missing", "No disponible (modo compatibilidad)")
                                                color: DependencyService.qsHelperAvailable ? win.successReadable : win.statusReadable
                                                elide: Text.ElideRight
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                                            }

                                            Text {
                                                text: I18n.t("common.deps.env_pkg_manager", "Gestor de paquetes")
                                                color: Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: DependencyService.pkgManager !== "" ? DependencyService.pkgManager : "pacman"
                                                color: Theme.text
                                                elide: Text.ElideRight
                                                font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeBodySecondary }
                                            }

                                            Text {
                                                text: I18n.t("common.deps.env_terminal", "Terminal detectada")
                                                color: Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: DependencyService.detectedTerminal !== ""
                                                    ? DependencyService.detectedTerminal
                                                    : I18n.t("common.deps.env_terminal_none", "Ninguna (usar TTY)")
                                                color: DependencyService.detectedTerminal !== "" ? Theme.text : win.statusReadable
                                                elide: Text.ElideRight
                                                font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeBodySecondary }
                                            }

                                            Text {
                                                text: I18n.t("common.deps.env_setup_script", "Script setup.sh")
                                                color: Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: DependencyService.setupScriptPath !== ""
                                                    ? DependencyService.setupScriptPath
                                                    : I18n.t("common.deps.env_setup_not_found", "No detectado")
                                                color: Theme.text
                                                elide: Text.ElideMiddle
                                                font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeBodySecondary }
                                            }
                                        }
                                    }
                                }
                            }

                            CustomScrollBar {
                                id: modalVbar
                                orientation: Qt.Vertical
                                flickable: modalFlick
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                            }
                        }

                        // Copyable install command box (uses Qt clipboard directly — works without wl-copy)
                        Rectangle {
                            visible: win.installCmd !== ""
                            Layout.fillWidth: true
                            implicitHeight: Math.max(cmdEdit.implicitHeight + 16, 40)
                            radius: 10
                            color: win.cardBg
                            border.width: 1
                            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 8

                                TextEdit {
                                    id: cmdEdit
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    readOnly: true
                                    selectByMouse: true
                                    wrapMode: TextEdit.WrapAnywhere
                                    text: win.installCmd
                                    color: Theme.text
                                    selectionColor: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                                    selectedTextColor: Theme.text
                                    cursorDelegate: CustomTextCursor {}
                                    font {
                                        family: Theme.fontFamilyMonospace
                                        pixelSize: Theme.fontSizeBodySecondary
                                    }
                                    Keys.onEscapePressed: DependencyService.dialogOpen = false
                                }

                                Rectangle {
                                    height: 28
                                    radius: 8
                                    implicitWidth: copyRow.implicitWidth + 16
                                    color: copyBtnMa.containsMouse
                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)
                                        : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)

                                    RowLayout {
                                        id: copyRow
                                        anchors.centerIn: parent
                                        spacing: 5

                                        Image {
                                            source: Theme.iconsPath + (win.copiedFeedback ? "check.svg" : "content-copy.svg")
                                            width: 13
                                            height: 13
                                            sourceSize: Qt.size(13, 13)
                                            layer.enabled: win.visible
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: win.copiedFeedback ? win.successReadable : win.accentReadable
                                            }
                                        }

                                        Text {
                                            text: win.copiedFeedback
                                                ? I18n.t("common.deps.copied", "Copiado")
                                                : I18n.t("common.deps.copy_command", "Copiar comando")
                                            color: win.copiedFeedback ? win.successReadable : win.accentReadable
                                            font {
                                                family: Theme.fontFamily
                                                pixelSize: Theme.fontSizeSmall
                                                bold: true
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: copyBtnMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            cmdEdit.selectAll();
                                            cmdEdit.copy();
                                            cmdEdit.deselect();
                                            win.copiedFeedback = true;
                                            copiedResetTimer.restart();
                                        }
                                    }
                                }
                            }
                        }

                        // Modal Footer Actions
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                height: 32
                                radius: 9
                                implicitWidth: recheckRow.implicitWidth + 20
                                color: recheckMa.containsMouse
                                    ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
                                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                                RowLayout {
                                    id: recheckRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Image {
                                        source: Theme.iconsPath + "refresh.svg"
                                        width: 14
                                        height: 14
                                        sourceSize: Qt.size(14, 14)
                                        layer.enabled: win.visible
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: Theme.text
                                        }
                                    }

                                    Text {
                                        text: I18n.t("common.deps.recheck", "Volver a verificar")
                                        color: Theme.text
                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeBodySecondary
                                            bold: true
                                        }
                                    }
                                }

                                MouseArea {
                                    id: recheckMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: DependencyService.recheck()
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Rectangle {
                                visible: win.allMissingPkgs.length > 0 || !DependencyService.qsHelperAvailable
                                enabled: DependencyService.detectedTerminal !== ""
                                opacity: enabled ? 1.0 : 0.45
                                height: 32
                                radius: 9
                                implicitWidth: modalRepairRow.implicitWidth + 22
                                color: modalRepairMa.pressed
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.42)
                                    : (modalRepairMa.containsMouse
                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30)
                                        : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22))

                                RowLayout {
                                    id: modalRepairRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Image {
                                        source: Theme.iconsPath + "terminal.svg"
                                        width: 15
                                        height: 15
                                        sourceSize: Qt.size(15, 15)
                                        layer.enabled: win.visible
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: win.accentReadable
                                        }
                                    }

                                    Text {
                                        text: I18n.t("common.deps.repair_terminal", "Reparar en terminal")
                                        color: win.accentReadable
                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeBody
                                            bold: true
                                        }
                                    }
                                }

                                MouseArea {
                                    id: modalRepairMa
                                    anchors.fill: parent
                                    enabled: parent.enabled
                                    hoverEnabled: true
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: DependencyService.openRepairTerminal(win.allMissingPkgs, !DependencyService.qsHelperAvailable)
                                }
                            }

                            Rectangle {
                                height: 32
                                radius: 9
                                implicitWidth: modalCloseBtnTxt.implicitWidth + 22
                                color: modalCloseBtnMa.containsMouse
                                    ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
                                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                                Text {
                                    id: modalCloseBtnTxt
                                    anchors.centerIn: parent
                                    text: I18n.t("common.deps.close", "Cerrar")
                                    color: Theme.text
                                    font {
                                        family: Theme.fontFamily
                                        pixelSize: Theme.fontSizeBody
                                        bold: true
                                    }
                                }

                                MouseArea {
                                    id: modalCloseBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        DependencyService.dialogOpen = false;
                                        DependencyService.dismissBanner();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
