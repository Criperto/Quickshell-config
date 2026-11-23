import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

// WelcomeHyprlandPage.qml — Página 2: ajustes básicos de Hyprland reutilizando SchemaForm de Settings.
Item {
    id: page

    readonly property var welcomeSchema: {
        var _lang = I18n.currentLanguage
        var out = []

        // 1. Bordes y espaciado (radius + gapsIn + gapsOut)
        out = out.concat(HyprlandConfig.pickSchemaEntries(
            "decoration",
            ["rounding"],
            HyprlandConfig._sectionHeaders.general,
            null
        ))
        out = out.concat(HyprlandConfig.pickSchemaEntries(
            "general",
            ["gapsIn", "gapsOut"],
            "",
            null
        ))

        // 2. Sombras (por defecto off; al activarlas muestra sus sliders)
        out = out.concat(HyprlandConfig.pickSchemaEntries(
            "shadows",
            null,
            HyprlandConfig._sectionHeaders.shadows,
            null
        ))

        // 3. Desenfoque (variante + sliders de variante + parámetros generales siempre visibles)
        out = out.concat(HyprlandConfig.pickSchemaEntries(
            "blur",
            [
                "blurEnabled", "blurVariant",
                "blurGlassSize", "blurGlassRefraction", "blurGlassRoughness",
                "blurDropsSpeed", "blurHeatShimmerSpeed",
                "blurAcrylicRefraction", "blurAcrylicBulb", "blurAcrylicClarity", "blurAcrylicAberration", "blurAcrylicTint",
                "blurAuroraSpeed", "blurAuroraIntensity", "blurAuroraColor1", "blurAuroraColor2",
                "blurHazeIntensity", "blurHazeIridescence",
                "blurRippleStrength", "blurRippleRadius", "blurRippleWidth", "blurRippleDuration",
                "blurWaterStrength", "blurWaterRadius", "blurWaterSpeed", "blurWaterDamping", "blurWaterDuration",
                "blurFluidJarColor", "blurFluidJarSpeed", "blurFluidJarFillAmount", "blurFluidJarMass",
                "blurFluidJarPrecision", "blurFluidJarTurbulence", "blurFluidJarDistortion",
                "blurSize", "blurPasses", "blurNoise", "blurContrast", "blurBrightness", "blurVibrancy", "blurVibrancyDarkness"
            ],
            HyprlandConfig._sectionHeaders.blur,
            { "blurSize": I18n.t("config.hyprland.sub_general_blur", "Parámetros Generales de Blur") }
        ))

        // 4. Layout (por defecto dwindle)
        out = out.concat(HyprlandConfig.pickSchemaEntries(
            "layout",
            ["layout"],
            HyprlandConfig._sectionHeaders.layout,
            null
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
                text: I18n.t("welcome.hyprland.title", "Configurar Hyprland")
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
                text: I18n.t("welcome.hyprland.subtitle", "Ajustes básicos de Hyprland")
                color: Theme.muted
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeBody
                }
            }
        }

        SchemaForm {
            id: hyprlandForm
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: -10
            Layout.rightMargin: -10
            moduleId: "hyprland"
            showHeader: false
            showFooterButtons: false
            customSchema: page.welcomeSchema
        }
    }
}
