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
            values: ["derecha", "izquierda"],
            labels: [
                I18n.t("config.sidepanel.position.right", "Derecha"),
                I18n.t("config.sidepanel.position.left", "Izquierda")
            ],
            label: I18n.t("config.sidepanel.position.title", "Posición del panel"),
            comment: I18n.t("config.sidepanel.position.comment", "Selecciona si el panel lateral se despliega desde el borde derecho o izquierdo de la pantalla.")
        }
    ]

    property string position: "derecha"

    ConfigBinder { target: root; configName: "sidepanel" }
}
