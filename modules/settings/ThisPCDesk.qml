// ThisPCDesk.qml — Mesa interactiva 2.5D de "Esta PC".
//
// Muestra una mesa en perspectiva tridimensional (bordes y biseles 3D).
// En el fondo se ubica el monitor (con su relación de aspecto real) o una laptop 2.5D
// si se detecta chasis portátil/batería. Los componentes son íconos SVG puros arrojados
// sobre la mesa, arrastrables y rotables en 360° con clic derecho.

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

    // ── Relación de aspecto real del monitor principal ───────────────────
    readonly property real monitorAspect: {
        var mons = DisplaysState.monitors
        if (mons && mons.length > 0 && mons[0].width > 0 && mons[0].height > 0)
            return Math.max(1.2, Math.min(2.5, mons[0].width / mons[0].height))
        if (Quickshell.screens && Quickshell.screens.length > 0 && Quickshell.screens[0].width > 0 && Quickshell.screens[0].height > 0)
            return Math.max(1.2, Math.min(2.5, Quickshell.screens[0].width / Quickshell.screens[0].height))
        return 16.0 / 9.0
    }

    // Detección de laptop
    readonly property bool isLaptop: HardwareInfo.isLaptop || BatteryState.hasBattery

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

        // 4. Memoria RAM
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

        // 5. Almacenamiento (Discos individuales con su respectivo SVG)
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
        spacing: 6

        // Header Superior (limpio, sin botón de volver a tirar)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                text: I18n.t("config.about.pc_title", "Esta PC")
                color: Theme.text
                font { pixelSize: 20; bold: true; family: Theme.fontFamilyDisplay }
            }
            Text {
                text: I18n.t("config.about.pc_desk_subtitle", "Mesa interactiva — arrastrá con clic izq., rotá con clic der., clic para fijar datos")
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily }
            }
        }

        // ── Contenedor de la Mesa 2.5D ──────────────────────────────────
        Item {
            id: deskContainer
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            scale: root.deskScale
            opacity: root.deskOpacity
            y: root.deskOffsetY

            // Geometría del trapecio en perspectiva
            readonly property real topY: Math.round(height * 0.28)
            readonly property real botY: Math.round(height * 0.88)
            readonly property real bevelH: 18
            readonly property real topX1: Math.round(width * 0.15)
            readonly property real topX2: Math.round(width * 0.85)
            readonly property real botX1: Math.round(width * 0.03)
            readonly property real botX2: Math.round(width * 0.97)

            // Sombra ambiental proyectada por la mesa
            Rectangle {
                x: deskContainer.botX1 + 10
                y: deskContainer.botY + deskContainer.bevelH
                width: deskContainer.botX2 - deskContainer.botX1 - 20
                height: 14
                radius: 7
                color: Qt.rgba(0, 0, 0, 0.45)
                layer.enabled: true
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: 0.8
                }
            }

            // ── Superficie y Bordes 3D de la Mesa ───────────────────────
            Shape {
                anchors.fill: parent
                layer.enabled: true
                layer.samples: 4

                // Cara Superior (Superficie del escritorio)
                ShapePath {
                    strokeColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                    strokeWidth: 2
                    fillColor: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 0.42)

                    startX: deskContainer.topX1
                    startY: deskContainer.topY
                    PathLine { x: deskContainer.topX2; y: deskContainer.topY }
                    PathLine { x: deskContainer.botX2; y: deskContainer.botY }
                    PathLine { x: deskContainer.botX1; y: deskContainer.botY }
                    PathLine { x: deskContainer.topX1; y: deskContainer.topY }
                }

                // Bisel Lateral Izquierdo (Grosor 3D)
                ShapePath {
                    strokeColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                    strokeWidth: 1.5
                    fillColor: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.max(0, Theme.surface.hsvValue - 0.08), 0.60)

                    startX: deskContainer.topX1
                    startY: deskContainer.topY
                    PathLine { x: deskContainer.botX1; y: deskContainer.botY }
                    PathLine { x: deskContainer.botX1 - 2; y: deskContainer.botY + deskContainer.bevelH }
                    PathLine { x: deskContainer.topX1 - 3; y: deskContainer.topY + 5 }
                    PathLine { x: deskContainer.topX1; y: deskContainer.topY }
                }

                // Bisel Lateral Derecho (Grosor 3D)
                ShapePath {
                    strokeColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                    strokeWidth: 1.5
                    fillColor: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.max(0, Theme.surface.hsvValue - 0.08), 0.60)

                    startX: deskContainer.topX2
                    startY: deskContainer.topY
                    PathLine { x: deskContainer.botX2; y: deskContainer.botY }
                    PathLine { x: deskContainer.botX2 + 2; y: deskContainer.botY + deskContainer.bevelH }
                    PathLine { x: deskContainer.topX2 + 3; y: deskContainer.topY + 5 }
                    PathLine { x: deskContainer.topX2; y: deskContainer.topY }
                }

                // Bisel Frontal Principal (Grosor 3D de frente)
                ShapePath {
                    strokeColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                    strokeWidth: 1.5
                    fillColor: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.max(0, Theme.surface.hsvValue - 0.05), 0.75)

                    startX: deskContainer.botX1
                    startY: deskContainer.botY
                    PathLine { x: deskContainer.botX2; y: deskContainer.botY }
                    PathLine { x: deskContainer.botX2 + 2; y: deskContainer.botY + deskContainer.bevelH }
                    PathLine { x: deskContainer.botX1 - 2; y: deskContainer.botY + deskContainer.bevelH }
                    PathLine { x: deskContainer.botX1; y: deskContainer.botY }
                }

                // Línea de arista frontal resaltada
                ShapePath {
                    strokeColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.70)
                    strokeWidth: 1.5
                    fillColor: "transparent"

                    startX: deskContainer.botX1
                    startY: deskContainer.botY
                    PathLine { x: deskContainer.botX2; y: deskContainer.botY }
                }
            }

            // ── Estación al Fondo: Monitor o Laptop 2.5D ─────────────────
            Item {
                id: stationContainer
                readonly property real screenH: 84
                readonly property real screenW: Math.round(screenH * root.monitorAspect)
                width: Math.max(140, screenW + 16)
                height: root.isLaptop ? 120 : 115
                x: (parent.width - width) / 2
                y: Math.max(8, deskContainer.topY - (root.isLaptop ? 80 : (screenH + 28)))
                z: 60

                property bool stationPinned: false

                // ── Variante A: Monitor de Escritorio ────────────────────
                Item {
                    id: desktopMonitorView
                    visible: !root.isLaptop
                    anchors.fill: parent

                    // Pedestal en la mesa
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(65, parent.width * 0.45)
                        height: 9
                        radius: 4.5
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.12, 0.95)
                        border.color: stationContainer.stationPinned ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                        border.width: 1
                    }
                    // Cuello del pedestal
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 7
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 12
                        height: 24
                        radius: 3
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.08, 0.95)
                    }

                    // Marco de la Pantalla (con relación de aspecto real)
                    Rectangle {
                        id: monFrame
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: stationContainer.screenW
                        height: stationContainer.screenH
                        radius: 8
                        color: monMa.containsMouse
                            ? Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.10), 0.95)
                            : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.05), 0.85)
                        border.color: stationContainer.stationPinned ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                        border.width: stationContainer.stationPinned ? 2 : 1

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    var mons = DisplaysState.monitors
                                    if (mons && mons.length > 0) return mons[0].name || "Monitor"
                                    if (Quickshell.screens && Quickshell.screens.length > 0) return Quickshell.screens[0].name || "Monitor"
                                    return "Monitor"
                                }
                                color: Theme.accent
                                font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay }
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    var mons = DisplaysState.monitors
                                    if (mons && mons.length > 0) {
                                        var m = mons[0]
                                        return (m.model || m.make) ? (m.make + " " + m.model).trim() : m.description
                                    }
                                    return "Pantalla principal"
                                }
                                color: Theme.muted
                                font { pixelSize: 9; family: Theme.fontFamily }
                                elide: Text.ElideRight
                            }

                            Item { Layout.fillHeight: true }

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    var mons = DisplaysState.monitors
                                    if (mons && mons.length > 0) {
                                        return mons[0].width + "x" + mons[0].height + " @ " + mons[0].refresh + "Hz"
                                    }
                                    return "Resolución activa"
                                }
                                color: Theme.text
                                font { pixelSize: 9; family: Theme.fontFamilyMonospace }
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                // ── Variante B: Laptop 2.5D ──────────────────────────────
                Item {
                    id: laptopView
                    visible: root.isLaptop
                    anchors.fill: parent

                    // Pantalla de la laptop (inclinada hacia arriba desde la bisagra)
                    Rectangle {
                        id: lapScreen
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: stationContainer.screenW
                        height: stationContainer.screenH
                        radius: 7
                        color: monMa.containsMouse
                            ? Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.10), 0.95)
                            : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.05), 0.88)
                        border.color: stationContainer.stationPinned ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.6)
                        border.width: stationContainer.stationPinned ? 2 : 1

                        // Cámara web en el marco superior
                        Rectangle {
                            anchors.top: parent.top
                            anchors.topMargin: 3
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 4; height: 4; radius: 2
                            color: Qt.rgba(0, 0, 0, 0.7)
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 7
                            anchors.topMargin: 9
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    var mons = DisplaysState.monitors
                                    if (mons && mons.length > 0) return mons[0].name || "Laptop Display"
                                    if (Quickshell.screens && Quickshell.screens.length > 0) return Quickshell.screens[0].name || "eDP-1"
                                    return "Laptop Display"
                                }
                                color: Theme.accent
                                font { pixelSize: 10; bold: true; family: Theme.fontFamilyDisplay }
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    var mons = DisplaysState.monitors
                                    if (mons && mons.length > 0) {
                                        return mons[0].width + "x" + mons[0].height + " @ " + mons[0].refresh + "Hz"
                                    }
                                    return "Display integrado"
                                }
                                color: Theme.text
                                font { pixelSize: 9; family: Theme.fontFamilyMonospace }
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Base / Deck con teclado y trackpad en perspectiva
                    Shape {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: stationContainer.screenW + 14
                        height: 32

                        ShapePath {
                            strokeColor: stationContainer.stationPinned ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3)
                            strokeWidth: 1.5
                            fillColor: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.08), 0.95)

                            startX: 7
                            startY: 0
                            PathLine { x: width - 7; y: 0 }
                            PathLine { x: width; y: height }
                            PathLine { x: 0; y: height }
                            PathLine { x: 7; y: 0 }
                        }
                    }

                    // Receso de Teclado y Trackpad en la base
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 14
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: stationContainer.screenW - 16
                        height: 12
                        radius: 2
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.06), 0.85)
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 3
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 24
                        height: 9
                        radius: 2
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.12, 0.6)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.2)
                        border.width: 1
                    }
                }

                // MouseArea interactivo para hover/clic en monitor o laptop
                MouseArea {
                    id: monMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: stationContainer.stationPinned = !stationContainer.stationPinned
                }

                // Tooltip de Pantallas
                Item {
                    visible: (monMa.containsMouse || stationContainer.stationPinned)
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
                                text: root.isLaptop ? I18n.t("config.about.laptop_screen", "Pantalla de Laptop") : I18n.t("config.about.displays", "Pantallas")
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

            // ── Tokens de Hardware sobre la mesa (Íconos SVG puros) ─────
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

                    // Distribución limpia de los íconos de 60x60 sobre la superficie
                    targetX: {
                        var total = Math.max(1, root.deviceList.length)
                        var colCount = Math.min(4, Math.max(2, Math.ceil(Math.sqrt(total * 1.6))))
                        var col = index % colCount

                        var spanX = deskContainer.width - 200
                        var stepX = spanX / Math.max(1, colCount - 1)
                        var baseX = 100 + (col * stepX)

                        var pseudoRandom = Math.sin((index + 1) * 31.7) * 24
                        return Math.max(30, Math.min(deskContainer.width - 90, baseX + pseudoRandom))
                    }

                    targetY: {
                        var total = Math.max(1, root.deviceList.length)
                        var colCount = Math.min(4, Math.max(2, Math.ceil(Math.sqrt(total * 1.6))))
                        var row = Math.floor(index / colCount)
                        var maxRows = Math.ceil(total / colCount)

                        var startY = deskContainer.topY + 35
                        var endY = deskContainer.botY - 75
                        var stepY = (endY - startY) / Math.max(1, maxRows)
                        var baseY = startY + (row * stepY)

                        var pseudoRandom = Math.cos((index + 1) * 23.3) * 18
                        return Math.max(deskContainer.topY + 25, Math.min(deskContainer.botY - 70, baseY + pseudoRandom))
                    }

                    // Rotación aleatoria inicial simulando tirada sobre la mesa
                    targetRot: {
                        var seedAngle = Math.sin((index + 2) * 17.9) * 18
                        return Math.round(seedAngle)
                    }
                }
            }
        }
    }
}
