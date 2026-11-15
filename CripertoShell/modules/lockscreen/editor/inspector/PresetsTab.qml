import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef
    Layout.fillWidth: true
    spacing: 12

    SectionDivider { label: "Preset Activo" }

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
                Text { text: "Preset en edición:"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }
                Text {
                    text: root.stateRef.activePresetName
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                    Layout.fillWidth: true
                    elide: Text.ElideRight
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
                        text: "✓ Activo"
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
                        text: "Aplicar como Preset Activo"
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
                            text: "Elementos Duplicados"
                            color: Theme.warning
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        }
                    }

                    Text {
                        text: "No se puede guardar: " + ((root.stateRef && root.stateRef.duplicateValidationErrors) ? root.stateRef.duplicateValidationErrors.join(", ") : "") + ". Modifica su acción o elimina los repetidos."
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
                            source: Theme.iconsPath + (parent.parent.hasDuplicates ? "alert.svg" : "download.svg")
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: parent.parent.hasDuplicates ? Theme.warning : Theme.text
                            }
                        }
                        Text {
                            text: parent.parent.hasDuplicates ? "Corregir Duplicados" : "Guardar Cambios"
                            color: parent.parent.hasDuplicates ? Theme.warning : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.stateRef.saveCurrentPreset()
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
                        Text { text: "Recargar"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.stateRef.loadPreset(root.stateRef.activePresetName)
                    }
                }
            }
        }
    }

    SectionDivider { label: "Presets Guardados" }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: root.stateRef.availablePresets

            delegate: Rectangle {
                visible: modelData !== "default" && modelData !== "default_liquidglass"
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

                    Image {
                        width: 14; height: 14
                        source: Theme.iconsPath + "folder.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: (root.stateRef.activePresetName === modelData) ? Theme.accent : Theme.muted }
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
                            text: "✓ Activo"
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
                            text: "Aplicar"
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.stateRef.applyPresetAsActive(modelData)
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
                            text: "Cargar"
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.stateRef.loadPreset(modelData)
                        }
                    }

                    Rectangle {
                        visible: modelData !== "default" && modelData !== "default_liquidglass"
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

    SectionDivider { label: "Crear Nuevo Preset" }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rule9TextInput {
            id: newPresetInput
            placeholder: "Nombre del preset…"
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
                Text { text: "Crear"; color: Theme.accent; font { family: Theme.fontFamily; pixelSize: 11; bold: true } }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (newPresetInput.text.trim() !== "") {
                        root.stateRef.createNewPresetFromDefault(newPresetInput.text.trim())
                        newPresetInput.text = ""
                    }
                }
            }
        }
    }
}
