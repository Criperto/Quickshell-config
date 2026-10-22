pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0
import "."
import "../notes/SpellLogic.js" as SpellLogic

Singleton {
    id: root

    readonly property var schema: [
        {
            key: "enabled",
            type: "bool",
            default: true,
            label: I18n.t("config.spellcheck.enabled", "Corrector ortográfico activo"),
            comment: I18n.t("config.spellcheck.enabled_comment", "Habilita la corrección ortográfica global en aplicaciones compatibles.")
        },
        {
            key: "languageSource",
            type: "enum",
            default: "auto",
            values: ["auto", "custom"],
            labels: [
                I18n.t("config.spellcheck.source_auto", "Automático (según idioma del sistema)"),
                I18n.t("config.spellcheck.source_custom", "Personalizado (lista con prioridades)")
            ],
            label: I18n.t("config.spellcheck.source", "Origen del idioma"),
            comment: I18n.t("config.spellcheck.source_comment", "Elige si se toma el idioma del sistema o una lista personalizada con orden de prioridad.")
        },
        {
            key: "languages",
            type: "string",
            default: "es_AR",
            label: I18n.t("config.spellcheck.languages", "Idiomas activos"),
            comment: I18n.t("config.spellcheck.languages_comment", "Códigos de idioma separados por coma en orden de prioridad (ej. es_AR,en_US).")
        },
        {
            key: "ignoreUppercase",
            type: "bool",
            default: true,
            label: I18n.t("config.spellcheck.ignore_uppercase", "Ignorar MAYÚSCULAS"),
            comment: I18n.t("config.spellcheck.ignore_uppercase_comment", "No marcar siglas o palabras escritas completamente en mayúsculas.")
        },
        {
            key: "ignoreWithDigits",
            type: "bool",
            default: true,
            label: I18n.t("config.spellcheck.ignore_digits", "Ignorar palabras con números"),
            comment: I18n.t("config.spellcheck.ignore_digits_comment", "No marcar palabras o códigos alfanuméricos que contengan dígitos (ej. v2, h1, utf8).")
        }
    ]

    property bool   enabled: true
    property string languageSource: "auto"
    property string languages: "es_AR"
    property bool   ignoreUppercase: true
    property bool   ignoreWithDigits: true
    property bool   ignoreCamelCase: true
    property bool   ignoreSnakeCase: true

    // Detección del idioma del sistema leyendo /etc/locale.conf de forma reactiva
    property string systemLocale: "es_AR"

    FileView {
        id: localeConfFile
        path: "/etc/locale.conf"
        watchChanges: true
        preload: true
        onLoaded: root._parseSystemLocale(text())
        onFileChanged: reload()
    }

    function _parseSystemLocale(txt) {
        if (!txt) return;
        var match = txt.match(/^LANG=(.+)$/m);
        if (match && match[1]) {
            var raw = match[1].trim().replace(/["']/g, "");
            var clean = SpellLogic.normalizeLocale(raw);
            if (clean && root.systemLocale !== clean) {
                root.systemLocale = clean;
            }
        }
    }

    // Lista de idiomas efectivos resueltos
    readonly property var effectiveLanguages: {
        var sys = root.systemLocale || "es_AR";
        var available = (typeof SpellService !== "undefined" && SpellService.installedLanguages) ? SpellService.installedLanguages : ["es_AR"];
        return SpellLogic.resolveEffectiveLanguages(sys, {
            languageSource: root.languageSource,
            languages: root.languages
        }, available);
    }

    ConfigBinder { target: root; configName: "spellcheck" }
}
