import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

// WelcomeShellPage.qml — Página 3: ajustes básicos de Quickshell reutilizando SchemaForm (bar, dock, general).
Item {
    id: page

    function _pickFromSchema(schemaList, modId, keys, headerTitle) {
        var list = schemaList || []
        var keyMap = {}
        for (var k = 0; k < keys.length; k++) keyMap[keys[k]] = true
        var picked = []
        for (var i = 0; i < list.length; i++) {
            var entry = list[i]
            if (!entry.key || !keyMap[entry.key]) continue
            var copy = Object.assign({}, entry)
            copy.moduleId = modId
            delete copy.header
            delete copy.subheader
            if (picked.length === 0 && headerTitle) {
                copy.header = headerTitle
            }
            picked.push(copy)
        }
        return picked
    }

    readonly property var welcomeSchema: {
        var _lang = I18n.currentLanguage
        var out = []

        // 1. Barra: estilo de barra, estilo de workspaces y posición
        out = out.concat(page._pickFromSchema(
            BarStyleConfig.schema,
            "bar",
            ["barStyle", "workspaceLabelStyle", "barPosition"],
            I18n.t("config.modules.bar", "Barra")
        ))

        // 2. Dock: posición, ocultación automática y estilo macOS
        out = out.concat(page._pickFromSchema(
            DockConfig.schema,
            "dock",
            ["position", "autoHide", "macosAnimation"],
            I18n.t("config.modules.dock", "Dock")
        ))

        // 3. General: alternar scrollbars (por defecto ocultas / off)
        out = out.concat(page._pickFromSchema(
            GeneralConfig.schema,
            "general",
            ["hideScrollbars"],
            I18n.t("config.modules.general", "General")
        ))

        return out
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 36
        anchors.leftMargin: 44
        anchors.rightMargin: 44
        anchors.bottomMargin: 88
        spacing: 16

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: I18n.t("welcome.shell.title", "Configurar Shell")
                color: Theme.text
                font {
                    family: Theme.fontFamilyDisplay
                    pixelSize: Math.round(24 * Theme.fontSizeScale)
                    bold: true
                }
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: I18n.t("welcome.shell.subtitle", "Ajustes de Quickshell")
                color: Theme.muted
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeBody
                }
            }
        }

        SchemaForm {
            id: shellForm
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: -10
            Layout.rightMargin: -10
            moduleId: "bar"
            showHeader: false
            showFooterButtons: false
            customSchema: page.welcomeSchema
        }
    }
}
