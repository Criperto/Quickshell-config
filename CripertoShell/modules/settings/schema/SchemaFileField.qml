import QtQuick
import CripertoShell 1.0

Item {
    id: ff

    property var entry
    property string moduleId: ""
    property string labelText: ""
    property var contextMenu: null

    readonly property string val: {
        if (!ff.entry) return "";
        var v = ConfigRegistry.getValue(ff.moduleId, ff.entry.key);
        return v === undefined ? (ff.entry.default ?? "") : v;
    }

    width: parent ? parent.width : 0
    implicitHeight: pickerField.implicitHeight

    PathPickerField {
        id: pickerField
        anchors.left: parent.left
        anchors.right: parent.right
        title: ff.labelText
        value: ff.val
        isDirectory: !!(ff.entry && ff.entry.type === "directory")
        multiPath: !!(ff.entry && (ff.entry.multiple === true || ff.entry.multiPath === true))
        filter: (ff.entry && ff.entry.filter) ? ff.entry.filter : ""
        contextMenu: ff.contextMenu
        onValChanged: newVal => {
            if (ff.entry)
                ConfigRegistry.setValue(ff.moduleId, ff.entry.key, newVal);
        }
    }
}
