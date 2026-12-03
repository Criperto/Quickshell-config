import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../controls"

ColumnLayout {
    id: root
    required property var stateRef
    Layout.fillWidth: true
    spacing: 12

    property string pendingGuardAction: "" // "apply" | "load" | "reload" | ""
    property string pendingGuardTarget: ""
    property string newPresetBaseTemplate: "default"
    readonly property bool isEditingBuiltin: Boolean(root.stateRef && LockscreenConfig.isBuiltinPreset(root.stateRef.activePresetName))

    function requestSwitchAction(actionKind, targetName) {
        if (root.stateRef && root.stateRef.hasUnsavedChanges) {
            pendingGuardAction = actionKind
            pendingGuardTarget = targetName || ""
            return
        }
        executeGuardAction(actionKind, targetName)
    }

    function executeGuardAction(actionKind, targetName) {
        if (!root.stateRef) return
        if (actionKind === "apply") root.stateRef.applyPresetAsActive(targetName)
        else if (actionKind === "load") root.stateRef.loadPreset(targetName)
        else if (actionKind === "reload") root.stateRef.loadPreset(root.stateRef.activePresetName)
        else if (actionKind === "clone") root.stateRef.cloneBuiltinPreset(targetName)
        pendingGuardAction = ""
        pendingGuardTarget = ""
    }

    // Banner de Recuperación de Autoguardado (Crash Recovery)
    Rectangle {
        visible: Boolean(root.stateRef && root.stateRef.hasRecoverableAutosave)
        Layout.fillWidth: true
        implicitHeight: recCol.implicitHeight + 16
        radius: 10
        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
        border.color: Theme.accent
        border.width: 1

        ColumnLayout {
            id: recCol
            anchors { fill: parent; margins: 8 }
            spacing: 6

            Text {
                text: I18n.t("lockscreen.editor.presets_ui.autosave_found", "Unsaved autosave found for '%1'").replace("%1", (root.stateRef ? root.stateRef.recoverablePresetName : ""))
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    height: 26
                    radius: 6
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                    Text {
                        anchors.centerIn: parent
                        text: I18n.t("lockscreen.editor.presets_ui.restore_btn", "Restore")
                        color: "#ffffff"
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.restoreAutosave()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 26
                    radius: 6
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    Text {
                        anchors.centerIn: parent
                        text: I18n.t("lockscreen.editor.presets_ui.discard_btn", "Discard")
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 10 }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.discardAutosave()
                    }
                }
            }
        }
    }

    // Banner de Protección contra pérdida de cambios no guardados
    Rectangle {
        visible: root.pendingGuardAction !== ""
        Layout.fillWidth: true
        implicitHeight: guardCol.implicitHeight + 16
        radius: 10
        color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.16)
        border.color: Theme.warning
        border.width: 1

        ColumnLayout {
            id: guardCol
            anchors { fill: parent; margins: 8 }
            spacing: 6

            Text {
                text: I18n.t("lockscreen.editor.presets_ui.unsaved_guard_msg", "You have unsaved changes in '%1'. Save before switching?").replace("%1", (root.stateRef ? root.stateRef.activePresetName : ""))
                color: Theme.warning
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true; height: 24; radius: 6
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                    Text { anchors.centerIn: parent; text: I18n.t("lockscreen.editor.presets_ui.guard_save", "Save & Switch"); color: "#ffffff"; font { family: Theme.fontFamily; pixelSize: 9; bold: true } }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.stateRef) return
                            var act = root.pendingGuardAction
                            var tgt = root.pendingGuardTarget
                            root.pendingGuardAction = ""
                            root.pendingGuardTarget = ""
                            root.stateRef.saveCurrentPresetAndSwitch(act, tgt)
                        }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; height: 24; radius: 6
                    color: Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.25)
                    border.color: Theme.danger; border.width: 1
                    Text { anchors.centerIn: parent; text: I18n.t("lockscreen.editor.presets_ui.guard_discard", "Discard"); color: Theme.danger; font { family: Theme.fontFamily; pixelSize: 9; bold: true } }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: root.executeGuardAction(root.pendingGuardAction, root.pendingGuardTarget)
                    }
                }
                Rectangle {
                    height: 24; implicitWidth: 52; radius: 6
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    Text { anchors.centerIn: parent; text: I18n.t("common.actions.cancel", "Cancel"); color: Theme.text; font { family: Theme.fontFamily; pixelSize: 9 } }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: { root.pendingGuardAction = ""; root.pendingGuardTarget = "" }
                    }
                }
            }
        }
    }

    SectionDivider { label: I18n.t("lockscreen.editor.presets_ui.active_section", "Active Preset") }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: presetActiveCol.implicitHeight + 16
        radius: 10
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.03, 0.40)
        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
        border.width: 1

        ColumnLayout {
            id: presetActiveCol
            anchors { fill: parent; margins: 10 }
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text { text: I18n.t("lockscreen.editor.presets_ui.editing_preset", "Editing preset:"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }
                Text {
                    text: LockscreenConfig.getPresetDisplayName(root.stateRef.activePresetName)
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                Rectangle {
                    visible: root.isEditingBuiltin
                    height: 20
                    implicitWidth: builtinBadgeTxt.implicitWidth + 10
                    radius: 4
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
                    border.width: 1
                    Text {
                        id: builtinBadgeTxt
                        anchors.centerIn: parent
                        text: I18n.t("lockscreen.editor.presets_ui.builtin_badge", "Default")
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }
                }
                Rectangle {
                    visible: root.stateRef.activePresetName === LockscreenConfig.activePreset
                    height: 20
                    implicitWidth: activeBadgeTxt.implicitWidth + 12
                    radius: 4
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                    border.color: Theme.accent
                    border.width: 1
                    Text {
                        id: activeBadgeTxt
                        anchors.centerIn: parent
                        text: I18n.t("lockscreen.editor.presets_ui.active_badge", "✓ Active")
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }
                }
            }

            Rectangle {
                visible: root.stateRef.activePresetName !== LockscreenConfig.activePreset
                Layout.fillWidth: true
                height: 32
                radius: 8
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.90)

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6
                    Image {
                        width: 14; height: 14
                        source: Theme.iconsPath + "play.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: "#ffffff" }
                    }
                    Text {
                        text: I18n.t("lockscreen.editor.presets_ui.apply_active_btn", "Apply as Active Preset")
                        color: "#ffffff"
                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.stateRef.applyPresetAsActive(root.stateRef.activePresetName)
                }
            }

            // Banner de Advertencia de Duplicados
            Rectangle {
                Layout.fillWidth: true
                visible: !!(root.stateRef && root.stateRef.hasDuplicateObjects)
                implicitHeight: dupWarnCol.implicitHeight + 16
                radius: 8
                color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.15)
                border.color: Theme.warning
                border.width: 1

                ColumnLayout {
                    id: dupWarnCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 4

                    RowLayout {
                        spacing: 6
                        Image {
                            width: 14; height: 14
                            source: Theme.iconsPath + "alert.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.warning }
                        }
                        Text {
                            text: I18n.t("lockscreen.editor.presets_ui.dup_title", "Duplicate Elements")
                            color: Theme.warning
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        }
                    }

                    Text {
                        text: I18n.t("lockscreen.editor.presets_ui.dup_msg", "Cannot save: %1. Modify their action or remove duplicates.").replace("%1", ((root.stateRef && root.stateRef.duplicateValidationErrors) ? root.stateRef.duplicateValidationErrors.join(", ") : ""))
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 10 }
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    height: 32
                    radius: 8
                    readonly property bool hasDuplicates: !!(root.stateRef && root.stateRef.hasDuplicateObjects)
                    color: hasDuplicates
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.25)
                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                    border.color: hasDuplicates ? Theme.warning : Theme.accent
                    border.width: 1

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6
                        Image {
                            width: 14; height: 14
                            source: Theme.iconsPath + (parent.parent.hasDuplicates
                                ? "alert.svg"
                                : ((root.isEditingBuiltin && !(root.stateRef && root.stateRef.hasUnsavedChanges)) ? "content-copy.svg" : "download.svg"))
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: parent.parent.hasDuplicates ? Theme.warning : Theme.text
                            }
                        }
                        Text {
                            text: parent.parent.hasDuplicates
                                ? I18n.t("lockscreen.editor.presets_ui.fix_dups_btn", "Fix Duplicates")
                                : (root.isEditingBuiltin
                                    ? ((root.stateRef && root.stateRef.hasUnsavedChanges)
                                        ? I18n.t("lockscreen.editor.presets_ui.clone_save_changes_btn", "Clone & Save Changes")
                                        : I18n.t("lockscreen.editor.presets_ui.clone_editable_btn", "Save Editable Copy"))
                                    : I18n.t("lockscreen.editor.presets_ui.save_changes_btn", "Save Changes"))
                            color: parent.parent.hasDuplicates ? Theme.warning : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef) root.stateRef.saveCurrentPreset()
                        }
                    }
                }

                Rectangle {
                    width: 80; height: 32; radius: 8
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 4
                        Image {
                            width: 12; height: 12
                            source: Theme.iconsPath + "refresh.svg"
                            sourceSize: Qt.size(12, 12)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                        }
                        Text { text: I18n.t("lockscreen.editor.presets_ui.reload_btn", "Reload"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.requestSwitchAction("reload", "")
                    }
                }
            }

            // Fila Guardar Como + Importar / Exportar JSON
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rule9TextInput {
                    id: saveAsInput
                    placeholder: I18n.t("lockscreen.editor.presets_ui.save_as_ph", "Save As name…")
                    showClearBtn: true
                    Layout.fillWidth: true
                }

                Rectangle {
                    height: 28
                    implicitWidth: saveAsBtnTxt.implicitWidth + 14
                    radius: 7
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                    border.color: Theme.accent
                    border.width: 1
                    Text {
                        id: saveAsBtnTxt
                        anchors.centerIn: parent
                        text: I18n.t("lockscreen.editor.presets_ui.save_as_btn", "Save As")
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef && saveAsInput.text.trim() !== "") {
                                root.stateRef.savePresetAs(saveAsInput.text.trim())
                                saveAsInput.text = ""
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    height: 28
                    radius: 7
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
                    border.width: 1
                    RowLayout {
                        anchors.centerIn: parent; spacing: 5
                        Image { width: 12; height: 12; source: Theme.iconsPath + "upload-file.svg"; sourceSize: Qt.size(12, 12); layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text } }
                        Text { text: I18n.t("lockscreen.editor.presets_ui.import_btn", "Import JSON"); color: Theme.text; font { family: Theme.fontFamily; pixelSize: 10; bold: true } }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.importPresetFromFile()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 28
                    radius: 7
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
                    border.width: 1
                    RowLayout {
                        anchors.centerIn: parent; spacing: 5
                        Image { width: 12; height: 12; source: Theme.iconsPath + "download.svg"; sourceSize: Qt.size(12, 12); layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text } }
                        Text { text: I18n.t("lockscreen.editor.presets_ui.export_btn", "Export JSON"); color: Theme.text; font { family: Theme.fontFamily; pixelSize: 10; bold: true } }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.exportActivePreset()
                    }
                }
            }
        }
    }

    SectionDivider { label: I18n.t("lockscreen.editor.presets_ui.builtin_section", "Default Presets") }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: LockscreenConfig.builtinPresets

            delegate: Rectangle {
                readonly property bool isEditingThis: root.stateRef && root.stateRef.activePresetName === modelData
                readonly property bool isSystemActive: LockscreenConfig.activePreset === modelData
                Layout.fillWidth: true
                height: 38
                radius: 8
                color: isEditingThis
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                    : (bRowHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04))
                border.color: isEditingThis ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1

                HoverHandler { id: bRowHover }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    Rectangle {
                        width: 26; height: 22; radius: 5
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                        Image {
                            anchors.centerIn: parent
                            width: 13; height: 13
                            source: Theme.iconsPath + (modelData === "default_classic" ? "watch.svg" : "wallpaper.svg")
                            sourceSize: Qt.size(13, 13)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                        }
                    }

                    Text {
                        text: LockscreenConfig.getBuiltinDisplayName(modelData)
                        color: isEditingThis ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 11; bold: isEditingThis }
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        visible: isSystemActive
                        height: 20
                        implicitWidth: bActTxt.implicitWidth + 10
                        radius: 4
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                        border.color: Theme.accent
                        border.width: 1
                        Text {
                            id: bActTxt
                            anchors.centerIn: parent
                            text: I18n.t("lockscreen.editor.presets_ui.active_badge", "✓ Active")
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                    }

                    Rectangle {
                        visible: !isSystemActive
                        height: 22
                        implicitWidth: bApplyTxt.implicitWidth + 12
                        radius: 4
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                        border.width: 1
                        Text {
                            id: bApplyTxt
                            anchors.centerIn: parent
                            text: I18n.t("lockscreen.editor.presets_ui.apply_btn", "Apply")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.requestSwitchAction("apply", modelData)
                        }
                    }

                    Rectangle {
                        visible: !isEditingThis
                        height: 22
                        implicitWidth: bLoadTxt.implicitWidth + 12
                        radius: 4
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        Text {
                            id: bLoadTxt
                            anchors.centerIn: parent
                            text: I18n.t("lockscreen.editor.presets_ui.load_btn", "Load")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.requestSwitchAction("load", modelData)
                        }
                    }

                    Rectangle {
                        width: 22; height: 22; radius: 4
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        Image {
                            anchors.centerIn: parent
                            width: 12; height: 12
                            source: Theme.iconsPath + "content-copy.svg"
                            sourceSize: Qt.size(12, 12)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!root.stateRef) return
                                if (root.stateRef.activePresetName === modelData) {
                                    root.stateRef.saveCurrentPreset()
                                } else {
                                    root.requestSwitchAction("clone", modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    SectionDivider { label: I18n.t("lockscreen.editor.presets_ui.saved_section", "Saved Presets") }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: root.stateRef.availablePresets

            delegate: Rectangle {
                visible: !LockscreenConfig.isBuiltinPreset(modelData)
                Layout.fillWidth: true
                height: 38
                radius: 8
                color: (root.stateRef.activePresetName === modelData)
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                    : (pRowHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04))
                border.color: (root.stateRef.activePresetName === modelData) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1

                HoverHandler { id: pRowHover }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    Rectangle {
                        width: 44; height: 24; radius: 5; clip: true
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        readonly property bool hasThumb: Boolean(root.stateRef && root.stateRef.availableThumbs && root.stateRef.availableThumbs[modelData])
                        readonly property string thumbUri: (hasThumb && root.stateRef && root.stateRef.thumbsDir)
                            ? ("file://" + root.stateRef.thumbsDir + "/" + modelData + ".png")
                            : ""
                        Image {
                            id: pRowThumb
                            anchors.fill: parent
                            visible: parent.hasThumb && status === Image.Ready
                            source: parent.thumbUri
                            sourceSize: Qt.size(160, 90)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                        }
                        Image {
                            anchors.centerIn: parent
                            visible: !parent.hasThumb || pRowThumb.status !== Image.Ready
                            width: 14; height: 14
                            source: Theme.iconsPath + "folder.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: visible
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: (root.stateRef.activePresetName === modelData) ? Theme.accent : Theme.muted }
                        }
                    }

                    Text {
                        text: modelData
                        color: (root.stateRef.activePresetName === modelData) ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 11; bold: (root.stateRef.activePresetName === modelData) }
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        visible: LockscreenConfig.activePreset === modelData
                        height: 20
                        implicitWidth: sysActiveTxt.implicitWidth + 10
                        radius: 4
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                        border.color: Theme.accent
                        border.width: 1
                        Text {
                            id: sysActiveTxt
                            anchors.centerIn: parent
                            text: I18n.t("lockscreen.editor.presets_ui.active_badge", "✓ Active")
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                    }

                    Rectangle {
                        visible: LockscreenConfig.activePreset !== modelData
                        height: 22
                        implicitWidth: 52
                        radius: 4
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        border.color: Theme.accent
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("lockscreen.editor.presets_ui.apply_btn", "Apply")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.requestSwitchAction("apply", modelData)
                        }
                    }

                    Rectangle {
                        visible: root.stateRef.activePresetName !== modelData
                        height: 22
                        implicitWidth: 48
                        radius: 4
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("lockscreen.editor.presets_ui.load_btn", "Load")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.requestSwitchAction("load", modelData)
                        }
                    }

                    Rectangle {
                        visible: !LockscreenConfig.isBuiltinPreset(modelData)
                        width: 22; height: 22; radius: 4
                        color: "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 12; height: 12
                            source: Theme.iconsPath + "delete.svg"
                            sourceSize: Qt.size(12, 12)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.danger }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.stateRef.deletePreset(modelData)
                        }
                    }
                }
            }
        }
    }

    SectionDivider { label: I18n.t("lockscreen.editor.presets_ui.create_section", "Create New Preset") }

    RowLayout {
        Layout.fillWidth: true
        spacing: 4

        Repeater {
            model: LockscreenConfig.builtinPresets
            delegate: Rectangle {
                readonly property bool selectedTpl: root.newPresetBaseTemplate === modelData
                Layout.fillWidth: true
                height: 24
                radius: 6
                color: selectedTpl
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: selectedTpl ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Text {
                    anchors.centerIn: parent
                    width: parent.width - 8
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: LockscreenConfig.getBuiltinDisplayName(modelData)
                    color: selectedTpl ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 9; bold: selectedTpl }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.newPresetBaseTemplate = modelData
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rule9TextInput {
            id: newPresetInput
            placeholder: I18n.t("lockscreen.editor.presets_ui.name_ph", "Preset name…")
            showClearBtn: true
            Layout.fillWidth: true
        }

        Rectangle {
            height: 32
            implicitWidth: createBtnRow.implicitWidth + 16
            radius: 8
            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
            border.color: Theme.accent
            border.width: 1

            RowLayout {
                id: createBtnRow
                anchors.centerIn: parent
                spacing: 4
                Image {
                    width: 12; height: 12
                    source: Theme.iconsPath + "add.svg"
                    sourceSize: Qt.size(12, 12)
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }
                Text { text: I18n.t("lockscreen.editor.presets_ui.create_btn", "Create"); color: Theme.accent; font { family: Theme.fontFamily; pixelSize: 11; bold: true } }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (newPresetInput.text.trim() !== "") {
                        root.stateRef.createNewPresetFromDefault(newPresetInput.text.trim(), root.newPresetBaseTemplate)
                        newPresetInput.text = ""
                    }
                }
            }
        }
    }
}
