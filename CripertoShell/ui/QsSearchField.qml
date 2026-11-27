import QtQuick
import CripertoShell 1.0

// QsSearchField.qml — Search field wrapping QsTextField with search icon, clear button, and Escape clear.
QsTextField {
    id: root

    leadingIcon: Theme.iconsPath + "search.svg"
    clearable: true
    placeholderText: I18n.t("common.actions.search", "Search")

    Keys.onEscapePressed: event => {
        if (root.text !== "") {
            root.clear()
            event.accepted = true
        } else {
            event.accepted = false
        }
    }
}
