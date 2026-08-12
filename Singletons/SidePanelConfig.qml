pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Singleton {
    id: root

    readonly property var schema: [
        {
            key: "position",
            type: "enum",
            default: "derecha",
            values: ["izquierda", "derecha"],
            labels: [
                I18n.t("config.sidepanel.position.left", "Izquierda"),
                I18n.t("config.sidepanel.position.right", "Derecha")
            ],
            label: I18n.t("config.sidepanel.position.title", "Posición del panel"),
            comment: I18n.t("config.sidepanel.position.comment", "Selecciona si el panel lateral se despliega desde el borde izquierdo o derecho de la pantalla.")
        },
        {
            header: I18n.t("config.sidepanel.header_appearance", "Apariencia"),
            key: "bgOpacity",
            type: "int",
            min: 0,
            max: 100,
            default: 85,
            suffix: " %",
            label: I18n.t("config.sidepanel.bg_opacity", "Opacidad del fondo"),
            comment: I18n.t("config.sidepanel.bg_opacity_comment", "Ajusta la transparencia del fondo del panel lateral (0% a 100%).")
        }
    ]

    property string position: "derecha"
    property int bgOpacity: 85

    readonly property real effectiveBgOpacity: GamemodeService.gamemodeActive ? 1.0 : (bgOpacity / 100.0)

    ConfigBinder { target: root; configName: "sidepanel" }
}
