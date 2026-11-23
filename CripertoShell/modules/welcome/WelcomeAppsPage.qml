import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

// WelcomeAppsPage.qml — Paso 4: selección e instalación de aplicaciones por categoría (iniciando por Navegadores).
Item {
    id: page

    property bool testMode: false
    property string selectedPkg: ""
    property string installingPkg: ""
    property string defaultDesktopId: ""
    property string errorText: ""
    property var browsersList: []
    property bool _catalogLoaded: false

    readonly property var browserPackages: [
        "firefox",
        "zen-browser-bin",
        "brave-bin",
        "librewolf",
        "chromium",
        "vivaldi",
        "helium-browser-bin",
        "floorp-bin",
        "falkon",
        "firefox-pure"
    ]

    readonly property bool isInstalling: installingPkg !== ""
    readonly property var selectedItem: {
        if (!selectedPkg) return null
        for (var i = 0; i < browsersList.length; i++) {
            if (browsersList[i] && browsersList[i].pkg === selectedPkg) return browsersList[i]
        }
        return null
    }
    readonly property bool hasPendingInstall: !!(selectedItem && !selectedItem.installed)

    signal completed()

    function _applyInitialSelection() {
        if (page.selectedPkg !== "") return
        var firstInstalled = ""
        var defNorm = (page.defaultDesktopId || "").toLowerCase()
        for (var i = 0; i < page.browsersList.length; i++) {
            var it = page.browsersList[i]
            if (!it || !it.installed) continue
            if (firstInstalled === "") firstInstalled = it.pkg
            if (defNorm !== "" && it.desktopId && it.desktopId.toLowerCase() === defNorm) {
                page.selectedPkg = it.pkg
                return
            }
        }
        if (firstInstalled !== "") {
            page.selectedPkg = firstInstalled
        }
    }

    function _applyBrowserDefaults(item) {
        if (!item) return
        var desk = (item.desktopId || "").trim()
        if (desk === "") {
            var base = item.pkg.replace(/-bin$/, "").replace(/-pure$/, "")
            desk = base + ".desktop"
        } else if (!desk.endsWith(".desktop")) {
            desk = desk + ".desktop"
        }
        var appId = desk.replace(/\.desktop$/i, "")

        if (page.testMode) {
            console.log("[Welcome TEST] Simulando MIME por defecto ->", desk, "y pinDockApp ->", appId)
            return
        }

        Quickshell.execDetached([
            "/bin/sh", "-c",
            "D=\"$1\"; A=\"$2\"; " +
            "xdg-settings set default-web-browser \"$D\" >/dev/null 2>&1 || true; " +
            "xdg-mime default \"$D\" x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml >/dev/null 2>&1 || true; " +
            "qs -c CripertoShell ipc call shell pinDockApp \"$A\" >/dev/null 2>&1 || true",
            "_", desk, appId
        ])
    }

    function _markInstalledInModel(pkgName, newInfo) {
        var copy = []
        var updated = null
        for (var i = 0; i < page.browsersList.length; i++) {
            var it = page.browsersList[i]
            if (it && it.pkg === pkgName) {
                var merged = Object.assign({}, it, {
                    installed: true,
                    desktopId: (newInfo && newInfo.desktopId) ? newInfo.desktopId : it.desktopId,
                    iconUrl: (newInfo && newInfo.iconUrl) ? newInfo.iconUrl : it.iconUrl,
                    name: (newInfo && newInfo.name) ? newInfo.name : it.name,
                    description: (newInfo && newInfo.description) ? newInfo.description : it.description
                })
                updated = merged
                copy.push(merged)
            } else {
                copy.push(it)
            }
        }
        page.browsersList = copy
        return updated
    }

    function commitAndProceed() {
        if (page.isInstalling) return
        page.errorText = ""

        var item = page.selectedItem
        if (!item) {
            page.completed()
            return
        }

        if (item.installed) {
            page._applyBrowserDefaults(item)
            page.completed()
            return
        }

        // Modo test: simula instalación sin ejecutar sudo/pacman ni alterar MIME/dock
        if (page.testMode) {
            page.installingPkg = item.pkg
            console.log("[Welcome TEST] Simulando instalación --noconfirm de", item.pkg, "(repoType=" + item.repoType + ")")
            testInstallTimer.restart()
            return
        }

        page.installingPkg = item.pkg
        installProc.stderrTail = ""
        var askpass = ConfigIO.shellDir + "/modules/polkit/asksudo"
        if (item.repoType === "pacman") {
            installProc.command = [
                "env", "SUDO_ASKPASS=" + askpass,
                "sudo", "-A", "pacman", "-S", "--needed", "--noconfirm", item.pkg
            ]
        } else {
            installProc.command = [
                "/bin/sh", "-c",
                "H=$(command -v paru || command -v yay || true); " +
                "if [ -z \"$H\" ]; then echo 'No se encontró helper AUR (paru/yay)' >&2; exit 127; fi; " +
                "env SUDO_ASKPASS=\"$1\" \"$H\" -S --needed --noconfirm --sudo sudo --sudoflags -A \"$2\"",
                "_", askpass, item.pkg
            ]
        }
        installProc.running = true
    }

    Timer {
        id: testInstallTimer
        interval: 900
        repeat: false
        onTriggered: {
            var pkg = page.installingPkg
            if (!pkg) return
            var updated = page._markInstalledInModel(pkg, null)
            page.defaultDesktopId = (updated && updated.desktopId) ? updated.desktopId : ""
            page._applyBrowserDefaults(updated)
            page.installingPkg = ""
            page.completed()
        }
    }

    Process {
        id: defaultBrowserProc
        running: true
        command: ["xdg-settings", "get", "default-web-browser"]
        stdout: StdioCollector {
            onStreamFinished: {
                page.defaultDesktopId = (text || "").trim()
                if (page._catalogLoaded) page._applyInitialSelection()
            }
        }
    }

    Process {
        id: catalogProc
        running: true
        command: [ConfigIO.qsHelperBin, "pkg-catalog"].concat(page.browserPackages)
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var parsed = JSON.parse((text || "[]").trim())
                    if (Array.isArray(parsed)) {
                        page.browsersList = parsed
                        page._catalogLoaded = true
                        page._applyInitialSelection()
                    }
                } catch (e) {
                    console.warn("[WelcomeAppsPage] Error parsing pkg-catalog:", e)
                }
            }
        }
    }

    Process {
        id: installProc
        property string stderrTail: ""
        running: false
        stderr: SplitParser {
            onRead: line => {
                if (line && line.trim() !== "") {
                    installProc.stderrTail = line.trim()
                }
            }
        }
        onExited: (code, status) => {
            var pkg = page.installingPkg
            if (code === 0) {
                postInstallProc.targetPkg = pkg
                postInstallProc.command = [ConfigIO.qsHelperBin, "pkg-catalog", pkg]
                postInstallProc.running = true
            } else {
                page.installingPkg = ""
                var msg = I18n.t("welcome.apps.install_error", "No se pudo instalar %1").replace("%1", pkg)
                if (installProc.stderrTail !== "") msg += " — " + installProc.stderrTail
                page.errorText = msg
            }
        }
    }

    Process {
        id: postInstallProc
        property string targetPkg: ""
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var info = null
                try {
                    var arr = JSON.parse((text || "[]").trim())
                    if (Array.isArray(arr) && arr.length > 0) info = arr[0]
                } catch (e) {}
                var updated = page._markInstalledInModel(postInstallProc.targetPkg, info)
                if (updated && updated.desktopId) {
                    page.defaultDesktopId = updated.desktopId
                }
                page._applyBrowserDefaults(updated)
                page.installingPkg = ""
                page.completed()
            }
        }
        onExited: (code, status) => {
            if (code !== 0 && page.installingPkg !== "") {
                var updated = page._markInstalledInModel(postInstallProc.targetPkg, null)
                page._applyBrowserDefaults(updated)
                page.installingPkg = ""
                page.completed()
            }
        }
    }

    Component.onDestruction: {
        testInstallTimer.stop()
        if (defaultBrowserProc.running) defaultBrowserProc.running = false
        if (catalogProc.running) catalogProc.running = false
        if (installProc.running) installProc.running = false
        if (postInstallProc.running) postInstallProc.running = false
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 36
        anchors.leftMargin: 44
        anchors.rightMargin: 44
        anchors.bottomMargin: 88
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: I18n.t("welcome.apps.title", "Configurar Aplicaciones")
                    color: Theme.text
                    font {
                        family: Theme.fontFamilyDisplay
                        pixelSize: Math.round(24 * Theme.fontSizeScale)
                        bold: true
                    }
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: I18n.t("welcome.apps.subtitle", "Elegí tus aplicaciones principales")
                    color: Theme.muted
                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeBody
                    }
                }
            }

            Rectangle {
                visible: page.testMode
                Layout.alignment: Qt.AlignTop
                implicitWidth: testPillLbl.implicitWidth + 18
                implicitHeight: 24
                radius: 12
                color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.18)
                border.width: 1
                border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.45)

                Text {
                    id: testPillLbl
                    anchors.centerIn: parent
                    text: I18n.t("welcome.apps.test_mode", "Modo test (sin instalar)")
                    color: Theme.warning
                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeSmall
                        bold: true
                    }
                }
            }
        }

        Rectangle {
            visible: page.errorText !== ""
            Layout.fillWidth: true
            implicitHeight: errLbl.implicitHeight + 16
            radius: 8
            color: Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.16)
            border.width: 1
            border.color: Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.45)

            Text {
                id: errLbl
                anchors.fill: parent
                anchors.margins: 8
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                text: page.errorText
                color: Theme.text
                wrapMode: Text.WordWrap
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeBodySecondary
                }
            }
        }

        Flickable {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: contentCol.implicitHeight + 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: CustomScrollBar { id: vbar }

            ColumnLayout {
                id: contentCol
                width: scroll.width - vbar.reservedSpace
                spacing: 12

                SettingsHeader {
                    title: I18n.t("welcome.apps.cat_browsers", "Navegadores")
                    topSpacing: 4
                    bottomSpacing: 2
                }

                GridLayout {
                    id: browsersGrid
                    Layout.fillWidth: true
                    columns: Math.max(1, Math.min(4, Math.floor((contentCol.width + 12) / 260)))
                    columnSpacing: 12
                    rowSpacing: 12

                    Repeater {
                        model: page.browsersList
                        delegate: WelcomeAppCard {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: Math.floor((browsersGrid.width - (browsersGrid.columns - 1) * browsersGrid.columnSpacing) / browsersGrid.columns)

                            pkg: modelData.pkg || ""
                            name: modelData.name || modelData.pkg || ""
                            description: modelData.description || ""
                            iconUrl: modelData.iconUrl || ""
                            installed: !!modelData.installed
                            isDefault: !!modelData.installed && page.defaultDesktopId !== "" && modelData.desktopId === page.defaultDesktopId
                            selected: page.selectedPkg === modelData.pkg
                            installing: page.installingPkg === modelData.pkg
                            interactionBlocked: page.isInstalling
                            onClicked: {
                                page.errorText = ""
                                page.selectedPkg = modelData.pkg
                            }
                        }
                    }
                }
            }
        }
    }
}
