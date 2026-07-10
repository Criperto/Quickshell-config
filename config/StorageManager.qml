// StorageManager.qml — Vista "Almacenamiento" para la Config App.
//
// Muestra uso de disco físico (Windows-style): agrega todas las
// particiones montadas de cada disco físico en una sola barra.
//
// Layout barra-centrado (siguiendo indicaciones del usuario):
//   [%  /mountpoint]                  [usado / total]
//   [============== barra degradada ================]
//   MODELO · SATA · SSD/HDD  (subtítulo muteado)

import "."
import ".."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: root

    Component.onCompleted: {
        StorageInfo.refresh()
        // El start/stop del polling se maneja desde ConfigApp.qml
        // (basado en activeModuleId) porque el Loader de ConfigApp no
        // destruye esta vista al cambiar entre módulos dentro de la app
        // — solo la "esconde" con opacity — entonces Component.onDestruction
        // no se dispara y el polling quedaba corriendo siempre.
    }

    property bool xdgExpanded: false

    function _smart(bytes) {
        // Base binaria (1024). Aunque la convención IEC llamaría a esto
        // "GiB"/"TiB", la convención popular (Windows, hdds) usa "GB"/"TB",
        // así que mantenemos esa etiqueta.
        var tb = 1099511627776   // 1024^4
        var gb = 1073741824      // 1024^3
        var mb = 1048576         // 1024^2
        if (bytes >= tb) return (bytes / tb).toFixed(1) + "TB"
        if (bytes >= gb) return Math.round(bytes / gb) + "GB"
        // Para <1GB mostrar en MB para no perder info en particiones
        // chicas (EFI, boot, etc.) que de otro modo aparecerían como 0GB.
        if (bytes >= mb) return Math.round(bytes / mb) + "MB"
        return Math.max(0, Math.round(bytes / 1024)) + "KB"
    }

    function _barColor(pct) {
        if (pct > 85) return Theme.warning
        return Theme.accent
    }

    component SectionDivider: RowLayout {
        required property string label
        Layout.fillWidth: true
        Layout.topMargin: 12
        Layout.bottomMargin: 6
        spacing: 8
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }
        Text {
            text: label
            color: Theme.muted
            font {
                pixelSize: 9; family: Theme.fontFamily
                capitalization: Font.AllUppercase; letterSpacing: 1.8; bold: true
            }
        }
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }
    }

    Flickable {
        id: scroll
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: size < 1.0
            contentItem: Rectangle {
                implicitWidth: 4; radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }
        }

        ColumnLayout {
            id: mainCol
            x: 10
            width: scroll.width - 22
            spacing: 0

            // ── Header: título + subtitle + botón refresh ────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 20
                spacing: 12

                ColumnLayout {
                    spacing: 4

                    Text {
                        text: I18n.t("config.storage.title")
                        color: Theme.text
                        font {
                            pixelSize: 22; bold: true
                            family: Theme.fontFamilyDisplay
                        }
                    }
                    Text {
                        text: I18n.t("config.storage.subtitle")
                        color: Theme.muted
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    id: refreshBtn
                    width: 34; height: 34; radius: 10
                    color: refreshHover.containsMouse
                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        : "transparent"
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1
                    Behavior on color {
                        enabled: !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 120 }
                    }

                    HoverHandler { id: refreshHover }

                    Image {
                        id: refreshIcon
                        anchors.centerIn: parent
                        width: 16; height: 16
                        source: Theme.iconsPath + "refresh.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: refreshHover.containsMouse ? Theme.accent : Theme.muted
                        }
                        Behavior on rotation {
                            enabled: !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 500; easing.type: Easing.OutCubic }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            StorageInfo.refresh()
                            if (!GamemodeService.gamemodeActive) {
                                refreshIcon.rotation += 360
                            }
                        }
                    }
                }
            }

            // ── SectionDivider "DISCO PRINCIPAL" ──────────────────────────
            SectionDivider {
                label: I18n.t("config.storage.main_disk")
                visible: StorageInfo.rootDisk !== null
            }

            // ── Loading state ────────────────────────────────────────────
            Text {
                visible: StorageInfo.rootDisk === null
                text: I18n.t("config.storage.gathering")
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily }
                Layout.topMargin: 20
                Layout.alignment: Qt.AlignHCenter
            }

            // ── Disco principal ──────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 20
                spacing: 4
                visible: StorageInfo.rootDisk !== null

                // Fila encima de la barra: % + mountpoint (izq) | usado/total (der)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: StorageInfo.rootDisk ? StorageInfo.rootDisk.usePercent + "%" : ""
                        color: root._barColor(
                            StorageInfo.rootDisk ? StorageInfo.rootDisk.usePercent : 0)
                        font {
                            pixelSize: 13; bold: true
                            family: Theme.fontFamily
                        }
                    }
                    Text {
                        text: StorageInfo.rootDisk ? "  " + StorageInfo.rootDisk.mountpoint : ""
                        color: Theme.muted
                        font { pixelSize: 12; family: Theme.fontFamily }
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: StorageInfo.rootDisk
                            ? (root._smart(StorageInfo.rootDisk.usedBytes)
                               + " / "
                               + root._smart(StorageInfo.rootDisk.totalBytes))
                            : ""
                        color: Theme.text
                        font {
                            pixelSize: 11; bold: true
                            family: Theme.fontFamily
                        }
                    }
                }

                // Barra con degradado
                Rectangle {
                    id: rootBarTrack
                    Layout.fillWidth: true
                    Layout.preferredHeight: 12
                    radius: 6
                    color: Qt.hsva(
                        Theme.muted.hsvHue,
                        Theme.muted.hsvSaturation,
                        Theme.muted.hsvValue,
                        0.16)

                    Rectangle {
                        id: rootBarFill
                        height: parent.height
                        radius: 6
                        width: parent.width
                            * (StorageInfo.rootDisk
                                ? Math.min(1, StorageInfo.rootDisk.usePercent / 100)
                                : 0)

                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop {
                                position: 0.0
                                color: Qt.hsva(
                                    Theme.color1.hsvHue,
                                    Theme.color1.hsvSaturation,
                                    Theme.color1.hsvValue,
                                    0.95)
                            }
                            GradientStop {
                                position: 1.0
                                color: Qt.hsva(
                                    Theme.color2.hsvHue,
                                    Theme.color2.hsvSaturation,
                                    Theme.color2.hsvValue,
                                    0.85)
                            }
                        }

                        Behavior on width {
                            enabled: !GamemodeService.gamemodeActive
                            NumberAnimation {
                                duration: 450
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                // Subtítulo: modelo · transport · SSD/HDD
                Text {
                    Layout.fillWidth: true
                    text: {
                        var r = StorageInfo.rootDisk
                        if (!r) return ""
                        var parts = []
                        if (r.model !== "") parts.push(r.model)
                        if (r.transport !== "") parts.push(r.transport.toUpperCase())
                        parts.push(r.isSSD ? "SSD" : "HDD")
                        return parts.join(" · ")
                    }
                    color: Theme.muted
                    opacity: 0.7
                    font { pixelSize: 9; family: Theme.fontFamily }
                }
            }

            // ── SectionDivider "DISCOS SECUNDARIOS" ──────────────────────
            SectionDivider {
                label: I18n.t("config.storage.secondary_disks")
                visible: StorageInfo.secondaryDisks.length > 0
            }

            // ── Empty state ──────────────────────────────────────────────
            Text {
                visible: StorageInfo.rootDisk !== null
                    && StorageInfo.secondaryDisks.length === 0
                text: I18n.t("config.storage.no_secondary")
                color: Theme.muted
                opacity: 0.55
                font { pixelSize: 11; family: Theme.fontFamily }
                Layout.topMargin: 16
                Layout.alignment: Qt.AlignHCenter
            }

            // ── Repeater: discos secundarios ─────────────────────────────
            Repeater {
                model: StorageInfo.secondaryDisks
                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.bottomMargin: 16
                    spacing: 4

                    // Fila encima de la barra: % + mountpoint (izq) | usado/total (der)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: modelData.usePercent + "%"
                            color: root._barColor(modelData.usePercent)
                            font {
                                pixelSize: 12; bold: true
                                family: Theme.fontFamily
                            }
                        }
                        Text {
                            text: "  " + modelData.mountpoint
                            color: Theme.muted
                            font { pixelSize: 11; family: Theme.fontFamily }
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: root._smart(modelData.usedBytes)
                                + " / "
                                + root._smart(modelData.totalBytes)
                            color: Theme.text
                            font {
                                pixelSize: 10; bold: true
                                family: Theme.fontFamily
                            }
                        }
                    }

                    // Barra con degradado (más fina)
                    Rectangle {
                        id: secBarTrack
                        Layout.fillWidth: true
                        Layout.preferredHeight: 8
                        radius: 4
                        color: Qt.hsva(
                            Theme.muted.hsvHue,
                            Theme.muted.hsvSaturation,
                            Theme.muted.hsvValue,
                            0.16)

                        Rectangle {
                            id: secBarFill
                            height: parent.height
                            radius: 4
                            width: parent.width
                                * Math.min(1, modelData.usePercent / 100)

                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop {
                                    position: 0.0
                                    color: Qt.hsva(
                                        Theme.color1.hsvHue,
                                        Theme.color1.hsvSaturation,
                                        Theme.color1.hsvValue,
                                        0.95)
                                }
                                GradientStop {
                                    position: 1.0
                                    color: Qt.hsva(
                                        Theme.color2.hsvHue,
                                        Theme.color2.hsvSaturation,
                                        Theme.color2.hsvValue,
                                        0.85)
                                }
                            }

                            Behavior on width {
                                enabled: !GamemodeService.gamemodeActive
                                NumberAnimation {
                                    duration: 450
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }

                    // Subtítulo: modelo · transport · SSD/HDD
                    Text {
                        Layout.fillWidth: true
                        text: {
                            var parts = []
                            if (modelData.model !== "")
                                parts.push(modelData.model)
                            if (modelData.transport !== "")
                                parts.push(modelData.transport.toUpperCase())
                            parts.push(modelData.isSSD ? "SSD" : "HDD")
                            return parts.join(" · ")
                        }
                        color: Theme.muted
                        opacity: 0.7
                        font { pixelSize: 9; family: Theme.fontFamily }
                    }
                }
            }

            // ── SectionDivider "DISCOS EXTRAÍBLES" ───────────────────────
            SectionDivider {
                // Visible solo cuando tenemos datos Y hay discos para mostrar.
                // Mientras carga (loading) o cuando está vacío sin haber
                // terminado de cargar, no mostramos el divider.
                label: I18n.t("config.storage.removable_disks")
                visible: !StorageInfo._removableLoading
                    && StorageInfo.removableDisks.length > 0
            }

            // ── Loading state (spinner + texto) ────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 12
                Layout.bottomMargin: 12
                spacing: 6
                Layout.alignment: Qt.AlignHCenter
                visible: StorageInfo._removableLoading

                Image {
                    id: removableLoadingIcon
                    Layout.alignment: Qt.AlignHCenter
                    width: 18; height: 18
                    source: Theme.iconsPath + "refresh.svg"
                    sourceSize: Qt.size(18, 18)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.muted
                    }

                    // Rotación continua mientras está cargando
                    NumberAnimation on rotation {
                        from: 0; to: 360
                        loops: Animation.Infinite
                        running: StorageInfo._removableLoading
                            && !GamemodeService.gamemodeActive
                        duration: 1200
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: I18n.t("config.storage.scanning_removable")
                    color: Theme.muted
                    opacity: 0.65
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            // ── Empty state (post-load) ───────────────────────────────────
            Text {
                visible: !StorageInfo._removableLoading
                    && StorageInfo.removableDisks.length === 0
                text: I18n.t("config.storage.no_removable")
                color: Theme.muted
                opacity: 0.55
                font { pixelSize: 11; family: Theme.fontFamily }
                Layout.topMargin: 8
                Layout.bottomMargin: 8
                Layout.alignment: Qt.AlignHCenter
            }

            // ── Repeater: discos extraíbles ──────────────────────────────
            Repeater {
                model: StorageInfo.removableDisks
                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.bottomMargin: 16
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: modelData.usePercent + "%"
                            color: root._barColor(modelData.usePercent)
                            font {
                                pixelSize: 12; bold: true
                                family: Theme.fontFamily
                            }
                        }
                        Text {
                            text: "  " + (modelData.mountpoint
                                ? modelData.mountpoint
                                : I18n.t("config.storage.not_mounted"))
                            color: modelData.mountpoint ? Theme.muted : Qt.hsva(
                                Theme.warning.hsvHue,
                                Theme.warning.hsvSaturation,
                                Theme.warning.hsvValue,
                                0.55)
                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: root._smart(modelData.usedBytes)
                                + " / "
                                + root._smart(modelData.totalBytes)
                            color: Theme.text
                            font {
                                pixelSize: 10; bold: true
                                family: Theme.fontFamily
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 6
                            color: ejectHover.containsMouse
                                ? Qt.hsva(
                                    Theme.warning.hsvHue,
                                    Theme.warning.hsvSaturation,
                                    Theme.warning.hsvValue,
                                    0.12)
                                : "transparent"
                            border.color: ejectHover.containsMouse
                                ? Qt.hsva(
                                    Theme.warning.hsvHue,
                                    Theme.warning.hsvSaturation,
                                    Theme.warning.hsvValue,
                                    0.35)
                                : "transparent"
                            border.width: 1
                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 100 }
                            }
                            Behavior on border.color {
                                enabled: !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 100 }
                            }

                            HoverHandler { id: ejectHover }

                            Image {
                                anchors.centerIn: parent
                                width: 14; height: 14
                                source: Theme.iconsPath + "eject.svg"
                                sourceSize: Qt.size(14, 14)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: ejectHover.containsMouse
                                        ? Theme.warning
                                        : Theme.muted
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: StorageInfo.ejectDevice(
                                    modelData.diskName)
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 8
                        radius: 4
                        color: Qt.hsva(
                            Theme.muted.hsvHue,
                            Theme.muted.hsvSaturation,
                            Theme.muted.hsvValue,
                            0.16)

                        Rectangle {
                            height: parent.height
                            radius: 4
                            width: parent.width
                                * Math.min(1, modelData.usePercent / 100)
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop {
                                    position: 0.0
                                    color: Qt.hsva(
                                        Theme.color1.hsvHue,
                                        Theme.color1.hsvSaturation,
                                        Theme.color1.hsvValue,
                                        0.95)
                                }
                                GradientStop {
                                    position: 1.0
                                    color: Qt.hsva(
                                        Theme.color2.hsvHue,
                                        Theme.color2.hsvSaturation,
                                        Theme.color2.hsvValue,
                                        0.85)
                                }
                            }
                            Behavior on width {
                                enabled: !GamemodeService.gamemodeActive
                                NumberAnimation {
                                    duration: 450
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: {
                            var parts = []
                            if (modelData.model !== "")
                                parts.push(modelData.model)
                            if (modelData.transport !== "")
                                parts.push(modelData.transport.toUpperCase())
                            parts.push(I18n.t("config.storage.removable_label"))
                            return parts.join(" · ")
                        }
                        color: Theme.muted
                        opacity: 0.7
                        font { pixelSize: 9; family: Theme.fontFamily }
                    }
                }
            }

            // ── SectionDivider "CARPETAS POR DEFECTO" ────────────────────
            SectionDivider {
                label: I18n.t("config.storage.default_folders")
            }

            // ── Fila expandible (header) ─────────────────────────────────
            Rectangle {
                id: xdgHeader
                Layout.fillWidth: true
                implicitHeight: 38
                radius: 10
                color: xdgHover.containsMouse
                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                    : "transparent"
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                HoverHandler { id: xdgHover }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    Image {
                        width: 16; height: 16
                        source: Theme.iconsPath + "folder.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }
                    Text {
                        text: I18n.t("config.storage.default_folders")
                        color: Theme.text
                        font {
                            pixelSize: 12; bold: true
                            family: Theme.fontFamily
                        }
                        Layout.fillWidth: true
                    }
                    Image {
                        id: xdgChevron
                        width: 14; height: 14
                        source: Theme.iconsPath + "chevron-down.svg"
                        sourceSize: Qt.size(14, 14)
                        rotation: root.xdgExpanded ? 180 : 0
                        Behavior on rotation {
                            enabled: !GamemodeService.gamemodeActive
                            NumberAnimation {
                                duration: 200
                                easing.type: Easing.OutCubic
                            }
                        }
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.muted
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.xdgExpanded = !root.xdgExpanded
                }
            }

            // ── Submenú expandible (height animada) ────────────────────
            Item {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                Layout.topMargin: 8
                clip: true
                height: root.xdgExpanded && StorageInfo.xdgDirs.length > 0
                    ? xdgSubmenu.implicitHeight
                    : 0
                visible: height > 0

                Behavior on height {
                    enabled: !GamemodeService.gamemodeActive
                    NumberAnimation {
                        duration: 250
                        easing.type: Easing.OutCubic
                    }
                }

                ColumnLayout {
                    id: xdgSubmenu
                    width: parent.width
                    spacing: 6
                    visible: root.xdgExpanded || height > 0

                Repeater {
                    model: StorageInfo.xdgDirs
                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Image {
                                width: 12; height: 12
                                source: Theme.iconsPath + modelData.icon
                                sourceSize: Qt.size(12, 12)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.muted
                                }
                            }
                            Text {
                                text: I18n.t(modelData.labelKey)
                                color: Theme.muted
                                font {
                                    pixelSize: 11
                                    family: Theme.fontFamily
                                    capitalization: Font.AllUppercase
                                    letterSpacing: 0.8
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            height: 38
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 10
                                color: Qt.hsva(
                                    Theme.surface.hsvHue,
                                    Math.min(1, Theme.surface.hsvSaturation),
                                    Math.min(1, Theme.surface.hsvValue + 0.04),
                                    1)
                                border.color: xdgInput.activeFocus
                                    ? Qt.hsva(
                                        Theme.accent.hsvHue,
                                        Theme.accent.hsvSaturation,
                                        Theme.accent.hsvValue,
                                        0.65)
                                    : Qt.hsva(
                                        Theme.text.hsvHue,
                                        Theme.text.hsvSaturation,
                                        Theme.text.hsvValue,
                                        0.12)
                                border.width: 1
                                Behavior on border.color {
                                    enabled: !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 150 }
                                }

                                TextInput {
                                    id: xdgInput
                                    anchors {
                                        fill: parent
                                        leftMargin: 10
                                        rightMargin: 10
                                    }
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.text
                                    clip: true
                                    selectionColor: Qt.hsva(
                                        Theme.accent.hsvHue,
                                        Theme.accent.hsvSaturation,
                                        Theme.accent.hsvValue,
                                        0.35)
                                    selectedTextColor: Theme.text
                                    text: modelData.path
                                    font {
                                        pixelSize: 12
                                        family: Theme.fontFamily
                                    }
                                    onEditingFinished: StorageInfo.setXdgDir(
                                        modelData.key, text)

                                    cursorDelegate: Component {
                                        Rectangle {
                                            width: 2.5; radius: 1.25
                                            color: Theme.accent
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.RightButton
                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.RightButton) {
                                                sharedContextMenu.open(parent)
                                            }
                                        }
                                    }

                                    Text {
                                        text: I18n.t("config.storage.enter_folder_path")
                                        color: Theme.muted
                                        verticalAlignment: Text.AlignVCenter
                                        visible: xdgInput.text === ""
                                            && !xdgInput.activeFocus
                                        font {
                                            pixelSize: 12
                                            family: Theme.fontFamily
                                            italic: true
                                        }
                                        anchors {
                                            fill: parent
                                            leftMargin: 10
                                            rightMargin: 10
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 34
                                Layout.fillHeight: true
                                radius: 8
                                color: xdgResetMa.pressed
                                    ? Qt.hsva(
                                        Theme.accent.hsvHue,
                                        Theme.accent.hsvSaturation,
                                        Theme.accent.hsvValue,
                                        0.15)
                                    : (xdgResetHov.hovered
                                        ? Qt.hsva(
                                            Theme.accent.hsvHue,
                                            Theme.accent.hsvSaturation,
                                            Theme.accent.hsvValue,
                                            0.08)
                                        : Qt.hsva(
                                            Theme.surface.hsvHue,
                                            Math.min(1, Theme.surface.hsvSaturation),
                                            Math.min(1, Theme.surface.hsvValue + 0.03),
                                            1))
                                border.color: xdgResetHov.hovered
                                    ? Qt.hsva(
                                        Theme.accent.hsvHue,
                                        Theme.accent.hsvSaturation,
                                        Theme.accent.hsvValue,
                                        0.35)
                                    : Qt.hsva(
                                        Theme.text.hsvHue,
                                        Theme.text.hsvSaturation,
                                        Theme.text.hsvValue,
                                        0.10)
                                border.width: 1
                                Behavior on color {
                                    enabled: !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 100 }
                                }
                                Behavior on border.color {
                                    enabled: !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 100 }
                                }

                                HoverHandler { id: xdgResetHov }

                                Image {
                                    id: xdgResetIcon
                                    anchors.centerIn: parent
                                    width: 14; height: 14
                                    source: Theme.iconsPath + "refresh.svg"
                                    sourceSize: Qt.size(14, 14)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: xdgResetHov.hovered
                                            ? Theme.accent
                                            : Theme.muted
                                    }
                                    Behavior on rotation {
                                        enabled: !GamemodeService.gamemodeActive
                                        NumberAnimation {
                                            duration: 500
                                            easing.type: Easing.OutCubic
                                        }
                                    }
                                }

                                MouseArea {
                                    id: xdgResetMa
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        StorageInfo.resetXdgDir(modelData.key)
                                        if (!GamemodeService.gamemodeActive) {
                                            xdgResetIcon.rotation += 360
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 34
                                Layout.fillHeight: true
                                radius: 8
                                color: xdgFolderMa.pressed
                                    ? Qt.hsva(
                                        Theme.accent.hsvHue,
                                        Theme.accent.hsvSaturation,
                                        Theme.accent.hsvValue,
                                        0.15)
                                    : (xdgFolderHov.hovered
                                        ? Qt.hsva(
                                            Theme.accent.hsvHue,
                                            Theme.accent.hsvSaturation,
                                            Theme.accent.hsvValue,
                                            0.08)
                                        : Qt.hsva(
                                            Theme.surface.hsvHue,
                                            Math.min(1, Theme.surface.hsvSaturation),
                                            Math.min(1, Theme.surface.hsvValue + 0.03),
                                            1))
                                border.color: xdgFolderHov.hovered
                                    ? Qt.hsva(
                                        Theme.accent.hsvHue,
                                        Theme.accent.hsvSaturation,
                                        Theme.accent.hsvValue,
                                        0.35)
                                    : Qt.hsva(
                                        Theme.text.hsvHue,
                                        Theme.text.hsvSaturation,
                                        Theme.text.hsvValue,
                                        0.10)
                                border.width: 1
                                Behavior on color {
                                    enabled: !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 100 }
                                }
                                Behavior on border.color {
                                    enabled: !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 100 }
                                }

                                HoverHandler { id: xdgFolderHov }

                                Image {
                                    anchors.centerIn: parent
                                    width: 14; height: 14
                                    source: Theme.iconsPath + "folder.svg"
                                    sourceSize: Qt.size(14, 14)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: xdgFolderHov.hovered
                                            ? Theme.accent
                                            : Theme.muted
                                    }
                                }

                                MouseArea {
                                    id: xdgFolderMa
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        xdgPicker.currentKey = modelData.key
                                        xdgPicker.running = false
                                        xdgPicker.running = true
                                    }
                                }
                            }
                        }
                    }
                }
                }
            }

            // ── Process portal-filepicker ────────────────────────────────
            Process {
                id: xdgPicker
                property string currentKey: ""
                running: false
                command: [
                    "python3",
                    Quickshell.shellDir.toString().replace("file://", "")
                    + "/scripts/portal-filepicker.py",
                    "--directory",
                    "--title",
                    I18n.t("config.storage.select_folder")
                ]
                stdout: StdioCollector {
                    onStreamFinished: {
                        var rawPath = text.trim()
                        if (rawPath === "") return
                        StorageInfo.setXdgDir(
                            xdgPicker.currentKey, rawPath)
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
