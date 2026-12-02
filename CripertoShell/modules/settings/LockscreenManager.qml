// LockscreenManager.qml — Vista "Pantalla de bloqueo" para la Config App.
//
// Proporciona:
//   • 3 botones de acción rápida: Abrir editor, Iniciar una prueba y Bloquear pantalla.
//   • Switch para alternar la persistencia de requirePowerAuth en config/lockscreen.conf.
//   • Lista dinámica de presets con botones para Aplicar, Editar en editor y Borrar.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Item {
    id: root

    readonly property string _thumbsDir: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        var cfg = (xdg && xdg.trim() !== "") ? xdg.trim() : ((Quickshell.env("HOME") || "") + "/.config")
        return cfg + "/cripertoshell/presets/lockscreens/.thumbs"
    }
    property var _availableThumbs: ({})

    Process {
        id: cfgThumbsProc
        property var _tmp: ({})
        command: ["find", root._thumbsDir, "-maxdepth", "1", "-name", "*.png", "-printf", "%f\n"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var fn = String(line || "").trim()
                if (fn.endsWith(".png") && fn.length > 4) cfgThumbsProc._tmp[fn.slice(0, -4)] = true
            }
        }
        onExited: {
            root._availableThumbs = Object.assign({}, cfgThumbsProc._tmp)
            cfgThumbsProc._tmp = ({})
        }
    }

    Component.onCompleted: {
        LockscreenConfig.refreshPresets()
        cfgThumbsProc.running = true
    }

    Component.onDestruction: {
        cfgThumbsProc.running = false
    }

    // Invocaciones de Procesos Desacoplados
    function openEditor() {
        var qmlImport = (Quickshell.env("HOME") || "") + "/.config/quickshell:" + (Quickshell.env("HOME") || "") + "/.config"
        Quickshell.execDetached(["env", "-u", "QS_CONFIG_NAME", "QS_LOCK_EDIT=1", "QML_IMPORT_PATH=" + qmlImport, "qs", "-p", Quickshell.shellDir.toString().replace("file://", "") + "/modules/lockscreen/shell.qml"])
    }

    function startTest() {
        var qmlImport = (Quickshell.env("HOME") || "") + "/.config/quickshell:" + (Quickshell.env("HOME") || "") + "/.config"
        var cfgName = Quickshell.env("QS_CONFIG_NAME") || "CripertoShell"
        var shellFile = Quickshell.shellDir.toString().replace("file://", "") + "/modules/lockscreen/shell.qml"
        Quickshell.execDetached([
            "sh", "-c",
            "qs -c \"$1\" ipc call lockscreen test >/dev/null 2>&1 || exec env -u QS_CONFIG_NAME QS_LOCK_TEST=1 QML_IMPORT_PATH=\"$2\" qs -p \"$3\"",
            "_", cfgName, qmlImport, shellFile
        ])
    }

    function lockScreen() {
        Quickshell.execDetached(["loginctl", "lock-session"])
    }

    // Componentes Reutilizables de Interfaz

    // 1. Botón Estilizado Rectangular (Estilo base unificado)
    component StyledButton: SettingsActionButton {
        implicitHeight: 32
        fontSize: 12
        iconSize: 14
        horizontalPadding: 28
    }

    // 2. Botón de Ícono Compacto Cuadrado con Tooltip (Editar / Borrar)
    component IconButton: SettingsActionButton {
        property color iconColor: Theme.text
        btnColor: iconColor
        textColor: iconColor
        implicitWidth: 32
        implicitHeight: 32
        iconSize: 16
    }

    // 4. Tarjeta Interactiva de Acción Rápida
    component ActionCard: Rectangle {
        id: card
        property string title: ""
        property string description: ""
        property string actionText: ""
        property string iconSource: ""
        property color accentColor: Theme.accent
        signal clicked()

        Layout.fillWidth: true
        implicitHeight: cardContent.implicitHeight + 24
        radius: 10
        color: cardMouse.pressed
            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.40)
            : cardHov.hovered
              ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.25)
              : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.12)

        border.color: cardHov.hovered
            ? Qt.hsva(card.accentColor.hsvHue, card.accentColor.hsvSaturation, card.accentColor.hsvValue, 0.40)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.width: 1

        scale: cardMouse.pressed ? 0.985 : 1.0

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }
        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
        }

        HoverHandler { id: cardHov }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: card.clicked()
        }

        RowLayout {
            id: cardContent
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 14

            // Ícono ilustrativo en contenedor
            Rectangle {
                width: 42; height: 42; radius: 8
                Layout.alignment: Qt.AlignVCenter
                color: Qt.hsva(card.accentColor.hsvHue, card.accentColor.hsvSaturation, card.accentColor.hsvValue, 0.15)
                border.color: Qt.hsva(card.accentColor.hsvHue, card.accentColor.hsvSaturation, card.accentColor.hsvValue, 0.25)
                border.width: 1

                Image {
                    anchors.centerIn: parent
                    width: 22; height: 22
                    sourceSize: Qt.size(22, 22)
                    source: card.iconSource
                    smooth: true
                    mipmap: true
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: card.accentColor
                    }
                }
            }

            // Textos informativos
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 3

                Text {
                    text: card.title
                    color: Theme.text
                    font {
                        pixelSize: Theme.fontSizeSubheading
                        bold: true
                        family: Theme.fontFamily
                    }
                }

                Text {
                    text: card.description
                    color: Theme.muted
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    font {
                        pixelSize: Theme.fontSizeBodySecondary
                        family: Theme.fontFamily
                    }
                }
            }

            // Botón de acción con estilo rectangular refinado
            StyledButton {
                Layout.alignment: Qt.AlignVCenter
                text: card.actionText
                btnColor: card.accentColor
                onClicked: card.clicked()
            }
        }
    }

    // Layout Principal
    Flickable {
        id: scroll
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 36
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 10
            anchors.rightMargin: 10 + vbar.reservedSpace
            spacing: 12

            // Cabecera del Módulo
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                spacing: 4

                Text {
                    text: I18n.t("config.lockscreen.title", "Pantalla de bloqueo")
                    color: Theme.text
                    font {
                        pixelSize: 22
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }

                Text {
                    text: I18n.t("config.lockscreen.subtitle", "Personalización visual, pruebas y autenticación de energía")
                    color: Theme.muted
                    font {
                        pixelSize: Theme.fontSizeBodySecondary
                        family: Theme.fontFamily
                    }
                }
            }

            // Sección 1: Acciones Rápidas
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6; titlePixelSize: Theme.fontSizeBodySecondary
                title: I18n.t("config.lockscreen.actions_header", "Acciones rápidas")
            }

            ActionCard {
                title: I18n.t("config.lockscreen.open_editor", "Abrir editor")
                description: I18n.t("config.lockscreen.open_editor_desc", "Inicia el entorno visual para personalizar y posicionar elementos del lockscreen")
                actionText: I18n.t("config.lockscreen.open_btn", "Lanzar")
                iconSource: Theme.iconsPath + "edit.svg"
                accentColor: Theme.accent
                onClicked: root.openEditor()
            }

            ActionCard {
                title: I18n.t("config.lockscreen.start_test", "Iniciar una prueba")
                description: I18n.t("config.lockscreen.start_test_desc", "Prueba el lockscreen en modo overlay sin bloquear la sesión (Escape para salir)")
                actionText: I18n.t("config.lockscreen.test_btn", "Probar")
                iconSource: Theme.iconsPath + "play.svg"
                accentColor: Theme.success
                onClicked: root.startTest()
            }

            ActionCard {
                title: I18n.t("config.lockscreen.lock_screen", "Bloquear pantalla")
                description: I18n.t("config.lockscreen.lock_screen_desc", "Bloquea la sesión inmediatamente mediante el protocolo seguro de Wayland")
                actionText: I18n.t("config.lockscreen.lock_btn", "Bloquear")
                iconSource: Theme.iconsPath + "lock.svg"
                accentColor: Theme.warning
                onClicked: root.lockScreen()
            }

            // Sección 2: Seguridad y Autenticación
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6; titlePixelSize: Theme.fontSizeBodySecondary
                title: I18n.t("config.lockscreen.security_header", "Seguridad y Autenticación")
            }

            SettingsRow {
                hoverHighlight: true
                clickable: true
                title: I18n.t("config.lockscreen.require_power_auth", "Requerir contraseña para acciones de energía")
                comment: I18n.t("config.lockscreen.require_power_auth_desc", "Solicitar confirmación de contraseña antes de apagar, reiniciar, suspender o cerrar sesión")
                onClicked: LockscreenConfig.requirePowerAuth = !LockscreenConfig.requirePowerAuth
                SettingsSwitch {
                    elastic: true
                    checked: LockscreenConfig.requirePowerAuth
                    onToggled: LockscreenConfig.requirePowerAuth = !LockscreenConfig.requirePowerAuth
                }
            }

            SettingsRow {
                hoverHighlight: true
                clickable: true
                title: I18n.t("config.lockscreen.enable_fingerprint", "Desbloqueo con huella dactilar")
                comment: I18n.t("config.lockscreen.enable_fingerprint_desc", "Usar fprintd en paralelo a la contraseña si hay un lector y dedos registrados")
                onClicked: LockscreenConfig.enableFingerprint = !LockscreenConfig.enableFingerprint
                SettingsSwitch {
                    elastic: true
                    checked: LockscreenConfig.enableFingerprint
                    onToggled: LockscreenConfig.enableFingerprint = !LockscreenConfig.enableFingerprint
                }
            }

            SettingsRow {
                hoverHighlight: true
                clickable: true
                title: I18n.t("config.lockscreen.allow_notif_dismiss", "Permitir borrar notificaciones bloqueado")
                comment: I18n.t("config.lockscreen.allow_notif_dismiss_desc", "Habilita deslizar o usar el botón X para descartar notificaciones sin desbloquear")
                onClicked: LockscreenConfig.allowNotifDismissOnLock = !LockscreenConfig.allowNotifDismissOnLock
                SettingsSwitch {
                    elastic: true
                    checked: LockscreenConfig.allowNotifDismissOnLock
                    onToggled: LockscreenConfig.allowNotifDismissOnLock = !LockscreenConfig.allowNotifDismissOnLock
                }
            }

            SettingsSegmentedPicker {
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                title: I18n.t("config.lockscreen.notif_privacy_mode", "Privacidad de notificaciones en lockscreen")
                currentValue: LockscreenConfig.notifPrivacyMode || "hide_body"
                options: [
                    { "value": "full",       "label": I18n.t("config.lockscreen.notif_priv_full", "Completa") },
                    { "value": "hide_body",  "label": I18n.t("config.lockscreen.notif_priv_hide_body", "Ocultar contenido") },
                    { "value": "count_only", "label": I18n.t("config.lockscreen.notif_priv_count", "Privacidad máxima") }
                ]
                onSelected: val => { LockscreenConfig.notifPrivacyMode = val }
            }

            SettingsRow {
                hoverHighlight: true
                clickable: true
                title: I18n.t("config.lockscreen.idle_dpms_enabled", "Atenuar y apagar pantalla al estar bloqueado")
                comment: I18n.t("config.lockscreen.idle_dpms_enabled_desc", "Atenúa el lockscreen y apaga los monitores por DPMS tras inactividad")
                onClicked: LockscreenConfig.lockIdleDpmsEnabled = !LockscreenConfig.lockIdleDpmsEnabled
                SettingsSwitch {
                    elastic: true
                    checked: LockscreenConfig.lockIdleDpmsEnabled
                    onToggled: LockscreenConfig.lockIdleDpmsEnabled = !LockscreenConfig.lockIdleDpmsEnabled
                }
            }

            SettingsSlider {
                visible: LockscreenConfig.lockIdleDpmsEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.lockscreen.idle_dim_seconds", "Espera para atenuar (s)")
                value: LockscreenConfig.lockIdleDimSeconds
                minVal: 0
                maxVal: 600
                stepSize: 5
                suffix: " s"
                onMoved: newVal => LockscreenConfig.lockIdleDimSeconds = Math.round(newVal)
            }

            SettingsSlider {
                visible: LockscreenConfig.lockIdleDpmsEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.lockscreen.idle_dpms_seconds", "Espera para apagar pantalla (DPMS)")
                value: LockscreenConfig.lockIdleDpmsSeconds
                minVal: 5
                maxVal: 1800
                stepSize: 5
                suffix: " s"
                onMoved: newVal => LockscreenConfig.lockIdleDpmsSeconds = Math.round(newVal)
            }

            // Sección: Fondo y Apariencia
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6; titlePixelSize: Theme.fontSizeBodySecondary
                title: I18n.t("config.lockscreen.appearance_header", "Fondo y Apariencia")
            }

            SettingsRow {
                hoverHighlight: true
                clickable: true
                title: I18n.t("config.lockscreen.blur_wallpaper", "Difuminar wallpapers")
                comment: I18n.t("config.lockscreen.blur_wallpaper_desc", "Difumina el fondo de pantalla en el lockscreen en todos los modos (desactiva el recorte de máscara)")
                onClicked: LockscreenConfig.blurWallpaper = !LockscreenConfig.blurWallpaper
                SettingsSwitch {
                    elastic: true
                    checked: LockscreenConfig.blurWallpaper
                    onToggled: LockscreenConfig.blurWallpaper = !LockscreenConfig.blurWallpaper
                }
            }

            // Sección 3: Presets del Lockscreen
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6; titlePixelSize: Theme.fontSizeBodySecondary
                title: I18n.t("config.lockscreen.presets_header", "Presets del Lockscreen")
            }

            Text {
                text: I18n.t("config.lockscreen.presets_desc", "Administra, edita y aplica configuraciones guardadas")
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font {
                    pixelSize: Theme.fontSizeBodySecondary
                    family: Theme.fontFamily
                }
            }

            // Indicador de Preset Activo y Reversión a Default
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 48
                radius: 8
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.15)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Text {
                        text: I18n.t("config.lockscreen.active_preset_label", "Preset en uso:")
                        color: Theme.muted
                        font {
                            pixelSize: Theme.fontSizeBodySecondary
                            family: Theme.fontFamily
                        }
                    }

                    Rectangle {
                        implicitWidth: curBadgeTxt.implicitWidth + 14
                        implicitHeight: 22
                        radius: 11
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        border.width: 1

                        Text {
                            id: curBadgeTxt
                            anchors.centerIn: parent
                            text: LockscreenConfig.getPresetDisplayName(LockscreenConfig.activePreset) + " (" + I18n.t("config.lockscreen.active_badge", "✓ Activo") + ")"
                            color: Theme.accent
                            font {
                                pixelSize: Theme.fontSizeSmall
                                bold: true
                                family: Theme.fontFamily
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }
                }
            }

            // Presets Predeterminados (Built-in Templates)
            SettingsHeader {
                topSpacing: 6; bottomSpacing: 2; titlePixelSize: Theme.fontSizeSmall
                title: I18n.t("lockscreen.editor.presets_ui.builtin_section", "Presets Predeterminados")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: LockscreenConfig.builtinPresets

                    delegate: Rectangle {
                        id: brow
                        readonly property string presetName: modelData
                        readonly property bool isActive: LockscreenConfig.activePreset === presetName

                        Layout.fillWidth: true
                        implicitHeight: 50
                        radius: 8
                        color: browHov.hovered
                            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.25)
                            : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.12)
                        border.color: brow.isActive
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                            : (browHov.hovered
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06))
                        border.width: 1

                        HoverHandler { id: browHov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 12

                            RowLayout {
                                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                                spacing: 10

                                Rectangle {
                                    implicitWidth: 48
                                    implicitHeight: 28
                                    radius: 6
                                    color: brow.isActive
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                    border.color: brow.isActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : "transparent"
                                    border.width: 1

                                    Image {
                                        anchors.centerIn: parent
                                        width: 16; height: 16
                                        sourceSize: Qt.size(16, 16)
                                        source: Theme.iconsPath + (brow.presetName === "default_classic" ? "watch.svg" : "wallpaper.svg")
                                        smooth: true
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: brow.isActive ? Theme.accent : Theme.muted
                                        }
                                    }
                                }

                                Text {
                                    text: LockscreenConfig.getBuiltinDisplayName(brow.presetName)
                                    color: brow.isActive ? Theme.accent : Theme.text
                                    font {
                                        pixelSize: Theme.fontSizeSubheading
                                        bold: true
                                        family: Theme.fontFamily
                                    }
                                }

                                Rectangle {
                                    visible: brow.isActive
                                    implicitWidth: bActiveBadgeTxt.implicitWidth + 12
                                    implicitHeight: 20
                                    radius: 10
                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                    border.width: 1

                                    Text {
                                        id: bActiveBadgeTxt
                                        anchors.centerIn: parent
                                        text: I18n.t("config.lockscreen.active_badge", "✓ Activo")
                                        color: Theme.accent
                                        font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            RowLayout {
                                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                spacing: 8

                                StyledButton {
                                    visible: !brow.isActive
                                    text: I18n.t("config.lockscreen.apply_preset", "Aplicar")
                                    btnColor: Theme.accent
                                    onClicked: LockscreenConfig.applyPreset(brow.presetName)
                                }

                                IconButton {
                                    iconSource: Theme.iconsPath + "content-copy.svg"
                                    iconColor: Theme.text
                                    tooltipText: I18n.t("lockscreen.editor.presets_ui.clone_editable_btn", "Guardar copia editable")
                                    onClicked: LockscreenConfig.cloneBuiltinPreset(brow.presetName, true)
                                }

                                IconButton {
                                    iconSource: Theme.iconsPath + "edit.svg"
                                    iconColor: Theme.text
                                    tooltipText: I18n.t("config.lockscreen.edit_preset_tip", "Editar preset en lockscreen editor")
                                    onClicked: {
                                        var qmlImport = (Quickshell.env("HOME") || "") + "/.config/quickshell:" + (Quickshell.env("HOME") || "") + "/.config"
                                        Quickshell.execDetached([
                                            "env",
                                            "-u", "QS_CONFIG_NAME",
                                            "QS_LOCK_EDIT=1",
                                            "QS_LOCK_PRESET=" + brow.presetName,
                                            "QML_IMPORT_PATH=" + qmlImport,
                                            "qs",
                                            "-p",
                                            Quickshell.shellDir.toString().replace("file://", "") + "/modules/lockscreen/shell.qml"
                                        ])
                                    }
                                }
                            }
                        }
                    }
                }
            }

            SettingsHeader {
                topSpacing: 6; bottomSpacing: 2; titlePixelSize: Theme.fontSizeSmall
                title: I18n.t("lockscreen.editor.presets_ui.saved_section", "Presets Guardados")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    visible: LockscreenConfig.availablePresets.length === 0
                    text: I18n.t("config.lockscreen.no_custom_presets", "No hay presets personalizados guardados")
                    color: Theme.muted
                    font {
                        pixelSize: Theme.fontSizeBodySecondary
                        family: Theme.fontFamily
                    }
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                }

                Repeater {
                    model: LockscreenConfig.availablePresets

                    delegate: Rectangle {
                        id: prow
                        readonly property string presetName: modelData
                        readonly property bool isActive: LockscreenConfig.activePreset === presetName
                        readonly property bool isBuiltin: LockscreenConfig.isBuiltinPreset(presetName)
                        visible: !isBuiltin

                        Layout.fillWidth: true
                        implicitHeight: 52
                        radius: 8
                        color: prowHov.hovered
                            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.25)
                            : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.12)
                        border.color: prow.isActive
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                            : (prowHov.hovered
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06))
                        border.width: 1

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 150 }
                        }
                        Behavior on border.color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 150 }
                        }

                        HoverHandler { id: prowHov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 12

                            // GRUPO IZQUIERDO: Ícono + Nombre + Flags (Anclados a la izquierda)
                            RowLayout {
                                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                                spacing: 10

                                // Miniatura de preset o ícono fallback
                                Rectangle {
                                    implicitWidth: 48
                                    implicitHeight: 28
                                    radius: 6
                                    clip: true
                                    color: prow.isActive
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                    border.color: prow.isActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : "transparent"
                                    border.width: 1

                                    readonly property bool hasThumb: Boolean(root._availableThumbs && root._availableThumbs[prow.presetName])
                                    readonly property string thumbUri: hasThumb
                                        ? ("file://" + root._thumbsDir + "/" + prow.presetName + ".png")
                                        : ""

                                    Image {
                                        id: cfgThumbImg
                                        anchors.fill: parent
                                        visible: parent.hasThumb && status === Image.Ready
                                        source: parent.thumbUri
                                        sourceSize: Qt.size(160, 90)
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: false
                                        smooth: true
                                    }

                                    Image {
                                        anchors.centerIn: parent
                                        visible: !parent.hasThumb || cfgThumbImg.status !== Image.Ready
                                        width: 16; height: 16
                                        sourceSize: Qt.size(16, 16)
                                        source: Theme.iconsPath + "folder.svg"
                                        smooth: true
                                        layer.enabled: visible
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: prow.isActive ? Theme.accent : Theme.muted
                                        }
                                    }
                                }

                                // Nombre del preset
                                Text {
                                    text: prow.presetName
                                    color: prow.isActive ? Theme.accent : Theme.text
                                    font {
                                        pixelSize: Theme.fontSizeSubheading
                                        bold: true
                                        family: Theme.fontFamily
                                    }
                                }

                                // Badge de Activo
                                Rectangle {
                                    visible: prow.isActive
                                    implicitWidth: activeBadgeTxt.implicitWidth + 12
                                    implicitHeight: 20
                                    radius: 10
                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                    border.width: 1

                                    Text {
                                        id: activeBadgeTxt
                                        anchors.centerIn: parent
                                        text: I18n.t("config.lockscreen.active_badge", "✓ Activo")
                                        color: Theme.accent
                                        font {
                                            pixelSize: 10
                                            bold: true
                                            family: Theme.fontFamily
                                        }
                                    }
                                }
                            }

                            // Espaciador expansivo central
                            Item {
                                Layout.fillWidth: true
                            }

                            // GRUPO DERECHO: Botones (Anclados a la derecha)
                            RowLayout {
                                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                spacing: 8

                                // Botón "Aplicar" (solo visible si no está activo)
                                StyledButton {
                                    visible: !prow.isActive
                                    text: I18n.t("config.lockscreen.apply_preset", "Aplicar")
                                    btnColor: Theme.accent
                                    onClicked: LockscreenConfig.applyPreset(prow.presetName)
                                }

                                // Botón "Editar" (abre el editor con QS_LOCK_EDIT=1 QS_LOCK_PRESET=<name>)
                                IconButton {
                                    iconSource: Theme.iconsPath + "edit.svg"
                                    iconColor: Theme.text
                                    tooltipText: I18n.t("config.lockscreen.edit_preset_tip", "Editar preset en lockscreen editor")
                                    onClicked: {
                                        var qmlImport = (Quickshell.env("HOME") || "") + "/.config/quickshell:" + (Quickshell.env("HOME") || "") + "/.config"
                                        Quickshell.execDetached([
                                            "env",
                                            "-u", "QS_CONFIG_NAME",
                                            "QS_LOCK_EDIT=1",
                                            "QS_LOCK_PRESET=" + prow.presetName,
                                            "QML_IMPORT_PATH=" + qmlImport,
                                            "qs",
                                            "-p",
                                            Quickshell.shellDir.toString().replace("file://", "") + "/modules/lockscreen/shell.qml"
                                        ])
                                    }
                                }

                                // Botón "Borrar" (visible solo si no es un preset base integrado)
                                IconButton {
                                    visible: !prow.isBuiltin
                                    iconSource: Theme.iconsPath + "delete.svg"
                                    iconColor: Theme.danger
                                    tooltipText: I18n.t("config.lockscreen.delete_preset_tip", "Eliminar preset")
                                    onClicked: {
                                        LockscreenConfig.deletePreset(prow.presetName)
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
