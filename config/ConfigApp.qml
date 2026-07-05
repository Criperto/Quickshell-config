// ConfigApp.qml — Ventana de configuración centralizada.
//
// Patrón:
//   • Scope con IpcHandler (target "configApp": toggle/open/close/select).
//   • LazyLoader: la FloatingWindow vive solo cuando ConfigAppState.visible.
//   • Layout: header de usuario arriba del sidebar (260px) + content panel.
//   • Estética: levantada de Designs/kitchen-sink.qml (Theme pywal, mismo
//     radius/padding/colores). Sin hardcoding visual nuevo.

import "."
import ".."
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Widgets

Scope {
    id: root

    // ── Workspace-aware open/toggle ──────────────────────────────────────────
    // Usa Hyprland.toplevels + Hyprland.dispatch — sin Process, síncrono.
    // mismo ws + toggle → cierra. distinto ws → movetoworkspacesilent.
    IpcHandler {
        target: "configApp"
        function toggle(): void {
            if (!ConfigAppState.visible) { ConfigAppState.open(); return }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            var tls   = Hyprland.toplevels?.values ?? []
            for (var i = 0; i < tls.length; i++) {
                if (tls[i].title !== "qs-config") continue
                var tlWs = tls[i].workspace?.id ?? -1
                if (tlWs === curWs) { ConfigAppState.close(); return }
                // distinto workspace o cerrada externamente: recrear aquí
                ConfigAppState.close()
                reopenTimer.restart()
                return
            }
            // ventana cerrada externamente: recrear
            ConfigAppState.close()
            reopenTimer.restart()
        }
        function open(): void {
            if (!ConfigAppState.visible) { ConfigAppState.open(); return }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            var tls   = Hyprland.toplevels?.values ?? []
            for (var i = 0; i < tls.length; i++) {
                if (tls[i].title !== "qs-config") continue
                var tlWs = tls[i].workspace?.id ?? -1
                if (tlWs === curWs) return  // ya visible aquí, nada que hacer
                // distinto workspace: recrear aquí
                ConfigAppState.close()
                reopenTimer.restart()
                return
            }
            // ventana cerrada externamente: recrear
            ConfigAppState.close()
            reopenTimer.restart()
        }
        function close(): void                   { ConfigAppState.close() }
        function select(moduleId: string): void {
            if (!moduleId) {
                var ids = []
                var cats = ConfigRegistry.categories
                for (var i = 0; i < cats.length; i++) {
                    var mods = cats[i].modules
                    for (var j = 0; j < mods.length; j++)
                        ids.push(mods[j].id)
                }
                console.log("[configApp] módulos disponibles: " + ids.join(", "))
                return
            }
            if (!ConfigAppState.visible) { ConfigAppState.select(moduleId); return }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            var tls   = Hyprland.toplevels?.values ?? []
            for (var i = 0; i < tls.length; i++) {
                if (tls[i].title !== "qs-config") continue
                var tlWs = tls[i].workspace?.id ?? -1
                if (tlWs === curWs) { ConfigAppState.select(moduleId); return }
                root._pendingModuleId = moduleId
                ConfigAppState.close()
                reopenTimer.restart()
                return
            }
            ConfigAppState.select(moduleId)
        }
        function selectWifi(ssid: string, requiresPassword: bool): void {
            if (!ConfigAppState.visible) { ConfigAppState.selectWifi(ssid, requiresPassword); return }
            var curWs = Hyprland.focusedWorkspace?.id ?? -1
            var tls   = Hyprland.toplevels?.values ?? []
            for (var i = 0; i < tls.length; i++) {
                if (tls[i].title !== "qs-config") continue
                var tlWs = tls[i].workspace?.id ?? -1
                if (tlWs === curWs) { ConfigAppState.selectWifi(ssid, requiresPassword); return }
                root._pendingWifiSsid = ssid
                root._pendingWifiRequiresPassword = requiresPassword
                ConfigAppState.close()
                reopenTimer.restart()
                return
            }
            ConfigAppState.selectWifi(ssid, requiresPassword)
        }
    }

    // Linger 250ms para permitir animación de cierre (espejo OverviewApplet).
    property bool keepActive: false
    property string _pendingModuleId: ""
    property string _pendingWifiSsid: ""
    property bool   _pendingWifiRequiresPassword: false
    Timer {
        id: lingerTimer
        interval: 250
        repeat: false
        onTriggered: root.keepActive = false
    }
    // Reapertura tras cierre externo o cambio de workspace.
    Timer {
        id: reopenTimer
        interval: 290
        repeat: false
        onTriggered: {
            if (root._pendingModuleId !== "") {
                var mid = root._pendingModuleId
                root._pendingModuleId = ""
                ConfigAppState.select(mid)
            } else if (root._pendingWifiSsid !== "") {
                var ssid = root._pendingWifiSsid
                var req  = root._pendingWifiRequiresPassword
                root._pendingWifiSsid = ""
                root._pendingWifiRequiresPassword = false
                ConfigAppState.selectWifi(ssid, req)
            } else {
                ConfigAppState.open()
            }
        }
    }
    Connections {
        target: ConfigAppState
        function onVisibleChanged() {
            if (ConfigAppState.visible) {
                lingerTimer.stop()
                root.keepActive = true
            } else {
                lingerTimer.restart()
            }
        }
    }

    LazyLoader {
        id: loader
        active: root.keepActive

        FloatingWindow {
            id: win
            title: "qs-config"
            implicitWidth:  920
            implicitHeight: 620
            minimumSize:    Qt.size(697, 294)
            color: "transparent"
            visible: ConfigAppState.visible

            // ── Contenedor raíz ──────────────────────────────────────────
            Item {
                id: rootItem
                anchors.fill: parent
                focus: true

                Keys.onEscapePressed: ConfigAppState.close()

                // ── Card background (kitchen-sink L209-222) ──────────────
                Rectangle {
                    anchors.fill: parent
                    radius: 0
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Math.min(1, Theme.surface.hsvSaturation),
                                   Math.min(1, Theme.surface.hsvValue + 0.06),
                                   GamemodeService.gamemodeActive ? 1.0 : 0.90)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        shadowEnabled: true; shadowColor: "#B0000000"
                        shadowBlur: 0.7; shadowVerticalOffset: 10; shadowHorizontalOffset: 0
                    }
                }

                ClippingRectangle {
                    anchors.fill: parent
                    radius: 0
                    color: "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 14

                        // ════════════════════════════════════════════════
                        // SIDEBAR (260px)
                        // ════════════════════════════════════════════════
                        Rectangle {
                            Layout.preferredWidth: 260
                            Layout.fillHeight: true
                            radius: 12
                            color: Qt.hsva(Theme.surface.hsvHue,
                                           Math.min(1, Theme.surface.hsvSaturation),
                                           Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8

                                // ── Header usuario ───────────────────────
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 2
                                    Layout.bottomMargin: 4
                                    spacing: 10

                                    // Avatar (con fallback a inicial)
                                    Rectangle {
                                        width: 36; height: 36; radius: 18
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                                        border.width: 1

                                        Text {
                                            anchors.centerIn: parent
                                            text: UserInfo.initial
                                            color: Theme.accent
                                            font { pixelSize: 16; bold: true; family: Theme.fontFamilyDisplay }
                                            visible: avatarImg.status !== Image.Ready
                                        }

                                        ClippingRectangle {
                                            anchors.fill: parent
                                            radius: width / 2
                                            color: "transparent"
                                            visible: avatarImg.status === Image.Ready

                                            Image {
                                                id: avatarImg
                                                anchors.fill: parent
                                                source: UserInfo.avatarPath
                                                fillMode: Image.PreserveAspectCrop
                                                cache: false
                                                asynchronous: true
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: UserInfo.username
                                        color: Theme.text
                                        elide: Text.ElideRight
                                        font { pixelSize: 14; bold: true; family: Theme.fontFamily }
                                    }
                                }

                                // Separador
                                Rectangle {
                                    Layout.fillWidth: true; height: 1
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                }

                                // ── Lista de categorías ──────────────────
                                Flickable {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    contentHeight: catColumn.implicitHeight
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

                                    // Highlight deslizante (un solo rect para toda la lista)
                                    Rectangle {
                                        id: sidebarHighlight
                                        x: 0
                                        width: parent.width - 12
                                        height: 32
                                        radius: 8
                                        z: 0
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                        visible: ConfigAppState.activeModuleId !== ""
                                        property Item activeItem: null
                                        property bool animate: false
                                        y: {
                                            if (!activeItem) return 0;
                                            var py = activeItem.parent ? activeItem.parent.y : 0;
                                            return activeItem.y + py;
                                        }
                                        onActiveItemChanged: {
                                            if (activeItem !== null) {
                                                Qt.callLater(function() {
                                                    sidebarHighlight.animate = true
                                                })
                                            }
                                        }
                                        Behavior on y {
                                            enabled: !GamemodeService.gamemodeActive && (sidebarHighlight.animate)
                                            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                                        }
                                    }

                                    ColumnLayout {
                                        id: catColumn
                                        width: parent.width - 10
                                        spacing: 4
                                        z: 1

                                        Repeater {
                                            model: ConfigRegistry.categories

                                            delegate: ColumnLayout {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                spacing: 2

                                                // Header categoría
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    Layout.topMargin: 6
                                                    Layout.bottomMargin: 2
                                                    Layout.leftMargin: 4
                                                    spacing: 8

                                                    Image {
                                                        width: 14; height: 14
                                                        sourceSize: Qt.size(14,14)
                                                        source: Theme.iconsPath + modelData.icon
                                                        layer.enabled: true
                                                        layer.effect: MultiEffect {
                                                            colorization: 1.0
                                                            colorizationColor: Theme.accent
                                                        }
                                                    }
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.title
                                                        color: Theme.muted
                                                        font {
                                                            pixelSize: 10
                                                            bold: true
                                                            family: Theme.fontFamily
                                                            capitalization: Font.AllUppercase
                                                            letterSpacing: 1.2
                                                        }
                                                    }
                                                }

                                                // Submódulos
                                                Repeater {
                                                    model: modelData.modules

                                                    delegate: Rectangle {
                                                        id: modItem
                                                        required property var modelData
                                                        readonly property bool sel: ConfigAppState.activeModuleId === modelData.id

                                                        Layout.fillWidth: true
                                                        implicitHeight: 32
                                                        radius: 8
                                                        color: !modItem.sel && modHover.containsMouse
                                                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                                                            : "transparent"
                                                        Behavior on color {
                                                            enabled: !GamemodeService.gamemodeActive
                                                             ColorAnimation { duration: 80 } }
                                                        HoverHandler { id: modHover }

                                                        onSelChanged: {
                                                            if (sel) {
                                                                sidebarHighlight.activeItem = modItem
                                                            }
                                                        }
                                                        Component.onCompleted: {
                                                            if (sel) {
                                                                sidebarHighlight.activeItem = modItem
                                                            }
                                                        }

                                                        RowLayout {
                                                            anchors.fill: parent
                                                            anchors.leftMargin: 18
                                                            anchors.rightMargin: 10
                                                            spacing: 8

                                                            Text {
                                                                Layout.fillWidth: true
                                                                text: modItem.modelData.title
                                                                color: modItem.sel ? Theme.accent : Theme.text
                                                                elide: Text.ElideRight
                                                                font {
                                                                    pixelSize: 12
                                                                    bold: modItem.sel
                                                                    family: Theme.fontFamily
                                                                }
                                                                Behavior on color {
                                                                    enabled: !GamemodeService.gamemodeActive
                                                                     ColorAnimation { duration: 120 } }
                                                            }

                                                            Image {
                                                                width: 10; height: 10
                                                                sourceSize: Qt.size(10,10)
                                                                source: Theme.iconsPath + "chevron-right.svg"
                                                                opacity: modItem.sel || modHover.containsMouse ? 0.55 : 0
                                                                Behavior on opacity {
                                                                    enabled: !GamemodeService.gamemodeActive
                                                                     NumberAnimation { duration: 120 } }
                                                                layer.enabled: true
                                                                layer.effect: MultiEffect {
                                                                    colorization: 1.0
                                                                    colorizationColor: modItem.sel ? Theme.accent : Theme.text
                                                                }
                                                            }
                                                        }

                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: ConfigAppState.select(modItem.modelData.id)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ════════════════════════════════════════════════
                        // CONTENT PANEL
                        // ════════════════════════════════════════════════
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 12
                            color: Qt.hsva(Theme.surface.hsvHue,
                                           Math.min(1, Theme.surface.hsvSaturation),
                                           Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1

                            Loader {
                                id: contentLoader
                                anchors.fill: parent
                                anchors.margins: 14
                                readonly property var module: ConfigRegistry.findModule(ConfigAppState.activeModuleId)
                                sourceComponent: {
                                    if (!module) return emptyView
                                    if (module.view === "WallpaperManager") return wallpaperMgrComp
                                    if (module.view === "ThemeManager")     return themeMgrComp
                                    if (module.view === "AboutDistro")      return distroComp
                                    if (module.view === "AboutDotfiles")    return dotfilesComp
                                    if (module.view === "AboutThisPC")      return thispcComp
                                    if (module.view === "BluetoothManager") return btMgrComp
                                    if (module.view === "WifiManager")      return wifiMgrComp
                                    if (module.view === "AudioManager")     return audioMgrComp
                                    if (module.view === "DisplaysManager")  return displaysMgrComp
                                    if (module.view === "IconThemeManager") return iconThemeMgrComp
                                    if (module.view === "FontManager")      return fontMgrComp
                                    if (module.view === "EnergyManager")    return energyMgrComp
                                    if (module.view === "DateTimeManager")  return dateTimeMgrComp
                                    if (module.view === "LanguageManager")  return languageMgrComp
                                    if (module.view === "UsersManager")     return usersMgrComp
                                    if (module.view === "RecordingManager") return recordingMgrComp
                                    if (module.view === "ShortcutsManager") return shortcutsMgrComp
                                    return formComp
                                }
                            }
                        }
                    }
                }

                // ── Componentes para el Loader ────────────────────────────
                Component {
                    id: formComp
                    SchemaForm { moduleId: ConfigAppState.activeModuleId }
                }
                Component {
                    id: wallpaperMgrComp
                    WallpaperManager {}
                }
                Component {
                    id: themeMgrComp
                    ThemeManager {}
                }
                Component {
                    id: distroComp
                    AboutDistro {}
                }
                Component {
                    id: dotfilesComp
                    AboutDotfiles {}
                }
                Component {
                    id: thispcComp
                    AboutThisPC {}
                }
                Component {
                    id: btMgrComp
                    BluetoothManager {}
                }
                Component {
                    id: wifiMgrComp
                    WifiManager {}
                }
                Component {
                    id: audioMgrComp
                    AudioManager {}
                }
                Component {
                    id: displaysMgrComp
                    DisplaysManager {}
                }
                Component {
                    id: iconThemeMgrComp
                    IconThemeManager {}
                }
                Component {
                    id: fontMgrComp
                    FontManager {}
                }
                Component {
                    id: energyMgrComp
                    EnergyManager {}
                }
                Component {
                    id: dateTimeMgrComp
                    DateTimeManager {}
                }
                Component {
                    id: languageMgrComp
                    LanguageManager {}
                }
                Component {
                    id: usersMgrComp
                    UsersManager {}
                }
                Component {
                    id: recordingMgrComp
                    RecordingManager {}
                }
                Component {
                    id: shortcutsMgrComp
                    ShortcutsManager {}
                }
                Component {
                    id: emptyView
                    Item {
                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("config.app.select_module")
                            color: Theme.muted
                            font { pixelSize: 13; family: Theme.fontFamily }
                        }
                    }
                }
            }
        }
    }
}
