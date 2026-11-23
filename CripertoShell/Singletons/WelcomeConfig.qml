// WelcomeConfig.qml — Singleton de configuración del asistente de bienvenida.
// Lee ~/.config/cripertoshell/welcome.conf vía ConfigBinder.
// showOnBoot inicia en true (primer arranque) y pasa a false al completar o posponer.

pragma Singleton
import QtQuick
import Quickshell
import CripertoShell 1.0

Singleton {
    id: root

    readonly property var schema: [
        {
            header: I18n.t("welcome.config.header", "Bienvenida"),
            key: "showOnBoot",
            type: "bool",
            default: true,
            label: I18n.t("welcome.config.show_on_boot", "Mostrar asistente de bienvenida al iniciar"),
            comment: I18n.t("welcome.config.show_on_boot_comment", "Si está en true, abre el asistente al iniciar el shell y pasa a false al completarse")
        }
    ]

    property bool showOnBoot: true
    readonly property bool ready: !binder._loading

    function markCompleted() {
        if (root.showOnBoot) {
            root.showOnBoot = false;
            binder.saveConfig();
            binder.flushSave();
        }
    }

    ConfigBinder {
        id: binder
        target: root
        configName: "welcome"
    }
}
