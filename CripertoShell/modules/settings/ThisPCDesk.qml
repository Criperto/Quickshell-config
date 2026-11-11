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
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: root

    function _ghz(mhz) { return mhz > 0 ? (mhz / 1000).toFixed(2) + " GHz" : "—" }
    function _dash(s)  { return (s === undefined || s === null || s === "") ? "—" : s }

    // Límites laterales analíticos del trapecio de la mesa según Y
    function deskLeftAt(curY) {
        var t = Math.max(0, Math.min(1, (curY - deskContainer.topY) / Math.max(1, (deskContainer.botY - deskContainer.topY))))
        return deskContainer.topX1 + t * (deskContainer.botX1 - deskContainer.topX1)
    }
    function deskRightAt(curY) {
        var t = Math.max(0, Math.min(1, (curY - deskContainer.topY) / Math.max(1, (deskContainer.botY - deskContainer.topY))))
        return deskContainer.topX2 + t * (deskContainer.botX2 - deskContainer.topX2)
    }

    // Disparar detección de hardware
    Component.onCompleted: {
        HardwareInfo.load()
        deskEntranceAnim.restart()
    }

    onVisibleChanged: {
        if (visible) {
            root.tokensReady = false
            root.lastWinX = NaN
            root.lastWinY = NaN
            root.lastWinVx = 0.0
            root.lastWinVy = 0.0
            root.winIdleCount = 0
            deskEntranceAnim.restart()
        } else {
            winTrackerProc.running = false
        }
    }

    // ── Detección reactiva de la pantalla donde reside la ventana ────────
    readonly property var currentScreen: {
        var w = (root.Window && root.Window.window) || (typeof QsWindow !== "undefined" ? QsWindow.window : null)
        if (w && w.screen) return w.screen
        return null
    }

    readonly property string currentScreenName: {
        if (currentScreen && currentScreen.name) {
            return currentScreen.name
        }
        if (typeof Hyprland !== "undefined" && Hyprland.toplevels && Hyprland.toplevels.values) {
            var tls = Hyprland.toplevels.values
            for (var i = 0; i < tls.length; i++) {
                if (tls[i].title === "qs-config" || tls[i].initialTitle === "qs-config") {
                    if (tls[i].workspace && tls[i].workspace.monitor && tls[i].workspace.monitor.name) {
                        return tls[i].workspace.monitor.name
                    }
                }
            }
        }
        if (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
            return Hyprland.focusedMonitor.name
        }
        if (DisplaysState.monitors && DisplaysState.monitors.length > 0 && DisplaysState.monitors[0].name) {
            return DisplaysState.monitors[0].name
        }
        if (Quickshell.screens && Quickshell.screens.length > 0 && Quickshell.screens[0].name) {
            return Quickshell.screens[0].name
        }
        return ""
    }

    // ── Relación de aspecto real del monitor actual ───────────────────────
    readonly property real monitorAspect: {
        if (currentScreen && currentScreen.width > 0 && currentScreen.height > 0)
            return Math.max(1.2, Math.min(2.5, currentScreen.width / currentScreen.height))
        var mons = DisplaysState.monitors
        if (mons && mons.length > 0) {
            for (var i = 0; i < mons.length; i++) {
                if (mons[i].name === root.currentScreenName && mons[i].width > 0 && mons[i].height > 0)
                    return Math.max(1.2, Math.min(2.5, mons[i].width / mons[i].height))
            }
            if (mons[0].width > 0 && mons[0].height > 0)
                return Math.max(1.2, Math.min(2.5, mons[0].width / mons[0].height))
        }
        if (Quickshell.screens && Quickshell.screens.length > 0 && Quickshell.screens[0].width > 0 && Quickshell.screens[0].height > 0)
            return Math.max(1.2, Math.min(2.5, Quickshell.screens[0].width / Quickshell.screens[0].height))
        return 16.0 / 9.0
    }

    // Lector reactivo del wallpaper del monitor actual
    FileView {
        id: monWallpaperCache
        path: root.currentScreenName !== ""
            ? (Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + root.currentScreenName)
            : ""
        preload: true
        watchChanges: true
        printErrors: false
        property string pathValue: ""
        onLoaded: {
            var raw = text() || ""
            pathValue = raw.trim()
        }
        onFileChanged: reload()
    }

    FileView {
        id: defaultWallpaperCache
        path: Quickshell.env("HOME") + "/.cache/qs-wallpaper/current"
        preload: true
        watchChanges: true
        printErrors: false
        property string pathValue: ""
        onLoaded: {
            var raw = text() || ""
            pathValue = raw.trim()
        }
        onFileChanged: reload()
    }

    readonly property string currentWallpaperPath: {
        var p = monWallpaperCache.pathValue
        if (!p) {
            try { p = (monWallpaperCache.text() || "").trim() } catch(e) {}
        }
        if (p && p !== "") return p

        if (root.currentScreenName !== "" && typeof WallpaperConfig !== "undefined") {
            try {
                var wp = WallpaperConfig.getWallpaperForMonitor(root.currentScreenName) || ""
                if (wp && wp !== "") return wp
            } catch(e) {}
        }

        p = defaultWallpaperCache.pathValue
        if (!p) {
            try { p = (defaultWallpaperCache.text() || "").trim() } catch(e) {}
        }
        if (p && p !== "") return p

        if (typeof ThemeConfig !== "undefined") {
            try {
                var tp = ThemeConfig.getThemeWallpaperPath() || ""
                if (tp && tp !== "") return tp
            } catch(e) {}
        }
        return ""
    }

    // Detección de laptop
    readonly property bool isLaptop: HardwareInfo.isLaptop || BatteryState.hasBattery

    // Tamaño responsivo de los tokens (de 38px en alturas compactas a 58px en estándar)
    readonly property real responsiveTokenSize: {
        var h = deskContainer ? deskContainer.height : 500
        return Math.round(Math.min(58, Math.max(38, h * 0.115)))
    }

    // Color de la superficie sólida de la mesa
    readonly property color deskColor: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation * 0.85), Math.min(1, Theme.surface.hsvValue + 0.08), 1.0)

    // ID del único elemento fijado actualmente ("station", "token_0", etc.)
    property string activePinnedId: ""

    // Distribución orgánica de tirada ("Handful Scatter")
    // Descentralizada y desordenada para simular que alguien arrojó los tokens sobre la mesa
    readonly property var scatterSlots: [
        { u: 0.16, v: 0.30, rot: -18 }, // Izquierda fondo
        { u: 0.48, v: root.isLaptop ? 0.44 : 0.22, rot:   8 }, // Centro fondo (cerca del monitor/laptop)
        { u: 0.82, v: 0.32, rot:  18 }, // Derecha fondo
        { u: 0.30, v: 0.52, rot: -12 }, // Centro-izquierda medio
        { u: 0.68, v: 0.48, rot:  15 }, // Centro-derecha medio
        { u: 0.14, v: 0.74, rot:  22 }, // Izquierda frente
        { u: 0.52, v: 0.76, rot:  -8 }, // Centro frente
        { u: 0.84, v: 0.70, rot: -16 }, // Derecha frente
        { u: 0.24, v: 0.42, rot:  10 }, // Intermedio 1
        { u: 0.60, v: 0.64, rot: -10 }, // Intermedio 2
        { u: 0.42, v: 0.38, rot:   6 }, // Centro
        { u: 0.74, v: 0.82, rot:  14 }  // Esquina frontal der
    ]

    // ── Hitbox del Chasis / Teclado de la Estación ───────────────────────────
    readonly property bool hasStationObstacle: true
    readonly property real obstacleTopY: stationContainer.y + (root.isLaptop ? (stationContainer.screenH - 1) : (stationContainer.height - 12))
    readonly property real obstacleBotY: stationContainer.y + stationContainer.height + 6
    readonly property real obstacleMargin: 6

    function obstacleLeftAt(y) {
        var cx = deskContainer.width / 2
        if (!root.isLaptop) {
            return cx - (stationContainer.screenW * 0.28)
        }
        var t = Math.max(0, Math.min(1, (y - obstacleTopY) / Math.max(1, obstacleBotY - obstacleTopY)))
        var w = stationContainer.screenW + (12 * t)
        return cx - (w / 2)
    }

    function obstacleRightAt(y) {
        var cx = deskContainer.width / 2
        if (!root.isLaptop) {
            return cx + (stationContainer.screenW * 0.28)
        }
        var t = Math.max(0, Math.min(1, (y - obstacleTopY) / Math.max(1, obstacleBotY - obstacleTopY)))
        var w = stationContainer.screenW + (12 * t)
        return cx + (w / 2)
    }

    // ── Propiedades reactivas de batería (aisladas para evitar re-evaluar deviceList) ──
    readonly property string liveBatterySubtitle: {
        var st = BatteryState.state === 1 ? I18n.t("config.about.charging", "Cargando")
               : BatteryState.state === 4 ? I18n.t("config.about.full", "Cargada")
               : I18n.t("config.about.discharging", "Descargando")
        return Math.round(BatteryState.percentage) + "% · " + st
    }

    readonly property var liveBatteryRows: {
        var st = BatteryState.state === 1 ? I18n.t("config.about.charging", "Cargando")
               : BatteryState.state === 4 ? I18n.t("config.about.full", "Cargada")
               : I18n.t("config.about.discharging", "Descargando")
        return [
            { label: I18n.t("config.about.model", "Modelo"),              value: [HardwareInfo.batVendor, HardwareInfo.batModel].filter(Boolean).join(" ") || "—" },
            { label: I18n.t("config.about.technology", "Tecnología"),     value: HardwareInfo.batTech || "—" },
            { label: I18n.t("config.about.battery_level", "Nivel actual"),value: Math.round(BatteryState.percentage) + "% (" + st + ")" },
            { label: I18n.t("config.about.battery_health", "Salud"),      value: BatteryState.healthPercentage >= 0 ? Math.round(BatteryState.healthPercentage) + "%" : "—" },
            { label: I18n.t("config.about.energy_capacity", "Capacidad"), value: BatteryState.energyCapacity > 0 ? (BatteryState.energyCapacity.toFixed(1) + " Wh") : "—" },
            { label: I18n.t("config.about.power_draw", "Consumo"),        value: BatteryState.changeRate !== 0 ? (Math.abs(BatteryState.changeRate).toFixed(1) + " W") : "—" },
            { label: I18n.t("config.about.cycle_count", "Ciclos"),        value: HardwareInfo.batCycles || "—" }
        ]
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
            list.push({
                type: "battery",
                icon: Theme.iconsPath + "thispc/laptop-battery.svg",
                title: HardwareInfo.batModel || I18n.t("config.about.battery", "Batería"),
                subtitle: "",
                rows: []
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
            Qt.callLater(root.launchTokensPhysics)
        }
    }

    // ── Motor de Física 2D Centralizado de Tokens ─────────────────────────
    function startPhysics() {
        if (!physicsLoop.running) {
            physicsLoop.running = true
        }
    }

    function getActiveTokens() {
        var res = []
        if (!tokensRepeater) return res
        for (var i = 0; i < tokensRepeater.count; i++) {
            var t = tokensRepeater.itemAt(i)
            if (t) res.push(t)
        }
        return res
    }

    // Sincroniza tokens al tamaño de la mesa ÚNICAMENTE cuando la ventana cambia de resolución
    function syncTokensToDeskSize() {
        var tokens = root.getActiveTokens()
        for (var i = 0; i < tokens.length; i++) {
            var tk = tokens[i]
            if (tk && tk.tossFinished && !tk.isDragging && !tk.isPhysicsMoving) {
                tk.syncPositionToDesk()
            }
        }
    }

    function clampToken(token, restitution) {
        if (!token) return
        if (restitution === undefined) restitution = 0.70

        var effRestitution = (token.slingshotBounces && token.slingshotBounces > 0) ? 0.88 : restitution
        var hadCollision = false

        // Límites verticales del trapecio de la mesa
        var topY = deskContainer.topY
        var botY = deskContainer.botY
        var minY = 0
        var maxY = 0
        if (topY && botY && botY > topY) {
            minY = topY + Math.max(10, Math.round((botY - topY) * 0.08))
            maxY = botY - token.height - Math.max(8, Math.round((botY - topY) * 0.06))
            if (token.y < minY) {
                // Solo omitir clamp si el token viene lanzado desde afuera hacia adentro de la mesa (hacia abajo)
                if (token.isEnteringDesk && token.vy > 0) {
                    // Permitir ingreso
                } else {
                    token.y = minY
                    token.vy = Math.abs(token.vy) * effRestitution
                    token.vRot = -token.vRot * 0.4 + token.vx * 0.15
                    hadCollision = true
                    if (token.isEnteringDesk) token.isEnteringDesk = false
                }
            } else if (token.y > maxY) {
                // Solo omitir clamp si el token viene lanzado desde afuera hacia adentro de la mesa (hacia arriba)
                if (token.isEnteringDesk && token.vy < 0) {
                    // Permitir ingreso
                } else {
                    token.y = maxY
                    token.vy = -Math.abs(token.vy) * effRestitution
                    token.vRot = -token.vRot * 0.4 - token.vx * 0.15
                    hadCollision = true
                    if (token.isEnteringDesk) token.isEnteringDesk = false
                }
            }
        }

        // Colisión con hitbox del chasis/teclado de la estación
        if (root.hasStationObstacle && root.obstacleLeftAt && root.obstacleRightAt && root.obstacleBotY > root.obstacleTopY) {
            var obsT = root.obstacleTopY - root.obstacleMargin
            var obsB = root.obstacleBotY + root.obstacleMargin
            if (token.y < obsB && (token.y + token.height) > obsT) {
                var checkY = Math.max(root.obstacleTopY, Math.min(root.obstacleBotY, token.y + token.height * 0.5))
                var obsL = root.obstacleLeftAt(checkY) - root.obstacleMargin
                var obsR = root.obstacleRightAt(checkY) + root.obstacleMargin
                if ((token.x + token.width) > obsL && token.x < obsR) {
                    var overlapL = (token.x + token.width) - obsL
                    var overlapR = obsR - token.x
                    var overlapT = (token.y + token.height) - obsT
                    var overlapB = obsB - token.y
                    var minOv = Math.min(overlapL, overlapR, overlapT, overlapB)
                    if (minOv === overlapB) {
                        token.y = obsB
                        token.vy = Math.abs(token.vy) * effRestitution
                        token.vRot += token.vx * 0.15
                    } else if (minOv === overlapT) {
                        token.y = obsT - token.height
                        token.vy = -Math.abs(token.vy) * effRestitution
                        token.vRot -= token.vx * 0.15
                    } else if (minOv === overlapL) {
                        token.x = obsL - token.width
                        token.vx = -Math.abs(token.vx) * effRestitution
                        token.vRot -= token.vy * 0.15
                    } else {
                        token.x = obsR
                        token.vx = Math.abs(token.vx) * effRestitution
                        token.vRot += token.vy * 0.15
                    }
                    hadCollision = true
                }
            }
        }

        // Confinamiento horizontal contra los bordes laterales en perspectiva
        if (root.deskLeftAt && root.deskRightAt) {
            var curMinX = Math.round(root.deskLeftAt(token.y) + 10)
            var curMaxX = Math.round(root.deskRightAt(token.y) - token.width - 10)
            if (curMaxX > curMinX) {
                if (token.x < curMinX) {
                    // Solo omitir clamp si el token viene lanzado desde afuera hacia adentro de la mesa (hacia la derecha)
                    if (token.isEnteringDesk && token.vx > 0) {
                        // Permitir ingreso
                    } else {
                        token.x = curMinX
                        token.vx = Math.abs(token.vx) * effRestitution
                        token.vRot = -token.vRot * 0.4 + token.vy * 0.15
                        hadCollision = true
                        if (token.isEnteringDesk) token.isEnteringDesk = false
                    }
                } else if (token.x > curMaxX) {
                    // Solo omitir clamp si el token viene lanzado desde afuera hacia adentro de la mesa (hacia la izquierda)
                    if (token.isEnteringDesk && token.vx < 0) {
                        // Permitir ingreso
                    } else {
                        token.x = curMaxX
                        token.vx = -Math.abs(token.vx) * effRestitution
                        token.vRot = -token.vRot * 0.4 - token.vy * 0.15
                        hadCollision = true
                        if (token.isEnteringDesk) token.isEnteringDesk = false
                    }
                }

                // Si el proyectil/token ya cruzó completamente al interior de los límites de la mesa
                if (token.isEnteringDesk &&
                    token.x >= curMinX && token.x <= curMaxX &&
                    token.y >= minY && token.y <= maxY) {
                    token.isEnteringDesk = false
                }
            }
        }

        if (hadCollision && token.slingshotBounces && token.slingshotBounces > 0) {
            token.slingshotBounces--
        }
    }

    property real launchSeed: 1.0

    // Tirada física procedural de fichas sobre la mesa
    function launchTokensPhysics() {
        var tokens = root.getActiveTokens()
        if (tokens.length === 0) return

        root.launchSeed = (Date.now() % 10000) + Math.random() * 50

        var count = tokens.length
        var centerX = deskContainer.width / 2
        var deskH = Math.max(200, deskContainer.botY - deskContainer.topY)
        var launchY = deskContainer.botY - 15

        var anims = Theme.animationsEnabled && !GamemodeService.gamemodeActive
        if (!anims) {
            for (var k = 0; k < count; k++) {
                var tk = tokens[k]
                tk.x = tk.calculatedX
                tk.y = tk.calculatedY
                tk.tokenRotation = tk.targetRot
                tk.scale = 1.0
                tk.opacity = 1.0
                tk.vx = 0
                tk.vy = 0
                tk.vRot = 0
                tk.isPhysicsMoving = false
                tk.tossFinished = true
                tk.updateNormalizedPos()
            }
            return
        }

        for (var i = 0; i < count; i++) {
            var token = tokens[i]
            var normIdx = count > 1 ? (i / (count - 1.0)) : 0.5

            // Variabilidad pseudo-aleatoria orgánica para cada ficha
            var pseudoRand = Math.sin((i + 1) * 37.17 + root.launchSeed * 0.13)
            var pseudoRand2 = Math.cos((i + 1) * 59.23 + root.launchSeed * 0.17)

            var baseAngle = -130.0 + normIdx * 80.0 // Abanico de -130° a -50° hacia el interior de la mesa
            var angleDeg = baseAngle + pseudoRand * 14.0
            var rad = angleDeg * Math.PI / 180.0

            var baseSpeed = deskH * (2.1 + (1.0 - Math.abs(normIdx - 0.5) * 0.8))
            var speed = baseSpeed + pseudoRand2 * (deskH * 0.35)
            speed = Math.max(550, Math.min(1400, speed))

            var vx = speed * Math.cos(rad)
            var vy = speed * Math.sin(rad)
            var spin = (pseudoRand > 0 ? 1 : -1) * (180.0 + Math.abs(pseudoRand2) * 220.0)

            // Posición inicial distribuida en un arco simulando una mano arrojando las fichas
            var startX = Math.round(centerX - token.width / 2 + (i - (count - 1) / 2.0) * 18.0)
            var startY = Math.round(launchY + Math.abs(i - (count - 1) / 2.0) * 3.0)

            token.launch(startX, startY, vx, vy, spin)
        }

        physicsLoop.running = true
    }

    // Bucle de física sincronizado a VSync (se apaga automáticamente al reposar)
    FrameAnimation {
        id: physicsLoop
        running: false

        onTriggered: {
            var tokens = root.getActiveTokens()
            if (tokens.length === 0) {
                running = false
                return
            }

            var dt = Math.min(0.033, frameTime > 0 ? frameTime : 0.016)
            var subSteps = 6
            var subDt = dt / subSteps
            var linearFriction = Math.pow(0.942, subDt * 60)
            var angularFriction = Math.pow(0.92, subDt * 60)
            var restitution = 0.70
            var baseTokenRestitution = 0.76

            for (var step = 0; step < subSteps; step++) {
                // 1. Integración de movimiento y fricción
                for (var i = 0; i < tokens.length; i++) {
                    var t = tokens[i]
                    if (!t.isPhysicsMoving) continue

                    t.x += t.vx * subDt
                    t.y += t.vy * subDt
                    t.tokenRotation += t.vRot * subDt
                    t.vx *= linearFriction
                    t.vy *= linearFriction
                    t.vRot *= angularFriction

                    root.clampToken(t, restitution)
                }

                // 2. Colisión elástica círculo-círculo entre fichas
                for (var a = 0; a < tokens.length; a++) {
                    var ta = tokens[a]
                    // Un token siendo estirado en resortera fuera de la mesa no empuja fichas de la mesa
                    if (ta.isDragging && ta.isSlingshotActive) continue

                    var caX = ta.x + ta.width / 2
                    var caY = ta.y + ta.height / 2
                    var ra = ta.width * 0.44

                    for (var b = a + 1; b < tokens.length; b++) {
                        var tb = tokens[b]
                        if (tb.isDragging && tb.isSlingshotActive) continue
                        var cbX = tb.x + tb.width / 2
                        var cbY = tb.y + tb.height / 2
                        var rb = tb.width * 0.44

                        var dx = cbX - caX
                        var dy = cbY - caY
                        var distSq = dx * dx + dy * dy
                        var minDist = ra + rb

                        if (distSq < minDist * minDist) {
                            var dist = Math.sqrt(distSq)
                            if (dist < 0.001) {
                                var vDir = Math.hypot(ta.vx, ta.vy) > 10 ? Math.atan2(ta.vy, ta.vx) : 0
                                dx = Math.cos(vDir)
                                dy = Math.sin(vDir)
                                dist = 1.0
                            }
                            var nx = dx / dist
                            var ny = dy / dist
                            var overlap = minDist - dist

                            // Separación de cuerpos
                            if (ta.isDragging && !tb.isDragging) {
                                tb.x += nx * overlap
                                tb.y += ny * overlap
                                tb.isPhysicsMoving = true
                                root.clampToken(tb, restitution)
                            } else if (!ta.isDragging && tb.isDragging) {
                                ta.x -= nx * overlap
                                ta.y -= ny * overlap
                                ta.isPhysicsMoving = true
                                root.clampToken(ta, restitution)
                            } else {
                                ta.x -= nx * overlap * 0.5
                                ta.y -= ny * overlap * 0.5
                                tb.x += nx * overlap * 0.5
                                tb.y += ny * overlap * 0.5
                                ta.isPhysicsMoving = true
                                tb.isPhysicsMoving = true
                                root.clampToken(ta, restitution)
                                root.clampToken(tb, restitution)
                            }

                            // Intercambio elástico de momento
                            var rvx = tb.vx - ta.vx
                            var rvy = tb.vy - ta.vy
                            var velNormal = rvx * nx + rvy * ny

                            if (velNormal < 0) {
                                var isSuperBounce = (ta.slingshotBounces > 0 || tb.slingshotBounces > 0)
                                var currentTokenRestitution = isSuperBounce ? 0.92 : baseTokenRestitution
                                var impulse = -(1 + currentTokenRestitution) * velNormal / 2
                                if (ta.isDragging) {
                                    tb.vx += impulse * 2 * nx
                                    tb.vy += impulse * 2 * ny
                                    tb.isPhysicsMoving = true
                                } else if (tb.isDragging) {
                                    ta.vx -= impulse * 2 * nx
                                    ta.vy -= impulse * 2 * ny
                                    ta.isPhysicsMoving = true
                                } else {
                                    ta.vx -= impulse * nx
                                    ta.vy -= impulse * ny
                                    tb.vx += impulse * nx
                                    tb.vy += impulse * ny
                                }

                                if (ta.slingshotBounces > 0) ta.slingshotBounces--
                                if (tb.slingshotBounces > 0) tb.slingshotBounces--

                                // Transferencia de spin tangencial
                                var tx = -ny
                                var ty = nx
                                var relTangential = rvx * tx + rvy * ty
                                var spinTrans = relTangential * 0.2
                                ta.vRot += spinTrans
                                tb.vRot -= spinTrans
                            }
                        }
                    }
                }
            }

            // 3. Verificación de reposo
            var stillActive = false
            for (var k = 0; k < tokens.length; k++) {
                var tk = tokens[k]
                if (tk.isDragging) {
                    stillActive = true
                    continue
                }
                if (tk.isPhysicsMoving) {
                    if (Math.hypot(tk.vx, tk.vy) < 4.0 && Math.abs(tk.vRot) < 2.0) {
                        tk.vx = 0
                        tk.vy = 0
                        tk.vRot = 0
                        tk.isPhysicsMoving = false
                        tk.isEnteringDesk = false
                        tk.updateNormalizedPos()
                    } else {
                        stillActive = true
                    }
                }
            }

            if (!stillActive) {
                running = false
            }
        }
    }

    // ── Detección y Seguimiento Inercial de Ventana Hyprland ─────────────
    property bool windowShakeEnabled: true
    property real lastWinX: NaN
    property real lastWinY: NaN
    property real lastWinVx: 0.0
    property real lastWinVy: 0.0
    property real lastWinTime: 0.0
    property int winIdleCount: 0

    function applyWindowShakeImpulse(impX, impY) {
        var tokens = root.getActiveTokens()
        if (tokens.length === 0) return

        var anyWoken = false
        var impMag = Math.hypot(impX, impY)

        for (var i = 0; i < tokens.length; i++) {
            var tk = tokens[i]
            if (!tk || tk.isDragging || !tk.tossFinished) continue

            // Impulso inercial lineal
            tk.vx += impX
            tk.vy += impY

            // Límite de seguridad de velocidad por ficha
            var maxV = 1600.0
            var vMag = Math.hypot(tk.vx, tk.vy)
            if (vMag > maxV) {
                var scale = maxV / vMag
                tk.vx *= scale
                tk.vy *= scale
            }

            // Torque angular inducido por la sacudida y fricción asimétrica
            var pseudoRand = Math.sin((i + 1) * 23.45 + root.launchSeed)
            var torque = -impX * 0.08 + pseudoRand * impMag * 0.06
            tk.vRot += torque

            tk.isPhysicsMoving = true
            anyWoken = true
        }

        if (anyWoken) {
            root.startPhysics()
        }
    }

    function processWindowPos(text) {
        if (!text || text.length === 0) return
        var clients
        try {
            clients = JSON.parse(text)
        } catch(e) {
            return
        }
        if (!Array.isArray(clients)) return

        // Localizar qs-config en la lista de clientes de Hyprland
        var qsClient = null
        for (var i = 0; i < clients.length; i++) {
            var c = clients[i]
            if (c.initialTitle === "qs-config" || c.title === "qs-config") {
                qsClient = c
                break
            }
        }

        if (!qsClient || !qsClient.at || qsClient.at.length < 2) {
            root.lastWinX = NaN
            root.lastWinY = NaN
            root.lastWinVx = 0.0
            root.lastWinVy = 0.0
            root.winIdleCount = 10
            return
        }

        var curX = qsClient.at[0]
        var curY = qsClient.at[1]
        var now = Date.now()

        // Primera lectura o reinicio tras inactividad/desenfoque
        if (isNaN(root.lastWinX) || isNaN(root.lastWinY) || root.lastWinTime <= 0) {
            root.lastWinX = curX
            root.lastWinY = curY
            root.lastWinVx = 0.0
            root.lastWinVy = 0.0
            root.lastWinTime = now
            root.winIdleCount = 0
            return
        }

        var dt = (now - root.lastWinTime) / 1000.0
        if (dt < 0.015) return // Evitar cálculos espurios si el intervalo es demasiado pequeño

        var dx = curX - root.lastWinX
        var dy = curY - root.lastWinY
        var distMoved = Math.hypot(dx, dy)

        // Filtro de teletransportación (cambio de workspace o monitor sin arrastre)
        if (distMoved > 750) {
            root.lastWinX = curX
            root.lastWinY = curY
            root.lastWinVx = 0.0
            root.lastWinVy = 0.0
            root.lastWinTime = now
            root.winIdleCount = 0
            return
        }

        // Ventana quieta en este tick
        if (dx === 0 && dy === 0) {
            root.winIdleCount++
            // Desaceleración suave de la velocidad de ventana registrada
            root.lastWinVx *= 0.5
            root.lastWinVy *= 0.5
            if (Math.hypot(root.lastWinVx, root.lastWinVy) < 10) {
                root.lastWinVx = 0.0
                root.lastWinVy = 0.0
            }
            root.lastWinTime = now
            return
        }

        // La ventana se está moviendo
        root.winIdleCount = 0
        var curVx = dx / dt
        var curVy = dy / dt

        // Aceleración inercial efectiva (cambio de velocidad del marco de referencia)
        var dVx = curVx - root.lastWinVx
        var dVy = curVy - root.lastWinVy
        var accelMagnitude = Math.hypot(dVx, dVy)

        root.lastWinX = curX
        root.lastWinY = curY
        root.lastWinVx = curVx
        root.lastWinVy = curVy
        root.lastWinTime = now

        // Umbral de fricción estática: movimientos suaves y recolocaciones lentas no perturban las fichas
        var staticThreshold = 140.0 // px/s
        if (accelMagnitude < staticThreshold && Math.hypot(curVx, curVy) < 160.0) return

        // Coeficiente de transferencia inercial: dirección opuesta a la aceleración
        var transferCoeff = 0.55
        var maxImpulse = 950.0

        var impX = -Math.max(-maxImpulse, Math.min(maxImpulse, dVx * transferCoeff))
        var impY = -Math.max(-maxImpulse, Math.min(maxImpulse, dVy * transferCoeff))

        root.applyWindowShakeImpulse(impX, impY)
    }

    readonly property bool winTrackingEnabled: root.visible && ConfigAppState.visible && (ConfigAppState.activeModuleId === "thispc") && root.tokensReady && root.windowShakeEnabled
    property bool winTrackingActive: false

    onWinTrackingEnabledChanged: {
        if (winTrackingEnabled) {
            root.winIdleCount = 0
            root.winTrackingActive = true
            if (winTrackerProc.running) {
                winTrackerProc.running = false
            }
            winTrackerProc.running = true
        } else {
            root.winTrackingActive = false
            winTrackerProc.running = false
        }
    }

    Process {
        id: winTrackerProc
        command: ["hyprctl", "clients", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.visible || !ConfigAppState.visible) return
                root.processWindowPos(text)
            }
        }
    }

    Timer {
        id: winTrackerTimer
        interval: (root.winIdleCount < 5) ? 33 : 140
        repeat: true
        running: root.winTrackingActive && root.winTrackingEnabled
        onTriggered: {
            // Suspender el sondeo cuando la ventana permanece inmóvil durante 10 ticks sucesivos
            if (root.winIdleCount >= 10) {
                root.winTrackingActive = false
                return
            }
            if (winTrackerProc.running) {
                winTrackerProc.running = false
            }
            winTrackerProc.running = true
        }
    }

    Connections {
        target: HyprlandEvents
        function onWindowChanged() {
            // Despertar el rastreador reactivamente si la ventana cambia de posición o estado
            if (root.winTrackingEnabled) {
                root.winIdleCount = 0
                if (!root.winTrackingActive) {
                    root.winTrackingActive = true
                }
                if (winTrackerProc.running) {
                    winTrackerProc.running = false
                }
                winTrackerProc.running = true
            }
        }
    }

    Component.onDestruction: {
        root.winTrackingActive = false
        winTrackerProc.running = false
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
                text: I18n.t("config.about.pc_subtitle", "Especificaciones de hardware del sistema")
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily }
                visible: root.height > 380
            }
        }

        // ── Contenedor de la Mesa 2.5D ──────────────────────────────────
        Item {
            id: deskContainer
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: false

            onWidthChanged: root.syncTokensToDeskSize()
            onHeightChanged: root.syncTokensToDeskSize()

            // Clic en superficie vacía de la mesa deselecciona / desancla tooltip; doble clic vuelve a lanzar fichas
            MouseArea {
                anchors.fill: parent
                z: 0
                onClicked: root.activePinnedId = ""
                onDoubleClicked: root.launchTokensPhysics()
            }

            scale: root.deskScale
            opacity: root.deskOpacity
            y: root.deskOffsetY

            // Geometría adaptativa del trapecio en perspectiva
            readonly property real topY: Math.round(Math.max(36, Math.min(height * 0.27, height - 130)))
            readonly property real botY: Math.round(Math.max(topY + 95, height * 0.88))
            readonly property real bevelH: Math.round(Math.min(18, Math.max(10, height * 0.045)))
            readonly property real bevelTaper: Math.round(Math.min(14, Math.max(8, width * 0.025)))
            readonly property real topX1: Math.round(width * 0.15)
            readonly property real topX2: Math.round(width * 0.85)
            readonly property real botX1: Math.round(width * 0.03)
            readonly property real botX2: Math.round(width * 0.97)

            // Sombra ambiental proyectada por la mesa
            Rectangle {
                x: deskContainer.botX1 + deskContainer.bevelTaper + 6
                y: deskContainer.botY + deskContainer.bevelH
                width: (deskContainer.botX2 - deskContainer.bevelTaper) - (deskContainer.botX1 + deskContainer.bevelTaper) - 12
                height: 12
                radius: 6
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

                // Cara Superior (Superficie sólida y elegante del escritorio)
                ShapePath {
                    strokeColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                    strokeWidth: 1.5
                    fillColor: root.deskColor

                    startX: deskContainer.topX1
                    startY: deskContainer.topY
                    PathLine { x: deskContainer.topX2; y: deskContainer.topY }
                    PathLine { x: deskContainer.botX2; y: deskContainer.botY }
                    PathLine { x: deskContainer.botX1; y: deskContainer.botY }
                    PathLine { x: deskContainer.topX1; y: deskContainer.topY }
                }

                // Bisel Frontal Principal (Grosor 3D sólido de frente, línea inferior más estrecha por perspectiva)
                ShapePath {
                    strokeColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                    strokeWidth: 1
                    fillColor: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.06), 0.98)

                    startX: deskContainer.botX1
                    startY: deskContainer.botY
                    PathLine { x: deskContainer.botX2; y: deskContainer.botY }
                    PathLine { x: deskContainer.botX2 - deskContainer.bevelTaper; y: deskContainer.botY + deskContainer.bevelH }
                    PathLine { x: deskContainer.botX1 + deskContainer.bevelTaper; y: deskContainer.botY + deskContainer.bevelH }
                    PathLine { x: deskContainer.botX1; y: deskContainer.botY }
                }

                // Línea de arista frontal resaltada (brillo del borde)
                ShapePath {
                    strokeColor: Theme.accent
                    strokeWidth: 2
                    fillColor: "transparent"

                    startX: deskContainer.botX1
                    startY: deskContainer.botY
                    PathLine { x: deskContainer.botX2; y: deskContainer.botY }
                }
            }

            // ── Estación al Fondo: Monitor o Laptop 2.5D ─────────────────
            Item {
                id: stationContainer
                readonly property real screenH: Math.round(Math.min(84, Math.max(44, deskContainer.height * 0.185)))
                readonly property real screenW: Math.round(Math.round(screenH * root.monitorAspect) / 2) * 2
                width: Math.max(100, screenW + 20)
                height: root.isLaptop ? Math.round(screenH * 1.55) : Math.round(screenH * 1.32)
                x: (parent.width - width) / 2
                y: Math.max(6, deskContainer.topY - (root.isLaptop ? Math.round(screenH * 0.70) : (screenH + 4)))
                z: stationPinned ? 10000 : (monMa.containsMouse ? 3000 : 60)

                readonly property bool stationPinned: root.activePinnedId === "station"

                // ── Variante A: Monitor de Escritorio ────────────────────
                Item {
                    id: desktopMonitorView
                    visible: !root.isLaptop
                    anchors.fill: parent

                    // Sombra de contacto del pedestal sobre la mesa
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: -2
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(Math.round(stationContainer.screenW * 0.55), parent.width * 0.48)
                        height: Math.round(Math.max(5, stationContainer.screenH * 0.08))
                        radius: height / 2
                        color: Qt.rgba(0, 0, 0, 0.45)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            blurEnabled: true
                            blur: 0.65
                        }
                    }

                    // Pedestal en la mesa
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(Math.round(stationContainer.screenW * 0.48), parent.width * 0.45)
                        height: Math.round(Math.max(6, stationContainer.screenH * 0.10))
                        radius: height / 2
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.12, 0.95)
                        border.color: stationContainer.stationPinned ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                        border.width: 1
                    }
                    // Cuello del pedestal
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Math.round(Math.max(5, stationContainer.screenH * 0.08))
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.round(Math.max(8, stationContainer.screenH * 0.14))
                        height: Math.round(Math.max(14, stationContainer.screenH * 0.28))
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
                        radius: 6
                        color: "#0a0a0d"
                        border.color: stationContainer.stationPinned ? Theme.accent : (monMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.7) : Qt.rgba(1, 1, 1, 0.15))
                        border.width: stationContainer.stationPinned ? 2 : 1

                        // Pantalla interior con biseles finos negros y esquinas redondeadas concéntricas
                        ClippingRectangle {
                            id: monScreenArea
                            anchors.fill: parent
                            anchors.leftMargin: 3
                            anchors.rightMargin: 3
                            anchors.topMargin: 3
                            anchors.bottomMargin: 3
                            radius: 3.5
                            clip: true
                            color: "#06070a"

                            // Wallpaper del monitor actual en baja resolución
                            Image {
                                id: monWallpaperImg
                                anchors.fill: parent
                                source: root.currentWallpaperPath !== "" ? ((root.currentWallpaperPath.indexOf("://") !== -1 ? "" : "file://") + root.currentWallpaperPath) : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: true
                                smooth: true
                                mipmap: true
                                sourceSize: Qt.size(Math.round(stationContainer.screenW * 2), Math.round(stationContainer.screenH * 2))
                                visible: status === Image.Ready
                            }

                            // Reflejo diagonal sutil de vidrio
                            Rectangle {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: parent.height * 0.45
                                radius: 3.5
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, monMa.containsMouse ? 0.09 : 0.04) }
                                    GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.0) }
                                }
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
                        topLeftRadius: 6
                        topRightRadius: 6
                        bottomLeftRadius: 1
                        bottomRightRadius: 1
                        color: "#0a0a0d"
                        border.color: stationContainer.stationPinned ? Theme.accent : (monMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.7) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25))
                        border.width: stationContainer.stationPinned ? 2 : 1

                        // Cámara web en el marco superior
                        Rectangle {
                            anchors.top: parent.top
                            anchors.topMargin: 2
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 3; height: 3; radius: 1.5
                            color: Qt.rgba(0, 0, 0, 0.8)
                            z: 2
                        }

                        // Pantalla interior con bordes finos negros y esquinas redondeadas concéntricas
                        ClippingRectangle {
                            id: lapScreenArea
                            anchors.fill: parent
                            anchors.leftMargin: 3
                            anchors.rightMargin: 3
                            anchors.topMargin: 5
                            anchors.bottomMargin: 3
                            radius: 3.5
                            clip: true
                            color: "#06070a"

                            // Wallpaper del monitor actual en baja resolución
                            Image {
                                id: lapWallpaperImg
                                anchors.fill: parent
                                source: root.currentWallpaperPath !== "" ? ((root.currentWallpaperPath.indexOf("://") !== -1 ? "" : "file://") + root.currentWallpaperPath) : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: true
                                smooth: true
                                mipmap: true
                                sourceSize: Qt.size(Math.round(stationContainer.screenW * 2), Math.round(stationContainer.screenH * 2))
                                visible: status === Image.Ready
                            }

                            // Reflejo diagonal sutil
                            Rectangle {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: parent.height * 0.45
                                radius: 3.5
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, monMa.containsMouse ? 0.09 : 0.04) }
                                    GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.0) }
                                }
                            }
                        }
                    }

                    // Sombra de contacto de la base de la laptop en la mesa
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: -2
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: stationContainer.screenW + 14
                        height: Math.round(Math.max(6, stationContainer.screenH * 0.12))
                        radius: height / 2
                        color: Qt.rgba(0, 0, 0, 0.45)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            blurEnabled: true
                            blur: 0.65
                        }
                    }

                    // Base / Deck en perspectiva 2.5D con teclado y trackpad deformados en perspectiva
                    Shape {
                        id: lapBaseShape
                        anchors.top: lapScreen.bottom
                        anchors.topMargin: -1
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: stationContainer.screenW + 12
                        readonly property real taper: 6

                        // Proyecciones en perspectiva 2.5D calculadas paramétricamente
                        readonly property real kbY1: 3
                        readonly property real kbY2: Math.round(height * 0.53)
                        readonly property real kbX1: Math.round(taper + stationContainer.screenW * 0.07)
                        readonly property real kbX2: width - kbX1
                        readonly property real kbX3: Math.round(kbX1 - (kbY2 - kbY1) * (taper / height))
                        readonly property real kbX4: width - kbX3

                        readonly property real tpY1: Math.round(height * 0.58)
                        readonly property real tpY2: height - 3
                        readonly property real tpW1: Math.round(Math.max(22, stationContainer.screenW * 0.34))
                        readonly property real tpX1: Math.round((width - tpW1) / 2)
                        readonly property real tpX2: width - tpX1
                        readonly property real tpX3: Math.round(tpX1 - (tpY2 - tpY1) * (taper / height))
                        readonly property real tpX4: width - tpX3

                        // 1. Deck base de la laptop
                        ShapePath {
                            strokeColor: stationContainer.stationPinned ? Theme.accent : (monMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.7) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25))
                            strokeWidth: stationContainer.stationPinned ? 2 : 1.5
                            joinStyle: ShapePath.RoundJoin
                            fillColor: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.08), 0.95)

                            startX: lapBaseShape.taper
                            startY: 0
                            PathLine { x: lapBaseShape.width - lapBaseShape.taper; y: 0 }
                            PathLine { x: lapBaseShape.width; y: lapBaseShape.height - 2 }
                            PathQuad { x: lapBaseShape.width - 2; y: lapBaseShape.height; controlX: lapBaseShape.width; controlY: lapBaseShape.height }
                            PathLine { x: 2; y: lapBaseShape.height }
                            PathQuad { x: 0; y: lapBaseShape.height - 2; controlX: 0; controlY: lapBaseShape.height }
                            PathLine { x: lapBaseShape.taper; y: 0 }
                        }

                        // 2. Teclado deformado en perspectiva 2.5D
                        ShapePath {
                            strokeColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                            strokeWidth: 1
                            joinStyle: ShapePath.RoundJoin
                            fillColor: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.08), 0.90)

                            startX: lapBaseShape.kbX1
                            startY: lapBaseShape.kbY1
                            PathLine { x: lapBaseShape.kbX2; y: lapBaseShape.kbY1 }
                            PathLine { x: lapBaseShape.kbX4; y: lapBaseShape.kbY2 }
                            PathLine { x: lapBaseShape.kbX3; y: lapBaseShape.kbY2 }
                            PathLine { x: lapBaseShape.kbX1; y: lapBaseShape.kbY1 }
                        }

                        // 3. Trackpad deformado en perspectiva 2.5D
                        ShapePath {
                            strokeColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                            strokeWidth: 1
                            joinStyle: ShapePath.RoundJoin
                            fillColor: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 0.65)

                            startX: lapBaseShape.tpX1
                            startY: lapBaseShape.tpY1
                            PathLine { x: lapBaseShape.tpX2; y: lapBaseShape.tpY1 }
                            PathLine { x: lapBaseShape.tpX4; y: lapBaseShape.tpY2 }
                            PathLine { x: lapBaseShape.tpX3; y: lapBaseShape.tpY2 }
                            PathLine { x: lapBaseShape.tpX1; y: lapBaseShape.tpY1 }
                        }
                    }
                }

                // MouseArea interactivo para hover/clic en monitor o laptop
                MouseArea {
                    id: monMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activePinnedId = (root.activePinnedId === "station" ? "" : "station")
                }

                // Tooltip de Pantallas (debajo de la pantalla sobre la mesa, sin cortes)
                Item {
                    id: monTooltipContainer
                    visible: opacity > 0.001
                    z: stationContainer.stationPinned ? 10000 : 500
                    x: (parent.width - width) / 2
                    y: parent.height + 10
                    width: 250
                    height: monSpecCol.implicitHeight + 18

                    // Cálculo del punto de pivote más cercano al cursor al momento de abrirse
                    property int calculatedPivot: Item.Top

                    function computePivot() {
                        var cx = monMa.containsMouse ? monMa.mouseX : (stationContainer.width / 2)
                        var cy = monMa.containsMouse ? monMa.mouseY : (stationContainer.height / 2)
                        var relX = cx - monTooltipContainer.x
                        var relY = cy - monTooltipContainer.y
                        var w = monTooltipContainer.width
                        var h = monTooltipContainer.height

                        if (relY <= h * 0.25) {
                            if (relX < w * 0.35) return Item.TopLeft
                            if (relX > w * 0.65) return Item.TopRight
                            return Item.Top
                        } else if (relY >= h * 0.75) {
                            if (relX < w * 0.35) return Item.BottomLeft
                            if (relX > w * 0.65) return Item.BottomRight
                            return Item.Bottom
                        } else {
                            if (relX < w * 0.35) return Item.Left
                            if (relX > w * 0.65) return Item.Right
                            return Item.Center
                        }
                    }

                    Connections {
                        target: stationContainer
                        function onStationPinnedChanged() {
                            if (stationContainer.stationPinned) {
                                monTooltipContainer.calculatedPivot = monTooltipContainer.computePivot()
                            }
                        }
                    }
                    Connections {
                        target: monMa
                        function onContainsMouseChanged() {
                            if (monMa.containsMouse && !stationContainer.stationPinned) {
                                monTooltipContainer.calculatedPivot = monTooltipContainer.computePivot()
                            }
                        }
                    }

                    transformOrigin: calculatedPivot

                    property bool isExpanded: monMa.containsMouse || stationContainer.stationPinned

                    opacity: isExpanded ? 1.0 : 0.0
                    scale: isExpanded ? 1.0 : 0.001

                    Behavior on scale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        SpringAnimation {
                            spring:  10.00
                            damping: 0.65
                            mass:    1.00
                            epsilon: 0.005
                        }
                    }

                    Behavior on opacity {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation {
                            duration: monTooltipContainer.isExpanded ? 160 : 120
                            easing.type: Easing.OutCubic
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.08), 1.0)
                        border.color: stationContainer.stationPinned ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
                        border.width: stationContainer.stationPinned ? 1.5 : 1

                        layer.enabled: true
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: Qt.rgba(0, 0, 0, 0.5)
                            shadowBlur: 0.6
                            shadowVerticalOffset: 4
                        }

                        // Deshabilita hitboxes y absorbe todos los eventos de mouse de objetos por debajo
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            preventStealing: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onPressed: (mouse) => mouse.accepted = true
                            onReleased: (mouse) => mouse.accepted = true
                            onClicked: (mouse) => mouse.accepted = true
                            onDoubleClicked: (mouse) => mouse.accepted = true
                        }

                        ColumnLayout {
                            id: monSpecCol
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 4

                            TextEdit {
                                Layout.fillWidth: true
                                text: root.isLaptop ? I18n.t("config.about.laptop_screen", "Pantalla de Laptop") : I18n.t("config.about.displays", "Pantallas")
                                color: Theme.accent
                                readOnly: true
                                selectByMouse: stationContainer.stationPinned
                                activeFocusOnPress: stationContainer.stationPinned
                                wrapMode: TextEdit.NoWrap
                                font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay }
                                CustomTextCursor { selectedTextColor: Theme.accent }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    enabled: stationContainer.stationPinned
                                    cursorShape: stationContainer.stationPinned ? Qt.IBeamCursor : Qt.ArrowCursor
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton && sharedContextMenu) {
                                            sharedContextMenu.open(parent)
                                        }
                                    }
                                }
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
                                        out.push({ label: I18n.t("config.about.status", "Estado"), value: I18n.t("config.about.status_active", "Activo") })
                                    }
                                    return out
                                }
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Text {
                                        Layout.preferredWidth: 80
                                        text: modelData.label
                                        color: Theme.muted
                                        font { pixelSize: 10; family: Theme.fontFamily }
                                        elide: Text.ElideRight
                                    }
                                    TextEdit {
                                        Layout.fillWidth: true
                                        text: modelData.value
                                        color: Theme.text
                                        readOnly: true
                                        selectByMouse: stationContainer.stationPinned
                                        activeFocusOnPress: stationContainer.stationPinned
                                        wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                                        font { pixelSize: 10; family: Theme.fontFamilyMonospace }
                                        CustomTextCursor {}

                                        MouseArea {
                                            anchors.fill: parent
                                            acceptedButtons: Qt.RightButton
                                            enabled: stationContainer.stationPinned
                                            cursorShape: stationContainer.stationPinned ? Qt.IBeamCursor : Qt.ArrowCursor
                                            onClicked: (mouse) => {
                                                if (mouse.button === Qt.RightButton && sharedContextMenu) {
                                                    sharedContextMenu.open(parent)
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

            // ── Tokens de Hardware sobre la mesa (Íconos SVG puros) ─────
            Repeater {
                id: tokensRepeater
                model: root.deviceList

                delegate: ThisPCToken {
                    required property var modelData
                    required property int index

                    tokenId:          "token_" + index
                    pinned:           root.activePinnedId === ("token_" + index)
                    contextMenu:      sharedContextMenu
                    onTogglePin:      root.activePinnedId = (root.activePinnedId === ("token_" + index) ? "" : ("token_" + index))
                    onRequestPhysics: root.startPhysics()

                    tokenIcon:     modelData.icon
                    tokenTitle:    modelData.title
                    tokenSubtitle: modelData.type === "battery" ? root.liveBatterySubtitle : (modelData.subtitle || "")
                    tokenRows:     modelData.type === "battery" ? root.liveBatteryRows : (modelData.rows || [])
                    tokenIndex:    index
                    tossTrigger:   root.tokensReady

                    deskLeftFn:    root.deskLeftAt
                    deskRightFn:   root.deskRightAt
                    deskTopY:      deskContainer.topY
                    deskBotY:      deskContainer.botY
                    tokenSize:     root.responsiveTokenSize
                    deskColor:     root.deskColor

                    hasObstacle:   root.hasStationObstacle
                    obsTopY:       root.obstacleTopY
                    obsBotY:       root.obstacleBotY
                    obsMargin:     root.obstacleMargin
                    obsLeftFn:     root.obstacleLeftAt
                    obsRightFn:    root.obstacleRightAt

                    // Coordenadas iniciales base (sobreescritas dinámicamente por la física al reposar)
                    normU: root.scatterSlots[index % root.scatterSlots.length].u
                    normV: root.scatterSlots[index % root.scatterSlots.length].v
                    targetRot: root.scatterSlots[index % root.scatterSlots.length].rot
                }
            }

            Connections {
                target: tokensRepeater
                function onItemAdded(index, item) {
                    if (root.tokensReady && item && !item.tossFinished) {
                        Qt.callLater(root.launchTokensPhysics)
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
