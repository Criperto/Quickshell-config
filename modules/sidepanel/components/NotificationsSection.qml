// ─────────────────────────────────────────────────────────────────────────────
// NotificationsSection.qml — Lista y gestión de notificaciones del Side Panel
// ─────────────────────────────────────────────────────────────────────────────

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import "../../.."

ColumnLayout {
    id: root

    required property Item panelRoot

    spacing: 10

    // ── HEADER SECCIÓN NOTIFICACIONES ─────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: I18n.t("applets.notifications.title")
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 14; bold: true }
        }

        Item { Layout.fillWidth: true }

        // Switch DND (No molestar)
        RowLayout {
            spacing: 6
            Text {
                text: I18n.t("applets.notifications.dnd")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            }
            Rectangle {
                width: 34; height: 18; radius: 9
                color: NotificationStore.dndActive ? Theme.accent : Qt.rgba(1, 1, 1, 0.16)

                Behavior on color {
                    enabled: Theme.animationsEnabled
                    ColorAnimation { duration: 150 }
                }

                Rectangle {
                    width: 12; height: 12; radius: 6
                    color: NotificationStore.dndActive ? Theme.textOn(Theme.accent) : Theme.text
                    anchors.verticalCenter: parent.verticalCenter
                    x: NotificationStore.dndActive ? parent.width - width - 3 : 3

                    Behavior on x {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotificationStore.toggleDnd()
                }
            }
        }

        // Botón Borrar Notificaciones
        Rectangle {
            id: clearBtn
            width: clearLabel.implicitWidth + 18
            height: 24
            radius: 8
            visible: typeof NotificationStore !== "undefined" && NotificationStore.notifications && NotificationStore.notifications.length > 0
            color: clearMa.pressed
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                : (clearHov.containsMouse
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                    : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28))

            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 80 }
            }

            Rectangle {
                id: clearFlash
                anchors.fill: parent; radius: 8
                color: Theme.accent; opacity: 0
            }

            SequentialAnimation {
                id: clearFlashAnim
                NumberAnimation { target: clearFlash; property: "opacity"; to: 0.30; duration: 60 }
                NumberAnimation { target: clearFlash; property: "opacity"; to: 0; duration: 180 }
            }

            Text {
                id: clearLabel
                anchors.centerIn: parent
                text: I18n.t("common.actions.clear")
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            HoverHandler { id: clearHov }
            MouseArea {
                id: clearMa
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: {
                    clearFlashAnim.restart()
                    if (panelRoot && !panelRoot.clearingAll) {
                        panelRoot.clearingAll = true
                        clearAllTimer.start()
                    }
                }
            }
        }
    }

    Timer {
        id: clearAllTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (typeof NotificationStore !== "undefined") {
                NotificationStore.clearAll()
            }
            if (panelRoot) panelRoot.clearingAll = false
        }
    }

    // ── LISTA DE NOTIFICACIONES ───────────────────────────────────────────
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        // Placeholder vacío
        ColumnLayout {
            anchors.centerIn: parent
            visible: typeof NotificationStore === "undefined" || !NotificationStore.notifications || NotificationStore.notifications.length === 0
            spacing: 8

            Image {
                Layout.alignment: Qt.AlignHCenter
                width: 32; height: 32
                source: Theme.iconsPath + "notifications-off.svg"
                sourceSize: Qt.size(32, 32)
                opacity: 0.3
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.muted
                }
            }

            Text {
                text: I18n.t("applets.notifications.empty")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 12 }
            }
        }

        // ListView de Notificaciones
        ListView {
            id: notifListView
            anchors.fill: parent
            visible: typeof NotificationStore !== "undefined" && NotificationStore.notifications && NotificationStore.notifications.length > 0
            clip: true
            spacing: 8
            model: (typeof NotificationStore !== "undefined" && NotificationStore.notifications) ? NotificationStore.notifications : []

            add: Transition {
                NumberAnimation { properties: "opacity"; from: 0; to: 1; duration: 180 }
                NumberAnimation { properties: "scale"; from: 0.95; to: 1; duration: 180 }
            }
            remove: Transition {
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; to: 0; duration: 140 }
                    NumberAnimation { property: "scale"; to: 0.9; duration: 140 }
                }
            }
            displaced: Transition {
                NumberAnimation { properties: "x,y"; duration: 180; easing.type: Easing.OutQuad }
            }

            delegate: Item {
                id: notifDel
                required property var modelData
                required property int index

                readonly property var itemObj: modelData || ({})
                readonly property int itemId: itemObj.id !== undefined ? itemObj.id : -1
                readonly property string itemAppName: itemObj.appName || itemObj.summary || "Notificación"
                readonly property string itemSummary: itemObj.summary || ""
                readonly property string itemBody: itemObj.body || ""
                readonly property int itemUrgency: itemObj.urgency !== undefined ? itemObj.urgency : 1
                readonly property var itemActions: itemObj.actions || []
                readonly property var itemImage: itemObj.image || null
                readonly property var itemIcon: itemObj.icon || null
                readonly property int itemProgress: itemObj.progress !== undefined ? itemObj.progress : -1
                readonly property string itemTimestamp: itemObj.timestamp || ""

                width: ListView.view.width
                height: delCol.implicitHeight + 20

                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: Qt.rgba(1, 1, 1, 0.06)

                    ColumnLayout {
                        id: delCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 10
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: notifDel.itemAppName
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                visible: notifDel.itemUrgency === 2 || notifDel.itemUrgency === 0
                                height: 16; width: urgText.implicitWidth + 8; radius: 4
                                color: notifDel.itemUrgency === 2 ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.2) : Qt.rgba(1, 1, 1, 0.1)

                                Text {
                                    id: urgText
                                    anchors.centerIn: parent
                                    text: notifDel.itemUrgency === 2 ? I18n.t("applets.notifications.urgent") : I18n.t("osd.urgency_low")
                                    color: notifDel.itemUrgency === 2 ? Theme.danger : Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                }
                            }

                            Text {
                                text: notifDel.itemTimestamp
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 10 }
                            }

                            // Botón cerrar notificación
                            Rectangle {
                                width: 18; height: 18; radius: 9
                                color: closeNotifHov.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "×"; font.pixelSize: 14; color: Theme.muted
                                }

                                HoverHandler { id: closeNotifHov }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (typeof NotificationStore !== "undefined" && notifDel.itemId >= 0) {
                                            NotificationStore.dismiss(notifDel.itemId)
                                        }
                                    }
                                }
                            }
                        }

                        // Resumen y cuerpo
                        Text {
                            visible: notifDel.itemSummary !== "" && notifDel.itemSummary !== notifDel.itemAppName
                            text: notifDel.itemSummary
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            visible: notifDel.itemBody !== ""
                            text: notifDel.itemBody
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.8)
                            font { family: Theme.fontFamily; pixelSize: 11 }
                            wrapMode: Text.WordWrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        // Barra de progreso si la notificación incluye progreso
                        Item {
                            visible: notifDel.itemProgress >= 0
                            Layout.fillWidth: true
                            height: 14

                            RowLayout {
                                anchors.fill: parent
                                spacing: 8

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 4
                                    radius: 2
                                    color: Qt.rgba(1, 1, 1, 0.1)

                                    Rectangle {
                                        height: parent.height
                                        width: parent.width * (Math.max(0, Math.min(100, notifDel.itemProgress)) / 100)
                                        radius: 2
                                        color: Theme.accent
                                    }
                                }

                                Text {
                                    text: notifDel.itemProgress + "%"
                                    color: Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 10 }
                                }
                            }
                        }

                        // Botones de acción
                        Flow {
                            visible: notifDel.itemActions.length > 0
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: notifDel.itemActions

                                delegate: Rectangle {
                                    required property var modelData
                                    height: 24
                                    width: actLabel.implicitWidth + 16
                                    radius: 6
                                    color: actMa.pressed ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.3) : (actHov.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.2) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12))

                                    Text {
                                        id: actLabel
                                        anchors.centerIn: parent
                                        text: modelData.text || I18n.t("common.actions.open")
                                        color: Theme.accent
                                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                                    }

                                    HoverHandler { id: actHov }
                                    MouseArea {
                                        id: actMa
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (typeof NotificationStore !== "undefined" && notifDel.itemId >= 0) {
                                                NotificationStore.invokeAction(notifDel.itemId, modelData.id || "")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
