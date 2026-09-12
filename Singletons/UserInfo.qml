// UserInfo.qml — username + avatar para header del sidebar de ConfigApp.
//
// Avatar: probamos AccountsService primero (estándar GNOME/KDE para foto de
// perfil del sistema), luego ~/.face como fallback. Si ninguno existe, la UI
// muestra fallback visual (círculo accent + inicial del username).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string username: Quickshell.env("USER") ?? "user"
    readonly property string homeDir:  Quickshell.env("HOME") ?? ""
    readonly property string initial: username.length > 0 ? username.charAt(0).toUpperCase() : "?"

    readonly property string _accountsServicePath: "/var/lib/AccountsService/icons/" + username
    readonly property string _facePath:            homeDir + "/.face"

    property string avatarPath: ""

    FileView {
        id: asView
        path: root._accountsServicePath
        preload: true
        printErrors: false
        onLoaded:     root.avatarPath = "file://" + root._accountsServicePath
        onLoadFailed: faceView.reload()  // fallback a ~/.face
    }

    FileView {
        id: faceView
        path: root._facePath
        preload: false
        printErrors: false
        onLoaded:     root.avatarPath = "file://" + root._facePath
        onLoadFailed: root.avatarPath = ""
    }
}
