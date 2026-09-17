import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import quickshell 1.0

Item {
    id: root

    required property var stateRef
    property real screenWidth: 1920
    property real screenHeight: 1080

    anchors.fill: parent
    visible: root.stateRef ? root.stateRef.contextMenuVisible : false
    z: 9999

    readonly property string targetId: root.stateRef ? (root.stateRef.contextMenuTargetId || root.stateRef.selectedObjectId || "") : ""
    readonly property var targetObj: root.stateRef ? root.stateRef.getObjectById(root.targetId) : null
    readonly property bool hasTarget: targetObj !== null
    readonly property bool isGroup: targetObj ? (targetObj.type === "group") : false
    readonly property bool isInGroup: targetObj ? (targetObj.groupId !== null && targetObj.groupId !== undefined && targetObj.groupId !== "") : false
    readonly property bool isLocked: targetObj ? (targetObj.locked === true) : false
    readonly property bool isVisible: targetObj ? (targetObj.visible !== false) : true
    readonly property bool canGroup: root.stateRef ? (root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 1) : false

    // Backdrop invisible para cerrar el menú al hacer click en cualquier lugar exterior
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: {
            if (root.stateRef) root.stateRef.hideContextMenu()
        }
    }

    readonly property real menuWidth: 230
    readonly property real menuHeight: menuLayout.implicitHeight + 12

    readonly property real clampedX: {
        var rawX = root.stateRef ? root.stateRef.contextMenuX : 0
        if (rawX + menuWidth > root.width) {
            rawX = rawX - menuWidth
        }
        return Math.max(12, Math.min(root.width - menuWidth - 12, rawX))
    }

    readonly property real clampedY: {
        var rawY = root.stateRef ? root.stateRef.contextMenuY : 0
        if (rawY + menuHeight > root.height) {
            rawY = rawY - menuHeight
        }
        return Math.max(12, Math.min(root.height - menuHeight - 12, rawY))
    }

    // Contenedor Visual (Idéntico a Services/ContextMenu.qml)
    Rectangle {
        id: menuRect
        x: root.clampedX
        y: root.clampedY
        width: root.menuWidth
        height: root.menuHeight
        radius: 12
        color: {
            var hue = Theme.surface ? Theme.surface.hsvHue : 0
            var sat = Theme.surface ? Theme.surface.hsvSaturation : 0
            var val = Theme.surface ? Math.min(1, Theme.surface.hsvValue + 0.05) : 0.2
            return Qt.hsva(hue, sat, val, Theme.panelOpacity ?? 0.90)
        }
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        border.width: 1

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#C0000000"
            shadowBlur: 0.75
            shadowVerticalOffset: 10
            shadowHorizontalOffset: 0
        }

        // ── Componente Reutilizable: Ítem de Menú ──
        component ContextMenuItem: Item {
            id: itemRoot
            property string label: ""
            property string iconSource: ""
            property string shortcutText: ""
            property bool itemEnabled: true
            property bool isDestructive: false
            signal triggered()

            Layout.fillWidth: true
            Layout.preferredHeight: 34
            enabled: itemEnabled
            opacity: itemEnabled ? 1.0 : 0.4

            Rectangle {
                id: hoverBg
                radius: 6
                color: itemMA.containsMouse && itemRoot.enabled 
                    ? (itemRoot.isDestructive ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.15) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12))
                    : "transparent"
                border.color: itemMA.containsMouse && itemRoot.enabled 
                    ? (itemRoot.isDestructive ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.45) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40))
                    : "transparent"
                border.width: 1

                anchors {
                    fill: parent
                    leftMargin: 4
                    rightMargin: 4
                    topMargin: 2
                    bottomMargin: 2
                }

                Behavior on color { ColorAnimation { duration: 80 } }
                Behavior on border.color { ColorAnimation { duration: 80 } }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 12

                Image {
                    source: itemRoot.iconSource
                    sourceSize: Qt.size(16, 16)
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    fillMode: Image.PreserveAspectFit
                    visible: itemRoot.iconSource !== ""
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: itemMA.containsMouse && itemRoot.enabled 
                            ? (itemRoot.isDestructive ? Theme.danger : Theme.accent)
                            : (itemRoot.isDestructive ? Theme.danger : Theme.text)
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: itemRoot.label
                    color: itemMA.containsMouse && itemRoot.enabled 
                        ? (itemRoot.isDestructive ? Theme.danger : Theme.accent)
                        : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 13 }
                    elide: Text.ElideRight
                }

                Text {
                    visible: itemRoot.shortcutText !== ""
                    text: itemRoot.shortcutText
                    color: itemMA.containsMouse && itemRoot.enabled ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 11 }
                }
            }

            MouseArea {
                id: itemMA
                anchors.fill: parent
                hoverEnabled: itemRoot.enabled
                cursorShape: itemRoot.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                acceptedButtons: Qt.LeftButton
                onClicked: {
                    itemRoot.triggered()
                    if (root.stateRef) root.stateRef.hideContextMenu()
                }
            }
        }

        // ── Componente Reutilizable: Separador ──
        component MenuSeparator: Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            Layout.leftMargin: 12
            Layout.rightMargin: 12
        }

        ColumnLayout {
            id: menuLayout
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 6
            spacing: 0

            // ═════════════════════════════════════════════════════════════════
            // ACCIONES SOBRE ELEMENTO O GRUPO SELECCIONADO
            // ═════════════════════════════════════════════════════════════════
            ContextMenuItem {
                visible: root.hasTarget
                label: "Copiar"
                iconSource: Theme.iconsPath + "content-copy.svg"
                shortcutText: "Ctrl+C"
                onTriggered: root.stateRef.copySelectedObjects()
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: "Duplicar"
                iconSource: Theme.iconsPath + "content-copy.svg"
                shortcutText: "Ctrl+D"
                onTriggered: root.stateRef.duplicateObject(root.targetId)
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: "Pegar"
                iconSource: Theme.iconsPath + "content-paste.svg"
                shortcutText: "Ctrl+V"
                itemEnabled: root.stateRef && root.stateRef.clipboardObjects && root.stateRef.clipboardObjects.length > 0
                onTriggered: root.stateRef.pasteObjects()
            }

            ContextMenuItem {
                visible: root.hasTarget && (root.canGroup || (!root.isGroup && !root.isInGroup))
                itemEnabled: root.canGroup
                label: "Agrupar selección"
                iconSource: Theme.iconsPath + "folder.svg"
                shortcutText: "Ctrl+G"
                onTriggered: root.stateRef.groupSelectedObjects()
            }

            ContextMenuItem {
                visible: root.hasTarget && (root.isGroup || root.isInGroup)
                label: "Desagrupar"
                iconSource: Theme.iconsPath + "folder-zip.svg"
                shortcutText: "Ctrl+Shift+G"
                onTriggered: root.stateRef.ungroupSelectedObjects()
            }

            MenuSeparator { visible: root.hasTarget }

            ContextMenuItem {
                visible: root.hasTarget
                label: "Traer al frente"
                iconSource: Theme.iconsPath + "align-vertical-top.svg"
                shortcutText: "Ctrl+]"
                onTriggered: root.stateRef.bringToFront(root.targetId)
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: "Subir un nivel"
                iconSource: Theme.iconsPath + "chevron-right.svg"
                shortcutText: "]"
                onTriggered: root.stateRef.moveLayerUp(root.targetId)
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: "Bajar un nivel"
                iconSource: Theme.iconsPath + "chevron-left.svg"
                shortcutText: "["
                onTriggered: root.stateRef.moveLayerDown(root.targetId)
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: "Enviar al fondo"
                iconSource: Theme.iconsPath + "align-vertical-bottom.svg"
                shortcutText: "Ctrl+["
                onTriggered: root.stateRef.sendToBack(root.targetId)
            }

            MenuSeparator { visible: root.hasTarget }

            ContextMenuItem {
                visible: root.hasTarget
                label: root.isLocked ? "Desbloquear capa" : "Bloquear capa"
                iconSource: Theme.iconsPath + "lock.svg"
                shortcutText: "Ctrl+L"
                onTriggered: root.stateRef.toggleObjectLock(root.targetId)
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: root.isVisible ? "Ocultar capa" : "Mostrar capa"
                iconSource: Theme.iconsPath + "adjust.svg"
                shortcutText: "H"
                onTriggered: root.stateRef.toggleObjectVisibility(root.targetId)
            }

            MenuSeparator { visible: root.hasTarget }

            ContextMenuItem {
                visible: root.hasTarget
                label: "Eliminar"
                iconSource: Theme.iconsPath + "delete-red.svg"
                shortcutText: "Supr"
                isDestructive: true
                onTriggered: root.stateRef.removeSelectedObjects()
            }

            // ═════════════════════════════════════════════════════════════════
            // ACCIONES DE LIENZO GENERAL (CUANDO NO HAY ELEMENTO SELECCIONADO)
            // ═════════════════════════════════════════════════════════════════
            ContextMenuItem {
                visible: !root.hasTarget
                label: "Pegar objeto"
                iconSource: Theme.iconsPath + "content-paste.svg"
                shortcutText: "Ctrl+V"
                itemEnabled: root.stateRef && root.stateRef.clipboardObjects && root.stateRef.clipboardObjects.length > 0
                onTriggered: root.stateRef.pasteObjects()
            }

            ContextMenuItem {
                visible: !root.hasTarget
                label: "Deshacer"
                iconSource: Theme.iconsPath + "undo.svg"
                shortcutText: "Ctrl+Z"
                itemEnabled: root.stateRef && root.stateRef.canUndo
                onTriggered: root.stateRef.undo()
            }

            ContextMenuItem {
                visible: !root.hasTarget
                label: "Rehacer"
                iconSource: Theme.iconsPath + "redo.svg"
                shortcutText: "Ctrl+Shift+Z"
                itemEnabled: root.stateRef && root.stateRef.canRedo
                onTriggered: root.stateRef.redo()
            }

            MenuSeparator { visible: !root.hasTarget }

            ContextMenuItem {
                visible: !root.hasTarget
                label: "Nuevo Reloj"
                iconSource: Theme.iconsPath + "activity.svg"
                onTriggered: root.stateRef.addNewObject("clock")
            }

            ContextMenuItem {
                visible: !root.hasTarget
                label: "Nueva Forma"
                iconSource: Theme.iconsPath + "crop.svg"
                onTriggered: root.stateRef.addNewObject("shape")
            }

            ContextMenuItem {
                visible: !root.hasTarget
                label: "Nuevo Texto"
                iconSource: Theme.iconsPath + "edit.svg"
                onTriggered: root.stateRef.addNewObject("custom_text")
            }
        }
    }
}
