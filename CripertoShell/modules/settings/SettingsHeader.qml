import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

ColumnLayout {
    id: hdr

    property string title: ""
    property string icon: ""
    property bool lineOnly: false
    property bool centered: false
    property bool isSubheader: false
    property int topSpacing: 8
    property int bottomSpacing: isSubheader ? 2 : 4
    property real lineAlpha: lineOnly ? 0.07 : 0.08
    property real titlePixelSize: Theme.fontSizeBodySecondary

    Layout.fillWidth: true
    spacing: 0

    Item {
        visible: hdr.topSpacing > 0
        Layout.fillWidth: true
        height: hdr.topSpacing
    }

    // Standard header (title + bottom line) or icon header
    RowLayout {
        visible: !hdr.lineOnly && !hdr.centered && !hdr.isSubheader
        Layout.fillWidth: true
        Layout.bottomMargin: hdr.icon !== "" ? 4 : 2
        spacing: 6

        Image {
            visible: hdr.icon !== ""
            width: 13
            height: 13
            sourceSize: Qt.size(13, 13)
            source: hdr.icon !== "" ? (Theme.iconsPath + hdr.icon) : ""
            layer.enabled: visible
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.muted
            }
        }

        Text {
            text: hdr.title
            color: hdr.icon !== "" ? Theme.muted : Theme.accent
            font {
                pixelSize: hdr.icon !== "" ? Theme.fontSizeCaption : hdr.titlePixelSize
                bold: true
                family: Theme.fontFamily
                capitalization: Font.AllUppercase
                letterSpacing: 1.2
            }
        }

        Item { Layout.fillWidth: true }
    }

    // Subheader (accent bar + title)
    RowLayout {
        visible: !hdr.lineOnly && hdr.isSubheader
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            width: 3
            height: 12
            radius: 1.5
            color: Theme.accent
        }

        Text {
            text: hdr.title
            color: Theme.text
            Layout.fillWidth: true
            font {
                pixelSize: Theme.fontSizeSmall
                bold: true
                family: Theme.fontFamily
                letterSpacing: 0.5
            }
        }
    }

    // Centered divider (--- LABEL ---)
    RowLayout {
        visible: !hdr.lineOnly && !hdr.isSubheader && hdr.centered
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, hdr.lineAlpha)
        }

        Text {
            text: hdr.title
            color: Theme.muted
            font {
                pixelSize: Theme.fontSizeCaption
                bold: true
                family: Theme.fontFamily
                capitalization: Font.AllUppercase
                letterSpacing: 1.6
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, hdr.lineAlpha)
        }
    }

    Rectangle {
        visible: hdr.lineOnly || (!hdr.centered && !hdr.isSubheader && hdr.icon === "")
        Layout.fillWidth: true
        height: 1
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, hdr.lineAlpha)
    }

    Item {
        visible: hdr.bottomSpacing > 0
        Layout.fillWidth: true
        height: hdr.bottomSpacing
    }
}
