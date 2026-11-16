// AboutDistro.qml — vista "Acerca de → Distribución".
//
// Usa AboutHeroBanner (carrusel diagonal animado con 3 modos de color, logo
// mitad dentro/fuera sin 3D, título blanco con sombra y URL exterior) más
// columna de botones por ANSI_COLOR (fallback top-1 SVG) y tarjeta de sistema.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    readonly property var bannerColors: {
        if (DistroInfo.svgColors && DistroInfo.svgColors.length >= 2)
            return DistroInfo.svgColors;
        if (DistroInfo.ansiGradientColors && DistroInfo.ansiGradientColors.length >= 2)
            return DistroInfo.ansiGradientColors;
        return [];
    }
    readonly property bool useLogoFallback: bannerColors.length < 2 && DistroInfo.logoPath !== ""

    readonly property color baseBtnColor: {
        if (DistroInfo.ansiColor !== "")
            return Qt.color(DistroInfo.ansiColor);
        if (DistroInfo.svgTopColor !== "")
            return Qt.color(DistroInfo.svgTopColor);
        return Theme.accent;
    }
    readonly property real baseBtnHue: baseBtnColor.hsvHue >= 0 ? baseBtnColor.hsvHue : 0
    readonly property real baseBtnSat: baseBtnColor.hsvSaturation
    readonly property real baseBtnVal: baseBtnColor.hsvValue

    readonly property color readableBtnColor: Qt.hsva(
        baseBtnHue,
        baseBtnSat > 0.08 ? Math.max(0.25, baseBtnSat * 0.72) : baseBtnSat,
        Math.min(1.0, Math.max(0.84, baseBtnVal + 0.25)),
        1.0
    )

    readonly property var actionButtons: [
        { icon: "folder.svg",      label: I18n.t("config.distro.docs"),    url: DistroInfo.docsUrl    },
        { icon: "headphones.svg",  label: I18n.t("config.distro.support"), url: DistroInfo.supportUrl },
        { icon: "alert.svg",       label: I18n.t("config.distro.bug"),     url: DistroInfo.bugUrl     },
        { icon: "shield-lock.svg", label: I18n.t("config.distro.privacy"), url: DistroInfo.privacyUrl }
    ]

    readonly property var systemRows: [
        {
            label: I18n.t("config.distro.distro_type", "Tipo de distribución") + ":",
            value: DistroInfo.idLike !== "" ? DistroInfo.idLike : (DistroInfo.id !== "" ? DistroInfo.id : "—")
        },
        {
            label: I18n.t("config.distro.version", "Versión") + ":",
            value: DistroInfo.version !== "" ? DistroInfo.version : "—"
        },
        {
            label: I18n.t("config.distro.kernel", "Kernel") + ":",
            value: DistroInfo.kernelVersion !== "" ? DistroInfo.kernelVersion : "—"
        },
        {
            label: I18n.t("config.distro.packages", "Paquetes") + ":",
            value: DistroInfo.packageCount !== "" ? DistroInfo.packageCount : "—"
        }
    ]

    Component.onCompleted: DistroInfo.loadExtras()

    Flickable {
        id: scroll

        anchors.fill: parent
        contentHeight: col.implicitHeight + 16
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: col

            x: 10
            width: scroll.width - 20 - vbar.reservedSpace
            spacing: 14

            // ── Header ───────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                spacing: 4

                Text {
                    text: I18n.t("config.distro.title")
                    color: Theme.text

                    font {
                        pixelSize: 22
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }

                Text {
                    text: I18n.t("config.distro.subtitle")
                    color: Theme.muted

                    font {
                        pixelSize: 12
                        family: Theme.fontFamily
                    }
                }
            }

            AboutHeroBanner {
                Layout.fillWidth: true
                title: DistroInfo.prettyName !== ""
                    ? DistroInfo.prettyName
                    : (DistroInfo.name !== "" ? DistroInfo.name : I18n.t("config.distro.unknown"))
                url: DistroInfo.homeUrl
                logoSource: DistroInfo.logoPath
                fallbackIcon: "lightbulb.svg"
                bannerColors: root.bannerColors
                useLogoFallback: root.useLogoFallback
                fallbackColor: Theme.accent
            }

            // ── Sección Inferior: Botones (Izq) + Tarjeta Sistema (Der) ──
            GridLayout {
                id: lowerGrid

                readonly property bool stacked: col.width < 460

                Layout.fillWidth: true
                columns: stacked ? 1 : 2
                columnSpacing: 14
                rowSpacing: 14

                ColumnLayout {
                    id: actionsCol

                    Layout.fillWidth: true
                    Layout.preferredWidth: lowerGrid.stacked ? -1 : 1
                    Layout.alignment: Qt.AlignTop
                    spacing: 10

                    Repeater {
                        model: root.actionButtons

                        delegate: AboutActionButton {
                            required property var modelData

                            Layout.fillWidth: true
                            icon: modelData.icon
                            label: modelData.label
                            url: modelData.url
                            baseColor: root.baseBtnColor
                            foregroundColor: root.readableBtnColor
                        }
                    }
                }

                Rectangle {
                    id: infoCard

                    Layout.fillWidth: true
                    Layout.preferredWidth: lowerGrid.stacked ? -1 : 1
                    Layout.alignment: Qt.AlignTop
                    implicitHeight: lowerGrid.stacked
                        ? (infoCol.implicitHeight + 32)
                        : Math.max(infoCol.implicitHeight + 32, actionsCol.implicitHeight)
                    radius: 12
                    color: Qt.hsva(root.baseBtnHue, root.baseBtnSat, root.baseBtnVal, 0.18)
                    border.width: 1
                    border.color: Qt.hsva(root.baseBtnHue, root.baseBtnSat, root.baseBtnVal, 0.26)

                    ColumnLayout {
                        id: infoCol

                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: 16
                        }
                        spacing: 14

                        Repeater {
                            model: root.systemRows

                            delegate: RowLayout {
                                required property var modelData

                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    text: modelData.label
                                    color: Qt.hsva(Theme.text.hsvHue < 0 ? 0 : Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.65)
                                    elide: Text.ElideRight

                                    font {
                                        pixelSize: Theme.fontSizeBody
                                        family: Theme.fontFamily
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.value
                                    color: root.readableBtnColor
                                    elide: Text.ElideRight

                                    font {
                                        pixelSize: Theme.fontSizeBody
                                        bold: true
                                        family: Theme.fontFamilyMonospace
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
