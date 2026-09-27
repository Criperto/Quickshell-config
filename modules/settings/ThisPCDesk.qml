// ThisPCDesk.qml — Mesa interactiva 2.5D de "Esta PC".
//
// Muestra una mesa en perspectiva con animación de zoom e inclinación al abrirse.
// Los componentes detectados aparecen con animación de "tirada" (toss),
// se distribuyen orgánicamente, son arrastrables con el cursor,
// y despliegan tooltips detallados en hover o clic (fijables).

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import quickshell 1.0

Item {
    id: root

    function _ghz(mhz) { return mhz > 0 ? (mhz / 1000).toFixed(2) + " GHz" : "—" }
    function _dash(s)  { return (s === undefined || s === null || s === "") ? "—" : s }

    // Disparar detección de hardware
    Component.onCompleted: {
        HardwareInfo.load()
        deskEntranceAnim.restart()
    }

    // ── Construcción Dinámica de Componentes ─────────────────────────────
    property var deviceList: {
        var list = []

        // 1. Placa madre
        list.push({
            type: "motherboard",
            icon: Theme.iconsPath + "thispc/motherboard.svg",
            title: root._dash(HardwareInfo.moboName || HardwareInfo.moboProduct),
            subtitle: root._dash(HardwareInfo.moboVendor),
            rows: [
                { label: I18n.t("config.about.vendor", "Fabricante"),          value: root._dash(HardwareInfo.moboVendor) },
                { label: I18n.t("config.about.model", "Modelo"),              value: root._dash(HardwareInfo.moboName) },
                { label: I18n.t("config.about.product", "Producto"),            value: root._dash(HardwareInfo.moboProduct) },
                { label: I18n.t("config.about.bios_version", "Versión BIOS"),  value: root._dash(HardwareInfo.biosVersion) + (HardwareInfo.biosDate ? " (" + HardwareInfo.biosDate + ")" : "") },
                { label: I18n.t("config.about.bios_vendor", "Vendor BIOS"),    value: root._dash(HardwareInfo.biosVendor) },
                { label: I18n.t("config.about.boot_mode", "Modo de arranque"), value: root._dash(HardwareInfo.bootMode) },
                { label: I18n.t("config.about.secure_boot", "Secure Boot"),    value: root._dash(HardwareInfo.secureBoot) }
            ]
        })

        // 2. CPU
        var cpuSub = (HardwareInfo.cpuCores > 0 ? (HardwareInfo.cpuCores + " núcleos · " + HardwareInfo.cpuThreads + " hilos") : "CPU")
        if (HardwareInfo.cpuArch) cpuSub += " · " + HardwareInfo.cpuArch
        list.push({
            type: "cpu",
            icon: Theme.iconsPath + "thispc/cpu.svg",
            title: root._dash(HardwareInfo.cpuModel),
            subtitle: cpuSub,
            rows: [
                { label: I18n.t("config.about.model", "Modelo"),          value: root._dash(HardwareInfo.cpuModel) },
                { label: I18n.t("config.about.architecture", "Arquitectura"),    value: root._dash(HardwareInfo.cpuArch) },
                { label: I18n.t("config.about.sockets", "Sockets"),         value: HardwareInfo.cpuSockets > 0 ? String(HardwareInfo.cpuSockets) : "—" },
                { label: I18n.t("config.about.physical_cores", "Núcleos físicos"), value: HardwareInfo.cpuCores > 0 ? String(HardwareInfo.cpuCores) : "—" },
                { label: I18n.t("config.about.threads", "Hilos"),           value: HardwareInfo.cpuThreads > 0 ? String(HardwareInfo.cpuThreads) : "—" },
                { label: I18n.t("config.about.max_freq", "Frecuencia máx"),  value: root._ghz(HardwareInfo.cpuMaxMHz) },
                { label: I18n.t("config.about.min_freq", "Frecuencia mín"),  value: root._ghz(HardwareInfo.cpuMinMHz) }
            ]
        })

        // 3. GPU(s)
        if (HardwareInfo.gpus && HardwareInfo.gpus.length > 0) {
            for (var gIdx = 0; gIdx < HardwareInfo.gpus.length; gIdx++) {
                var g = HardwareInfo.gpus[gIdx]
                list.push({
                    type: "gpu",
                    icon: Theme.iconsPath + "thispc/gpu.svg",
                    title: root._dash(g.model),
                    subtitle: root._dash(g.vendor) + (HardwareInfo.gpus.length > 1 ? (" #" + (gIdx + 1)) : ""),
                    rows: [
                        { label: I18n.t("config.about.vendor", "Fabricante"), value: root._dash(g.vendor) },
                        { label: I18n.t("config.about.model", "Modelo"),     value: root._dash(g.model) },
                        { label: I18n.t("config.about.pci_slot", "Slot PCI"),   value: root._dash(g.slot) }
                    ]
                })
            }
        } else {
            list.push({
                type: "gpu",
                icon: Theme.iconsPath + "thispc/gpu.svg",
                title: I18n.t("config.about.graphics", "Gráfica"),
                subtitle: "—",
                rows: [{ label: I18n.t("config.about.model", "Modelo"), value: "—" }]
            })
        }

        // 4. Memoria RAM (módulos individuales o total)
        if (HardwareInfo.ramModules && HardwareInfo.ramModules.length > 0) {
            for (var rIdx = 0; rIdx < HardwareInfo.ramModules.length; rIdx++) {
                var m = HardwareInfo.ramModules[rIdx]
                var ramTitle = (m.size ? m.size + " " : "") + (m.type || "RAM")
                var ramSub = (m.locator || ("#" + (rIdx + 1))) + (m.speed ? " · " + m.speed : "")
                list.push({
                    type: "ram",
                    icon: Theme.iconsPath + "thispc/ram.svg",
                    title: ramTitle,
                    subtitle: ramSub,
                    rows: [
                        { label: I18n.t("config.about.slot", "Slot"),         value: m.locator || ("#" + (rIdx + 1)) },
                        { label: I18n.t("config.about.size", "Capacidad"),    value: m.size || "—" },
                        { label: I18n.t("config.about.type", "Tipo"),         value: m.type || "—" },
                        { label: I18n.t("config.about.speed", "Velocidad"),   value: m.speed || "—" },
                        { label: I18n.t("config.about.vendor", "Fabricante"), value: m.manufacturer || "—" },
                        { label: I18n.t("config.about.part", "Part Number"),  value: m.partNumber || "—" }
                    ]
                })
            }
        } else {
            list.push({
                type: "ram",
                icon: Theme.iconsPath + "thispc/ram.svg",
                title: HardwareInfo.ramTotalGB > 0 ? (HardwareInfo.ramTotalGB + " GB") : "Memoria RAM",
                subtitle: I18n.t("config.about.total_ram", "RAM Total"),
                rows: [
                    { label: I18n.t("config.about.total", "Total"), value: HardwareInfo.ramTotalGB > 0 ? HardwareInfo.ramTotalGB + " GB" : "—" },
                    { label: I18n.t("config.about.dmi_detail", "Detalle DMI"), value: I18n.t("config.about.dmi_unavailable", "no disponible (requiere sudo dmidecode)") }
                ]
            })
        }

        // 5. Almacenamiento (Discos individuales)
        if (HardwareInfo.disks && HardwareInfo.disks.length > 0) {
            for (var dIdx = 0; dIdx < HardwareInfo.disks.length; dIdx++) {
                var d = HardwareInfo.disks[dIdx]
                var dIcon = d.transport === "nvme"
                    ? (Theme.iconsPath + "thispc/nvme.svg")
                    : (d.isSSD ? (Theme.iconsPath + "thispc/ssd.svg") : (Theme.iconsPath + "thispc/hdd.svg"))
                var dType = d.isSSD ? "SSD" : (d.rotational ? "HDD" : "Disco")
                list.push({
                    type: "disk",
                    icon: dIcon,
                    title: d.model || ("/dev/" + d.name),
                    subtitle: dType + " · " + (d.size || ""),
                    rows: [
                        { label: I18n.t("config.about.disk_device", "Dispositivo"), value: "/dev/" + d.name },
                        { label: I18n.t("config.about.model", "Modelo"),          value: d.model || "—" },
                        { label: I18n.t("config.about.capacity", "Capacidad"),    value: d.size || "—" },
                        { label: I18n.t("config.about.media_type", "Tipo"),       value: dType },
                        { label: I18n.t("config.about.transport", "Interfaz"),    value: d.transport ? d.transport.toUpperCase() : "—" }
                    ]
                })
            }
        }

        // 6. Batería (si existe)
        if (BatteryState.hasBattery) {
            var st = BatteryState.state === 1 ? I18n.t("config.about.charging", "Cargando")
                   : BatteryState.state === 4 ? I18n.t("config.about.full", "Cargada")
                   : I18n.t("config.about.discharging", "Descargando")
            list.push({
                type: "battery",
                icon: Theme.iconsPath + "battery-full.svg",
                title: HardwareInfo.batModel || I18n.t("config.about.battery", "Batería"),
                subtitle: Math.round(BatteryState.percentage) + "% · " + st,
                rows: [
                    { label: I18n.t("config.about.model", "Modelo"),              value: [HardwareInfo.batVendor, HardwareInfo.batModel].filter(Boolean).join(" ") || "—" },
                    { label: I18n.t("config.about.technology", "Tecnología"),     value: HardwareInfo.batTech || "—" },
                    { label: I18n.t("config.about.battery_level", "Nivel actual"),value: Math.round(BatteryState.percentage) + "% (" + st + ")" },
                    { label: I18n.t("config.about.battery_health", "Salud"),      value: BatteryState.healthPercentage >= 0 ? Math.round(BatteryState.healthPercentage) + "%" : "—" },
                    { label: I18n.t("config.about.energy_capacity", "Capacidad"), value: BatteryState.energyCapacity > 0 ? (BatteryState.energyCapacity.toFixed(1) + " Wh") : "—" },
                    { label: I18n.t("config.about.power_draw", "Consumo"),        value: BatteryState.changeRate !== 0 ? (Math.abs(BatteryState.changeRate).toFixed(1) + " W") : "—" },
                    { label: I18n.t("config.about.cycle_count", "Ciclos"),        value: HardwareInfo.batCycles || "—" }
                ]
            })
        }

        return list
    }

    // ── Semilla aleatoria para distribución de tokens ────────────────────
    property int scatterSeed: 1
    function retoss() {
        scatterSeed = (scatterSeed * 37 + 19) % 1000 + 1
        tokensReady = false
        deskEntranceAnim.restart()
    }

    // ── Estado de animación de la mesa ──────────────────────────────────
    property bool tokensReady: false
    property real deskScale: 0.85
    property real deskOpacity: 0.0
    property real deskOffsetY: 35

    ParallelAnimation {
        id: deskEntranceAnim
        running: false

        NumberAnimation {
            target: root
            property: "deskScale"
            from: 0.86
            to: 1.0
            duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 480 : 0
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "deskOffsetY"
            from: 35
            to: 0
            duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 480 : 0
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "deskOpacity"
            from: 0.0
            to: 1.0
            duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 350 : 0
            easing.type: Easing.OutQuad
        }

        onFinished: {
            root.tokensReady = true
        }
    }

    // ── Layout Principal ────────────────────────────────────────────────
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        // Header Superior
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            ColumnLayout {
                spacing: 2
                Text {
                    text: I18n.t("config.about.pc_title", "Esta PC")
                    color: Theme.text
                    font { pixelSize: 20; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    text: I18n.t("config.about.pc_desk_subtitle", "Mesa interactiva de hardware — arrastrá o hacé clic en los componentes")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            Item { Layout.fillWidth: true }

            // Botón: Volver a tirar tokens
            Rectangle {
                Layout.preferredHeight: 30
                Layout.preferredWidth: 120
                radius: 8
                color: retossMa.containsMouse
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                    : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.05, 0.5)
                border.color: retossMa.containsMouse ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6
                    Image {
                        width: 14; height: 14
                        source: Theme.iconsPath + "refresh.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.accent
                        }
                    }
                    Text {
                        text: I18n.t("config.about.retoss", "Volver a tirar")
                        color: Theme.text
                        font { pixelSize: 11; family: Theme.fontFamily; bold: true }
                    }
                }

                MouseArea {
                    id: retossMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.retoss()
                }
            }
        }

        // ── Contenedor de la Mesa 2.5D ──────────────────────────────────
        Item {
            id: deskContainer
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            // Transformaciones de la animación de acercamiento/inclinación
            scale: root.deskScale
            opacity: root.deskOpacity
            y: root.deskOffsetY

            // Geometría del trapecio en perspectiva
            readonly property real topY: Math.round(height * 0.28)
            readonly property real botY: Math.round(height * 0.88)
            readonly property real topX1: Math.round(width * 0.16)
            readonly property real topX2: Math.round(width * 0.84)
            readonly property real botX1: Math.round(width * 0.05)
            readonly property real botX2: Math.round(width * 0.95)

            // ── Superficie de la Mesa (Trapecio) ─────────────────────────
            Shape {
                anchors.fill: parent
                layer.enabled: true
                layer.samples: 4

                // Cara Superior (Superficie del escritorio)
                ShapePath {
                    strokeColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                    strokeWidth: 1.5
                    fillColor: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 0.40)

                    startX: deskContainer.topX1
                    startY: deskContainer.topY
                    PathLine { x: deskContainer.topX2; y: deskContainer.topY }
                    PathLine { x: deskContainer.botX2; y: deskContainer.botY }
                    PathLine { x: deskContainer.botX1; y: deskContainer.botY }
                    PathLine { x: deskContainer.topX1; y: deskContainer.topY }
                }

                // Bisel / Borde frontal de grosor 3D
                ShapePath {
                    strokeColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                    strokeWidth: 1.5
                    fillColor: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.max(0, Theme.surface.hsvValue - 0.06), 0.65)

                    startX: deskContainer.botX1
                    startY: deskContainer.botY
                    PathLine { x: deskContainer.botX2; y: deskContainer.botY }
                    PathLine { x: deskContainer.botX2 + 2; y: deskContainer.botY + 14 }
                    PathLine { x: deskContainer.botX1 - 2; y: deskContainer.botY + 14 }
                    PathLine { x: deskContainer.botX1; y: deskContainer.botY }
                }

                // Líneas decorativas sutiles en perspectiva
                ShapePath {
                    strokeColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    strokeWidth: 1
                    fillColor: "transparent"

                    startX: (deskContainer.topX1 + deskContainer.topX2) / 2
                    startY: deskContainer.topY
                    PathLine { x: (deskContainer.botX1 + deskContainer.botX2) / 2; y: deskContainer.botY }
                }
            }

            // ── Estación de Monitores al Fondo ──────────────────────────
            Item {
                id: monitorStation
                x: (parent.width - width) / 2
                y: Math.max(10, deskContainer.topY - height + 18)
                width: Math.min(300, parent.width * 0.45)
                height: 110
                z: 60

                // Pedestal en la mesa
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 60
                    height: 10
                    radius: 5
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.12, 0.95)
                    border.color: Theme.accent
                    border.width: 1
                }
                // Cuello del pedestal
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 14
                    height: 22
                    radius: 3
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.08, 0.95)
                }

                // Pantalla / Marco del monitor
                Rectangle {
                    id: screenFrame
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - 20
                    height: 80
                    radius: 8
                    color: monMa.containsMouse
                        ? Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.10), 0.95)
                        : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.05), 0.85)
                    border.color: monPinned ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.5)
                    border.width: monPinned ? 2 : 1

                    property bool monPinned: false

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Image {
                                width: 16; height: 16
                                source: Theme.iconsPath + "monitor.svg"
                                sourceSize: Qt.size(24, 24)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: Theme.accent
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: {
                                    var mons = DisplaysState.monitors
                                    if (mons && mons.length > 0) return mons[0].name || "Monitor 1"
                                    if (Quickshell.screens && Quickshell.screens.length > 0) return Quickshell.screens[0].name || "Monitor 1"
                                    return "Monitor 1"
                                }
                                color: Theme.text
                                font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay }
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                var mons = DisplaysState.monitors
                                if (mons && mons.length > 0) {
                                    var m = mons[0]
                                    var desc = (m.model || m.make) ? (m.make + " " + m.model).trim() : m.description
                                    return desc || (m.width + "x" + m.height + " @ " + m.refresh + "Hz")
                                }
                                if (Quickshell.screens && Quickshell.screens.length > 0) {
                                    return Quickshell.screens[0].width + "x" + Quickshell.screens[0].height
                                }
                                return "Pantalla principal"
                            }
                            color: Theme.muted
                            font { pixelSize: 10; family: Theme.fontFamily }
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                var mons = DisplaysState.monitors
                                if (mons && mons.length > 0) {
                                    return mons[0].width + "x" + mons[0].height + " @ " + mons[0].refresh + "Hz" + (mons[0].vrr ? " · VRR" : "")
                                }
                                return "Resolución activa"
                            }
                            color: Theme.accent
                            font { pixelSize: 9; family: Theme.fontFamilyMonospace }
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: monMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: screenFrame.monPinned = !screenFrame.monPinned
                    }

                    // Tooltip de Pantallas
                    Item {
                        visible: (monMa.containsMouse || screenFrame.monPinned)
                        z: 400
                        x: (parent.width - width) / 2
                        y: -height - 10
                        width: 240
                        height: monSpecCol.implicitHeight + 18

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.08), 0.96)
                            border.color: Theme.accent
                            border.width: 1

                            ColumnLayout {
                                id: monSpecCol
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 4

                                Text {
                                    text: I18n.t("config.about.displays", "Pantallas")
                                    color: Theme.accent
                                    font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay }
                                }
                                Rectangle { Layout.fillWidth: true; height: 1; color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1) }

                                Repeater {
                                    model: {
                                        var out = []
                                        var mons = DisplaysState.monitors
                                        if (mons && mons.length > 0) {
                                            for (var i = 0; i < mons.length; i++) {
                                                var m = mons[i]
                                                out.push({ label: m.name, value: m.width + "x" + m.height + " @ " + m.refresh + "Hz" })
                                                out.push({ label: "  " + I18n.t("config.about.scale", "Escala"), value: Math.round(m.scale * 100) + "%" + (m.vrr ? " · VRR" : "") })
                                            }
                                        } else {
                                            out.push({ label: "Estado", value: "Activo" })
                                        }
                                        return out
                                    }
                                    delegate: RowLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Text { Layout.preferredWidth: 80; text: modelData.label; color: Theme.muted; font { pixelSize: 10; family: Theme.fontFamily } }
                                        Text { Layout.fillWidth: true; text: modelData.value; color: Theme.text; font { pixelSize: 10; family: Theme.fontFamilyMonospace } }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Tokens de Hardware sobre la mesa ────────────────────────
            Repeater {
                model: root.deviceList

                delegate: ThisPCToken {
                    required property var modelData
                    required property int index

                    tokenIcon:     modelData.icon
                    tokenTitle:    modelData.title
                    tokenSubtitle: modelData.subtitle
                    tokenRows:     modelData.rows
                    tokenIndex:    index
                    tossTrigger:   root.tokensReady

                    // Cálculo orgánico de posiciones dispersas sobre la mesa
                    targetX: {
                        var total = Math.max(1, root.deviceList.length)
                        var colCount = Math.min(4, Math.max(2, Math.ceil(Math.sqrt(total * 1.5))))
                        var col = index % colCount
                        var row = Math.floor(index / colCount)
                        var maxRows = Math.ceil(total / colCount)

                        var spanX = deskContainer.width - 240
                        var stepX = spanX / Math.max(1, colCount - 1)
                        var baseX = 120 + (col * stepX)

                        // Jitter pseudo-aleatorio basado en la semilla y el índice
                        var pseudoRandom = Math.sin((index + 1) * root.scatterSeed * 9.8) * 28
                        return Math.max(40, Math.min(deskContainer.width - 150, baseX + pseudoRandom))
                    }

                    targetY: {
                        var total = Math.max(1, root.deviceList.length)
                        var colCount = Math.min(4, Math.max(2, Math.ceil(Math.sqrt(total * 1.5))))
                        var row = Math.floor(index / colCount)
                        var maxRows = Math.ceil(total / colCount)

                        var startY = deskContainer.topY + 30
                        var endY = deskContainer.botY - 100
                        var stepY = (endY - startY) / Math.max(1, maxRows)
                        var baseY = startY + (row * stepY)

                        var pseudoRandom = Math.cos((index + 1) * root.scatterSeed * 7.3) * 20
                        return Math.max(deskContainer.topY + 20, Math.min(deskContainer.botY - 95, baseY + pseudoRandom))
                    }

                    // Rotación aleatoria simulando tirada de cartas / chips
                    targetRot: {
                        var seedAngle = Math.sin((index + 3) * root.scatterSeed * 13.7) * 16
                        return Math.round(seedAngle)
                    }
                }
            }
        }
    }
}
