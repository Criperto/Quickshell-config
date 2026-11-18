import "."
import QtQuick
import CripertoShell 1.0

// NetworkActionButton.qml — Alias unificado sobre SettingsActionButton para vistas de red.
SettingsActionButton {
    property bool subtle: false
    implicitHeight: 30
    fontSize: 11
    iconSize: text !== "" ? 13 : 14
    iconSpacing: 5
}
