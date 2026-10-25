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
            key: "disabledLanguages",
            type: "string",
            default: "",
            label: I18n.t("config.spellcheck.disabled_languages", "Idiomas desactivados"),
            comment: I18n.t("config.spellcheck.disabled_languages_comment", "Códigos de idiomas desactivados temporalmente separados por coma.")
        },
        {
            key: "primaryLanguage",
            type: "string",
            default: "",
            label: I18n.t("config.spellcheck.primary_language", "Idioma principal"),
            comment: I18n.t("config.spellcheck.primary_language_comment", "Idioma prioritario para ordenar sugerencias (vacío para usar idioma del sistema).")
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
    property string disabledLanguages: ""
    property string primaryLanguage: ""
    property bool   ignoreUppercase: true
    property bool   ignoreWithDigits: true
    property bool   ignoreCamelCase: true
    property bool   ignoreSnakeCase: true

    // Detección reactiva del idioma del sistema leyendo /etc/locale.conf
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

    // Lista de idiomas efectivos resueltos (multi-idioma automático simultáneo)
    readonly property var effectiveLanguages: {
        var sys = root.systemLocale || "es_AR";
        var available = (typeof SpellService !== "undefined" && SpellService.installedLanguages && SpellService.installedLanguages.length > 0)
            ? SpellService.installedLanguages
            : ["es_AR"];
        return SpellLogic.resolveEffectiveLanguages(sys, {
            disabledLanguages: root.disabledLanguages,
            primaryLanguage: root.primaryLanguage
        }, available);
    }

    function setPrimaryLanguage(code) {
        var clean = SpellLogic.normalizeLocale(code);
        if (root.primaryLanguage !== clean) {
            root.primaryLanguage = clean;
        }
    }

    function isLanguageEnabled(code) {
        var clean = SpellLogic.normalizeLocale(code);
        if (!clean) return true;
        var dis = (root.disabledLanguages || "").split(",").map(SpellLogic.normalizeLocale);
        return dis.indexOf(clean) === -1;
    }

    function toggleLanguage(code) {
        var clean = SpellLogic.normalizeLocale(code);
        if (!clean) return;
        var dis = (root.disabledLanguages || "").split(",").map(SpellLogic.normalizeLocale).filter(function(c) { return c.length > 0; });
        var idx = dis.indexOf(clean);
        if (idx !== -1) {
            dis.splice(idx, 1);
        } else {
            dis.push(clean);
        }
        root.disabledLanguages = dis.join(",");
    }

    ConfigBinder { target: root; configName: "spellcheck" }
}
