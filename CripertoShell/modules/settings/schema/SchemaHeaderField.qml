import QtQuick
import CripertoShell 1.0

SettingsHeader {
    id: hf

    property var entry
    property string moduleId: ""

    width: parent ? parent.width : implicitWidth
    title: hf.entry ? (isSubheader ? (hf.entry.subheader || "") : (hf.entry.header || "")) : ""
}
