pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
Singleton {
    id: root

    readonly property var schema: [
        { "header": I18n.t("config.font.config_header") },
        {
            "key": "fontFamily",
            "type": "string",
            "default": "Google Sans",
            "label": I18n.t("config.font.family")
        },
        {
            "key": "fontFamilyDisplay",
            "type": "string",
            "default": "Google Sans Display",
            "label": I18n.t("config.font.family_display")
        },
        {
            "key": "fontFamilyRounded",
            "type": "string",
            "default": "Google Sans",
            "label": I18n.t("config.font.family_rounded")
        },
        {
            "key": "fontSizeScale",
            "type": "real",
            "default": 1.0,
            "min": 0.70,
            "max": 1.40,
            "step": 0.05,
            "label": I18n.t("config.font.shell_font_scale")
        },
        {
            "key": "systemFontFamily",
            "type": "string",
            "default": "Google Sans",
            "label": I18n.t("config.font.system_family")
        },
        {
            "key": "systemFontSize",
            "type": "int",
            "default": 12,
            "min": 6,
            "max": 32,
            "label": I18n.t("config.font.system_size")
        },
        {
            "key": "systemMonospaceFontFamily",
            "type": "string",
            "default": "Google Sans Code",
            "label": I18n.t("config.font.system_monospace")
        },
        {
            "key": "systemMonospaceFontSize",
            "type": "int",
            "default": 12,
            "min": 6,
            "max": 32,
            "label": I18n.t("config.font.system_monospace_size")
        }
    ]

    property string fontFamily: "Google Sans"
    property string fontFamilyDisplay: "Google Sans Display"
    property string fontFamilyRounded: "Google Sans"
    property real fontSizeScale: 1.0

    property string systemFontFamily: "Google Sans"
    property int systemFontSize: 12
    property string systemMonospaceFontFamily: "Google Sans Code"
    property int systemMonospaceFontSize: 12

    ConfigBinder {
        id: binder
        target: root
        configName: "font"
    }

    readonly property string shellRoot: Quickshell.shellDir.toString().replace("file://", "")
    readonly property string applyScript: shellRoot + "/scripts/settings/apply-system-font.sh"
    property bool busyApplying: false

    function applySystemSettings() {
        busyApplying = true
        applyProcess.command = [
            "/bin/bash",
            applyScript,
            systemFontFamily,
            String(systemFontSize),
            systemMonospaceFontFamily,
            String(systemMonospaceFontSize)
        ]
        applyProcess.running = false
        applyProcess.running = true
    }

    Process {
        id: applyProcess
        stdout: SplitParser {
            onRead: line => console.log("[FontConfig - applyProcess stdout]", line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("[FontConfig - applyProcess stderr]", line)
        }
        onRunningChanged: if (!running) { root.busyApplying = false }
    }

    Component.onDestruction: {
        if (applyProcess.running) applyProcess.running = false
    }
}
