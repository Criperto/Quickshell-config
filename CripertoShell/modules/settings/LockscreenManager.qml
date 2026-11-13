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

    Component.onCompleted: {
        LockscreenConfig.refreshPresets()
    }

    // ── Invocaciones de Procesos Desacoplados ──────────────────────────────────
    function openEditor() {
        var qmlImport = (Quickshell.env("HOME") || "") + "/.config/quickshell:" + (Quickshell.env("HOME") || "") + "/.config"
        Quickshell.execDetached(["env", "-u", "QS_CONFIG_NAME", "QS_LOCK_EDIT=1", "QML_IMPORT_PATH=" + qmlImport, "qs", "-p", Quickshell.shellDir.toString().replace("file://", "") + "/modules/lockscreen/shell.qml"])
    }

    function startTest() {
        var qmlImport = (Quickshell.env("HOME") || "") + "/.config/quickshell:" + (Quickshell.env("HOME") || "") + "/.config"
        Quickshell.execDetached(["env", "-u", "QS_CONFIG_NAME", "QS_LOCK_TEST=1", "QML_IMPORT_PATH=" + qmlImport, "qs", "-p", Quickshell.shellDir.toString().replace("file://", "") + "/modules/lockscreen/shell.qml"])
    }

    function lockScreen() {
        Quickshell.execDetached(["loginctl", "lock-session"])
    }

    // ── Componentes Reutilizables de Interfaz ──────────────────────────────────

    // 1. Botón Estilizado Rectangular (Estilo Restaurar / Acción con feedback elástico)
    component StyledButton: Rectangle {
        id: sbtn
        property string text: ""
        property string iconSource: ""
        property color btnColor: Theme.accent
        signal clicked()

        implicitHeight: 32
        implicitWidth: Math.max(72, btnRow.implicitWidth + 28)
        radius: 8

        color: sbtnMouse.pressed
            ? Qt.hsva(sbtn.btnColor.hsvHue, sbtn.btnColor.hsvSaturation, sbtn.btnColor.hsvValue, 0.26)
            : sbtnHov.hovered
              ? Qt.hsva(sbtn.btnColor.hsvHue, sbtn.btnColor.hsvSaturation, sbtn.btnColor.hsvValue, 0.16)
              : Qt.hsva(sbtn.btnColor.hsvHue, sbtn.btnColor.hsvSaturation, sbtn.btnColor.hsvValue, 0.08)

        border.color: sbtnHov.hovered
            ? Qt.hsva(sbtn.btnColor.hsvHue, sbtn.btnColor.hsvSaturation, sbtn.btnColor.hsvValue, 0.45)
            : Qt.hsva(sbtn.btnColor.hsvHue, sbtn.btnColor.hsvSaturation, sbtn.btnColor.hsvValue, 0.22)
        border.width: 1

        scale: sbtnMouse.pressed ? 0.94 : (sbtnHov.hovered ? 1.02 : 1.0)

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

        HoverHandler { id: sbtnHov }

        MouseArea {
            id: sbtnMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: sbtn.clicked()
        }

        Row {
            id: btnRow
            anchors.centerIn: parent
            spacing: 6

            Image {
                visible: sbtn.iconSource !== ""
                width: 14; height: 14
                sourceSize: Qt.size(14, 14)
                source: sbtn.iconSource
                anchors.verticalCenter: parent.verticalCenter
                smooth: true
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: sbtn.btnColor
                }
            }

            Text {
                text: sbtn.text
                color: sbtn.btnColor
                anchors.verticalCenter: parent.verticalCenter
                font {
                    pixelSize: 12
                    bold: true
                    family: Theme.fontFamily
                }
            }
        }
    }

    // 2. Botón de Ícono Compacto Cuadrado con Tooltip (Editar / Borrar)
    component IconButton: Rectangle {
        id: ibtn
        property string iconSource: ""
        property color iconColor: Theme.text
        property string tooltipText: ""
        signal clicked()

        implicitWidth: 32
        implicitHeight: 32
        radius: 6

        color: ibtnMouse.pressed
            ? Qt.hsva(ibtn.iconColor.hsvHue, ibtn.iconColor.hsvSaturation, ibtn.iconColor.hsvValue, 0.22)
            : ibtnHov.hovered
              ? Qt.hsva(ibtn.iconColor.hsvHue, ibtn.iconColor.hsvSaturation, ibtn.iconColor.hsvValue, 0.14)
              : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)

        border.color: ibtnHov.hovered
            ? Qt.hsva(ibtn.iconColor.hsvHue, ibtn.iconColor.hsvSaturation, ibtn.iconColor.hsvValue, 0.35)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1

        scale: ibtnMouse.pressed ? 0.90 : (ibtnHov.hovered ? 1.08 : 1.0)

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

        HoverHandler { id: ibtnHov }

        MouseArea {
            id: ibtnMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: ibtn.clicked()
        }

        Image {
            anchors.centerIn: parent
            width: 16; height: 16
            sourceSize: Qt.size(16, 16)
            source: ibtn.iconSource
            smooth: true
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: ibtn.iconColor
            }
        }

        ToolTip {
            visible: ibtnHov.hovered && ibtn.tooltipText !== ""
            text: ibtn.tooltipText
            delay: 350
            padding: 6
            leftPadding: 10
            rightPadding: 10
            background: Rectangle {
                radius: 6
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.1, 0.95)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                border.width: 1
            }
            contentItem: Text {
                text: ibtn.tooltipText
                color: Theme.text
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeSmall
                }
            }
        }
    }

    // 3. Separador de Sección (idéntico a SchemaForm / WeatherManager)
    component FormHeader: ColumnLayout {
        id: hf
        property string title: ""
        Layout.fillWidth: true
        spacing: 0

        Item { Layout.fillWidth: true; height: 12 }

        Text {
            text: hf.title
            color: Theme.accent
            font {
                pixelSize: Theme.fontSizeBodySecondary
                bold: true
                family: Theme.fontFamily
                capitalization: Font.AllUppercase
                letterSpacing: 1.2
            }
        }

        Rectangle {
            Layout.fillWidth: true; height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }

        Item { Layout.fillWidth: true; height: 6 }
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

    // 5. Fila Booleana con Switch Líquido a la Derecha (FormBoolRow)
    component FormBoolRow: Rectangle {
        id: bf
        property string title: ""
        property string comment: ""
        property bool checked: false
        signal toggled()

        Layout.fillWidth: true
        implicitHeight: bf.comment !== "" ? 54 : 46
        radius: 8
        color: bfHov.hovered
            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.20)
            : "transparent"
        border.color: bfHov.hovered
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.width: 1

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }
        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }

        HoverHandler { id: bfHov }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: bf.toggled()
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 3

                Text {
                    text: bf.title
                    color: Theme.text
                    font {
                        pixelSize: Theme.fontSizeSubheading
                        bold: true
                        family: Theme.fontFamily
                    }
                }

                Text {
                    visible: bf.comment !== ""
                    text: bf.comment
                    color: Theme.muted
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    font {
                        pixelSize: Theme.fontSizeBodySecondary
                        family: Theme.fontFamily
                    }
                }
            }

            // Switch líquido elástico de SchemaForm
            Rectangle {
                id: swRect
                width: 40; height: 22; radius: 11
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                color: bf.checked
                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                    : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)

                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 200 }
                }

                Rectangle {
                    id: swThumb
                    width: swMouse.pressed ? 18 : 14
                    height: 14
                    radius: 7
                    color: Theme.text
                    anchors.verticalCenter: parent.verticalCenter
                    x: bf.checked ? parent.width - width - 4 : 4

                    Behavior on x {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 220; easing.type: Easing.OutBack }
                    }

                    Behavior on width {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                    }
                }

                MouseArea {
                    id: swMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bf.toggled()
                }
            }
        }
    }

    // ── Layout Principal ──────────────────────────────────────────────────────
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
            FormHeader {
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
            FormHeader {
                title: I18n.t("config.lockscreen.security_header", "Seguridad y Autenticación")
            }

            FormBoolRow {
                title: I18n.t("config.lockscreen.require_power_auth", "Requerir contraseña para acciones de energía")
                comment: I18n.t("config.lockscreen.require_power_auth_desc", "Solicitar confirmación de contraseña antes de apagar, reiniciar, suspender o cerrar sesión")
                checked: LockscreenConfig.requirePowerAuth
                onToggled: LockscreenConfig.requirePowerAuth = !LockscreenConfig.requirePowerAuth
            }

            // Sección: Fondo y Apariencia
            FormHeader {
                title: I18n.t("config.lockscreen.appearance_header", "Fondo y Apariencia")
            }

            FormBoolRow {
                title: I18n.t("config.lockscreen.blur_wallpaper", "Difuminar wallpapers")
                comment: I18n.t("config.lockscreen.blur_wallpaper_desc", "Difumina el fondo de pantalla en el lockscreen en todos los modos (desactiva el recorte de máscara)")
                checked: LockscreenConfig.blurWallpaper
                onToggled: LockscreenConfig.blurWallpaper = !LockscreenConfig.blurWallpaper
            }

            // Sección 3: Presets del Lockscreen
            FormHeader {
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
                            text: (LockscreenConfig.activePreset || "default") + " (" + I18n.t("config.lockscreen.active_badge", "✓ Activo") + ")"
                            color: Theme.accent
                            font {
                                pixelSize: Theme.fontSizeSmall
                                bold: true
                                family: Theme.fontFamily
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Botón para volver al preset por defecto si un preset personalizado está activo
                    StyledButton {
                        visible: LockscreenConfig.activePreset !== "default"
                        text: I18n.t("config.lockscreen.restore_default_preset", "Restaurar preset por defecto")
                        btnColor: Theme.warning
                        onClicked: LockscreenConfig.applyPreset("default")
                    }
                }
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
                        readonly property bool isDefault: presetName === "default"
                        readonly property bool isBuiltin: LockscreenConfig.isBuiltinPreset(presetName)
                        visible: !isDefault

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

                            // ── GRUPO IZQUIERDO: Ícono + Nombre + Flags (Anclados a la izquierda) ──
                            RowLayout {
                                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                                spacing: 10

                                // Ícono de carpeta / preset
                                Rectangle {
                                    implicitWidth: 34
                                    implicitHeight: 34
                                    radius: 6
                                    color: prow.isActive
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)

                                    Image {
                                        anchors.centerIn: parent
                                        width: 18; height: 18
                                        sourceSize: Qt.size(18, 18)
                                        source: Theme.iconsPath + "folder.svg"
                                        smooth: true
                                        layer.enabled: true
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

                            // ── ESPACIADOR EXPANSIVO CENTRAL ──
                            Item {
                                Layout.fillWidth: true
                            }

                            // ── GRUPO DERECHO: Botones (Anclados a la derecha) ──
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
