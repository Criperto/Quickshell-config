import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

// PowerProfileSubmenu.qml — Submenú selector de perfil de energía (CpuPowerService).
Item {
    id: root

    required property var panelRoot
    required property var morphingCard

    readonly property color contentColor: (panelRoot && panelRoot.wifiOffTextColor !== undefined)
        ? panelRoot.wifiOffTextColor
        : Theme.text
    readonly property color mutedContentColor: Qt.rgba(contentColor.r, contentColor.g, contentColor.b, 0.68)
    readonly property var currentModeObj: CpuPowerService.modeForKey(CpuPowerService.currentProfile)
    readonly property real targetCardWidth: (morphingCard && morphingCard.expandedWidth > 0)
        ? morphingCard.expandedWidth
        : ((panelRoot && panelRoot.width > 0) ? Math.max(300, panelRoot.width - 32) : 388)

    implicitHeight: mainLayout.implicitHeight + 28

    ColumnLayout {
        id: mainLayout
        spacing: 10
        x: 14
        y: 14
        width: Math.max(240, root.targetCardWidth - 28)
        height: Math.max(implicitHeight, root.height - 28)

        SubmenuHeader {
            contentColor: root.contentColor
            backRadius: 10
            backIconSize: 16
            backBgColor: Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.10)
            backHoverColor: Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.16)
            backPressColor: Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.22)
            animateBack: true
            iconSource: Theme.iconsPath + (root.currentModeObj && root.currentModeObj.icon ? root.currentModeObj.icon : "balance.svg")
            iconSize: 18
            title: I18n.t("applets.quicksettings.power_profile", "Energía")
            titlePixelSize: Theme.fontSizeSubheading
            subtitle: GamemodeService.isLocked
                ? I18n.t("applets.quicksettings.gamemode_locked", "Por ahorro")
                : I18n.t("applets.powerprofile.subtitle", "Elegí el perfil de rendimiento")
            subtitleColor: root.mutedContentColor
            subtitlePixelSize: Theme.fontSizeSmall
            onBackClicked: {
                if (root.panelRoot && typeof root.panelRoot.closePowerMenu === "function") {
                    root.panelRoot.closePowerMenu();
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: root.contentColor
            opacity: 0.16
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            Repeater {
                model: CpuPowerService.modes || []

                delegate: Rectangle {
                    id: profBtn
                    required property var modelData

                    readonly property bool isCurrent: CpuPowerService.currentProfile === modelData.key
                    readonly property color fg: isCurrent ? Theme.textOn(Theme.accent) : root.contentColor
                    readonly property string labelText: modelData.labelKey
                        ? I18n.t(modelData.labelKey)
                        : (modelData.label || modelData.key)

                    Layout.fillWidth: true
                    Layout.minimumHeight: 46
                    Layout.preferredHeight: 46
                    Layout.maximumHeight: 64
                    Layout.fillHeight: true
                    radius: 12
                    border.width: 0
                    color: isCurrent
                        ? Theme.accent
                        : (profMa.containsPress
                            ? Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.16)
                            : (profMa.containsMouse
                                ? Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.11)
                                : Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.06)))

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 160; easing.type: Easing.OutCubic }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Image {
                            width: 18
                            height: 18
                            source: Theme.iconsPath + (modelData.icon || "balance.svg")
                            sourceSize: Qt.size(18, 18)
                            fillMode: Image.PreserveAspectFit
                            layer.enabled: visible
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: profBtn.fg
                            }
                        }

                        Text {
                            text: profBtn.labelText
                            color: profBtn.fg
                            font {
                                family: Theme.fontFamily
                                pixelSize: Theme.fontSizeSubheading
                                bold: profBtn.isCurrent
                            }
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Image {
                            visible: profBtn.isCurrent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "check.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: visible
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: profBtn.fg
                            }
                        }
                    }

                    MouseArea {
                        id: profMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: CpuPowerService.setProfile(profBtn.modelData.key)
                    }
                }
            }
        }
    }
}
