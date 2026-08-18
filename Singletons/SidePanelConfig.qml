pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Singleton {
    id: root

    readonly property var schema: [
        {
            header: I18n.t("config.sidepanel.header_position", "Posición"),
            key: "position",
            type: "enum",
            default: "derecha",
            values: ["izquierda", "derecha"],
            labels: [
                I18n.t("config.sidepanel.position_left", "Izquierda"),
                I18n.t("config.sidepanel.position_right", "Derecha")
            ],
            label: I18n.t("config.sidepanel.position_title", "Posición del panel"),
            comment: I18n.t("config.sidepanel.position_comment", "Selecciona si el panel lateral se despliega desde el borde izquierdo o derecho de la pantalla.")
        },
        {
            header: I18n.t("config.sidepanel.header_appearance", "Apariencia"),
            key: "panelWidth",
            type: "int",
            min: 300,
            max: 600,
            default: 420,
            suffix: " px",
            label: I18n.t("config.sidepanel.panel_width", "Ancho del panel"),
            comment: I18n.t("config.sidepanel.panel_width_comment", "Ajusta el ancho del panel lateral en píxeles (300px a 600px).")
        },
        {
            key: "cornerRadius",
            type: "int",
            min: -1,
            max: 36,
            default: -1,
            syncFrom: "Hyprland",
            suffix: " px",
            label: I18n.t("config.sidepanel.corner_radius", "Radio de esquinas"),
            comment: I18n.t("config.sidepanel.corner_radius_comment", "Ajusta el redondeo del panel. Usa -1 para sincronizar dinámicamente con los bordes de ventana de Hyprland (o 0px a 36px).")
        },
        {
            key: "styleMode",
            type: "enum",
            default: "floating",
            values: ["normal", "floating"],
            labels: [
                I18n.t("config.sidepanel.style_mode_normal", "Pegado (Normal)"),
                I18n.t("config.sidepanel.style_mode_floating", "Con márgenes (Flotante)")
            ],
            label: I18n.t("config.sidepanel.style_mode_title", "Estilo del panel"),
            comment: I18n.t("config.sidepanel.style_mode_comment", "Elige si el panel lateral se muestra pegado al borde de pantalla o flotante con márgenes.")
        },
        {
            key: "customMargin",
            type: "int",
            min: -1,
            max: 40,
            default: -1,
            syncFrom: "MainPanel",
            showIf: "styleMode:floating",
            suffix: " px",
            label: I18n.t("config.sidepanel.custom_margin_title", "Margen del panel"),
            comment: I18n.t("config.sidepanel.custom_margin_comment", "Ajusta el margen alrededor del panel. Usa -1 para sincronizar dinámicamente con la barra flotante (o 0px a 40px).")
        },
        {
            key: "bgOpacity",
            type: "int",
            min: 0,
            max: 100,
            default: 85,
            suffix: " %",
            label: I18n.t("config.sidepanel.bg_opacity", "Opacidad del fondo"),
            comment: I18n.t("config.sidepanel.bg_opacity_comment", "Ajusta la transparencia del fondo del panel lateral (0% a 100%).")
        },
        {
            header: I18n.t("config.sidepanel.header_behavior", "Comportamiento y Animación"),
            key: "animationSpeed",
            type: "enum",
            default: "normal",
            values: ["fast", "normal", "smooth"],
            labels: [
                I18n.t("config.sidepanel.anim_speed_fast", "Rápida (180ms)"),
                I18n.t("config.sidepanel.anim_speed_normal", "Normal (300ms)"),
                I18n.t("config.sidepanel.anim_speed_smooth", "Suave (450ms)")
            ],
            label: I18n.t("config.sidepanel.anim_speed_title", "Velocidad de animación"),
            comment: I18n.t("config.sidepanel.anim_speed_comment", "Controla la velocidad de las animaciones de despliegue y morphing del panel.")
        },
        {
            header: I18n.t("config.sidepanel.header_tray", "Bandeja de Sistema"),
            key: "trayColumns",
            type: "enum",
            default: "4",
            values: ["3", "4", "5"],
            labels: ["3 Columnas", "4 Columnas", "5 Columnas"],
            label: I18n.t("config.sidepanel.tray_columns_title", "Columnas del System Tray"),
            comment: I18n.t("config.sidepanel.tray_columns_comment", "Cantidad de columnas en la cuadrícula de aplicaciones en segundo plano.")
        },
        {
            key: "trayTileSize",
            type: "int",
            min: 36,
            max: 56,
            default: 44,
            suffix: " px",
            label: I18n.t("config.sidepanel.tray_tile_size_title", "Tamaño de casilla del Tray"),
            comment: I18n.t("config.sidepanel.tray_tile_size_comment", "Tamaño cuadrado de los íconos de la bandeja de sistema (36px a 56px).")
        },
        {
            header: I18n.t("config.sidepanel.header_calendar", "Calendario"),
            key: "firstDayOfWeek",
            type: "enum",
            default: "monday",
            values: ["monday", "sunday"],
            labels: [
                I18n.t("config.sidepanel.first_day_monday", "Lunes"),
                I18n.t("config.sidepanel.first_day_sunday", "Domingo")
            ],
            label: I18n.t("config.sidepanel.first_day_title", "Primer día de la semana"),
            comment: I18n.t("config.sidepanel.first_day_comment", "Elige si la semana comienza en Lunes o Domingo en el calendario.")
        }
    ]

    property string position: "derecha"
    property int panelWidth: 420
    property int cornerRadius: -1
    property string styleMode: "floating"
    property int customMargin: -1
    property int bgOpacity: 85
    property string animationSpeed: "normal"
    property string trayColumns: "4"
    property int trayTileSize: 44
    property string firstDayOfWeek: "monday"

    readonly property int effectiveCornerRadius: {
        if (cornerRadius === -1) {
            return HyprlandConfig.rounding
        }
        return Math.max(0, cornerRadius)
    }

    readonly property int effectiveMargin: {
        if (styleMode !== "floating") return 0
        if (customMargin === -1) {
            return BarStyleConfig.barStyle === "floating" ? BarStyleConfig.floatingMargin : 0
        }
        return Math.max(0, customMargin)
    }

    readonly property real effectiveBgOpacity: GamemodeService.gamemodeActive ? 1.0 : (bgOpacity / 100.0)

    readonly property int animDuration: {
        if (animationSpeed === "fast") return 180
        if (animationSpeed === "smooth") return 420
        return 280
    }

    readonly property real springDamping: {
        if (animationSpeed === "fast") return 0.55
        if (animationSpeed === "smooth") return 0.35
        return 0.42
    }

    readonly property real lateralSpring: {
        if (animationSpeed === "fast") return 22.0
        if (animationSpeed === "smooth") return 9.0
        return 15.0
    }

    readonly property real lateralDamping: {
        if (animationSpeed === "fast") return 0.90
        if (animationSpeed === "smooth") return 0.78
        return 0.84
    }

    readonly property real lateralMass: {
        if (animationSpeed === "fast") return 0.65
        if (animationSpeed === "smooth") return 0.85
        return 0.75
    }

    ConfigBinder { target: root; configName: "sidepanel" }
}
