// AboutUpdates.qml — vista "Acerca de → Actualizar Shell".
//
// Estética alineada con AboutDistro/AboutThisPC sin hero banners ni logos:
// header plano, tarjeta única de estado accionable y toggles de alcance.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts

Item {
    id: root

    readonly property bool hasPendingPackages: UpdateState.installMissingPackages && UpdateState.missingPkgsCount > 0
    readonly property bool hasPendingDots: UpdateState.includeOptionalDots && UpdateState.dotsOutdatedCount > 0
    readonly property bool hasPendingUpdates:
        UpdateState.qsBehind > 0 ||
        UpdateState.hyprBehind > 0 ||
        UpdateState.osBehind > 0 ||
        hasPendingPackages ||
        hasPendingDots

    readonly property bool hasProtectedChanges:
        (UpdateState.qsDirty && UpdateState.qsIsGitDev) ||
        (UpdateState.hyprDirty && UpdateState.hyprIsGitDev)

    readonly property string statusMode: {
        if (UpdateState.checking) return "checking";
        if (UpdateState.lastError !== "") return "error";
        if (UpdateState.offline) return "offline";
        if (!UpdateState.hasChecked) return "idle";
        if (hasPendingUpdates) return "available";
        return "uptodate";
    }

    readonly property color statusColor: {
        switch (statusMode) {
        case "checking":  return Theme.accent;
        case "error":     return Theme.danger;
        case "offline":   return Theme.warning;
        case "available": return Theme.accent;
        case "uptodate":  return Theme.success;
        default:          return Theme.muted;
        }
    }

    readonly property string statusIcon: {
        switch (statusMode) {
        case "error":     return Theme.iconsPath + "alert.svg";
        case "offline":   return Theme.iconsPath + "wifi-off.svg";
        case "available": return Theme.iconsPath + "download.svg";
        case "uptodate":  return Theme.iconsPath + "check.svg";
        default:          return Theme.iconsPath + "refresh.svg";
        }
    }

    readonly property string statusTitle: {
        switch (statusMode) {
        case "checking":  return I18n.t("config.updates.state_checking_title", "Checking for updates...");
        case "error":     return I18n.t("config.updates.state_error_title", "Couldn't check for updates");
        case "offline":   return I18n.t("config.updates.state_offline_title", "No internet connection");
        case "available": return I18n.t("config.updates.state_available_title", "Updates available");
        case "uptodate":  return I18n.t("config.updates.state_uptodate_title", "You're up to date");
        default:          return I18n.t("config.updates.state_idle_title", "Ready to check");
        }
    }

    readonly property string statusSubtitle: {
        switch (statusMode) {
        case "checking":
            return I18n.t("config.updates.state_checking_desc", "Checking CripertoShell, Hyprland and packages...");
        case "error":
            return UpdateState.lastError;
        case "offline":
            return I18n.t("config.updates.state_offline_desc", "Check your network connection and try again.");
        case "available":
            return I18n.t("config.updates.state_available_desc", "New changes are ready to review and install in terminal.");
        case "uptodate": {
            var base = I18n.t("config.updates.state_uptodate_desc", "CripertoShell, Hyprland and your base setup are current.");
            var checked = _formatCheckedTime(UpdateState.lastCheckedAt);
            return checked !== ""
                ? (base + " · " + I18n.t("config.updates.checked_at", "Checked {time}").replace("{time}", checked))
                : base;
        }
        default:
            return I18n.t("config.updates.state_idle_desc", "Check if there are pending updates to apply.");
        }
    }

    readonly property var pendingBreakdown: {
        if (!UpdateState.hasChecked || UpdateState.checking || UpdateState.offline)
            return [];

        var items = [];
        if (UpdateState.qsBehind > 0) {
            items.push({
                "label": "CripertoShell",
                "badge": "+" + String(UpdateState.qsBehind),
                "detail": ""
            });
        }
        if (UpdateState.hyprBehind > 0) {
            items.push({
                "label": "Hyprland",
                "badge": "+" + String(UpdateState.hyprBehind),
                "detail": ""
            });
        }
        if (UpdateState.osBehind > 0) {
            items.push({
                "label": "CripertoOS",
                "badge": "+" + String(UpdateState.osBehind),
                "detail": ""
            });
        }
        if (root.hasPendingPackages) {
            items.push({
                "label": I18n.t("config.updates.label_new_pkgs", "New packages"),
                "badge": String(UpdateState.missingPkgsCount),
                "detail": root._formatMissingList()
            });
        }
        if (root.hasPendingDots) {
            var dotsInfo = I18n.t("config.updates.dots_pending", "{count} updated file(s) available")
                .replace("{count}", String(UpdateState.dotsOutdatedCount));
            if (UpdateState.dotsConflictCount > 0) {
                dotsInfo += " · " + I18n.t("config.updates.dots_conflicts", "{count} modified locally")
                    .replace("{count}", String(UpdateState.dotsConflictCount));
            }
            items.push({
                "label": I18n.t("config.updates.label_optional_dots", "Optional .confs"),
                "badge": String(UpdateState.dotsOutdatedCount),
                "detail": dotsInfo
            });
        }
        return items;
    }

    function _formatCheckedTime(iso) {
        if (!iso) return "";
        var d = new Date(iso);
        if (isNaN(d.getTime())) return "";
        var hh = ("0" + d.getHours()).slice(-2);
        var mm = ("0" + d.getMinutes()).slice(-2);
        return hh + ":" + mm;
    }

    function _formatMissingList() {
        var all = [];
        var pac = UpdateState.missingPacmanPkgs || [];
        var aur = UpdateState.missingAurPkgs || [];
        for (var i = 0; i < pac.length; i++) all.push(pac[i]);
        for (var j = 0; j < aur.length; j++) all.push("aur/" + aur[j]);
        if (UpdateState.notesUpdateAvailable) {
            var tag = UpdateState.notesRemoteVersion
                ? ("criperto-notes " + UpdateState.notesRemoteVersion)
                : "criperto-notes";
            all.push(tag);
        }
        return all.join(", ");
    }

    function _formatDevSummary() {
        var parts = [];
        if (UpdateState.qsBranch)
            parts.push("QS " + UpdateState.qsBranch + (UpdateState.qsLocalCommit ? " · " + UpdateState.qsLocalCommit.substring(0, 7) : ""));
        if (UpdateState.hyprBranch)
            parts.push("Hypr " + UpdateState.hyprBranch + (UpdateState.hyprLocalCommit ? " · " + UpdateState.hyprLocalCommit.substring(0, 7) : ""));
        return parts.join("  |  ");
    }

    Component.onCompleted: {
        if (!UpdateState.hasChecked && !UpdateState.checking) {
            UpdateState.checkUpdates(false);
        }
    }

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

            // Header plano (sin hero banner ni logos)
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                spacing: 4

                Text {
                    text: I18n.t("config.updates.title", "Update Shell")
                    color: Theme.text
                    font {
                        pixelSize: Theme.fontSizeDisplay
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }

                Text {
                    text: I18n.t("config.updates.subtitle", "Manage CripertoShell, Hyprland defaults and system dotfiles updates")
                    color: Theme.muted
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                    font {
                        pixelSize: Theme.fontSizeBody
                        family: Theme.fontFamily
                    }
                }
            }

            // Tarjeta única de estado + acciones + detalle condicional únicamente si hay novedades
            Rectangle {
                id: statusCard

                readonly property bool highlighted:
                    root.statusMode === "available" ||
                    root.statusMode === "offline" ||
                    root.statusMode === "error"

                Layout.fillWidth: true
                implicitHeight: statusCardCol.implicitHeight + 28
                radius: Theme.radiusMd
                color: highlighted
                    ? Theme.tint(root.statusColor, 0.08)
                    : Theme.tint(Theme.text, 0.04)
                border.width: 1
                border.color: highlighted
                    ? Theme.tint(root.statusColor, 0.22)
                    : Theme.borderSubtle

                ColumnLayout {
                    id: statusCardCol

                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: 14
                    }
                    spacing: 12

                    // Cabecera de estado
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 38
                            Layout.preferredHeight: 38
                            Layout.alignment: Qt.AlignTop
                            radius: 19
                            color: Theme.tint(root.statusColor, 0.16)

                            Image {
                                id: statusBadgeIcon
                                anchors.centerIn: parent
                                width: 18
                                height: 18
                                source: root.statusIcon
                                sourceSize: Qt.size(width, height)
                                smooth: true
                                layer.enabled: visible

                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: root.statusColor
                                }

                                NumberAnimation on rotation {
                                    from: 0
                                    to: 360
                                    duration: 900
                                    loops: Animation.Infinite
                                    running: UpdateState.checking
                                        && root.visible
                                        && (root.Window.window ? root.Window.window.visible : false)
                                        && Theme.animationsEnabled
                                        && !GamemodeService.gamemodeActive
                                    onStopped: statusBadgeIcon.rotation = 0
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: root.statusTitle
                                color: Theme.text
                                wrapMode: Text.WordWrap
                                font {
                                    pixelSize: Theme.fontSizeSubheading
                                    bold: true
                                    family: Theme.fontFamilyDisplay
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: root.statusSubtitle
                                color: root.statusMode === "error" ? Theme.danger : Theme.muted
                                wrapMode: Text.WordWrap
                                font {
                                    pixelSize: Theme.fontSizeBodySecondary
                                    family: Theme.fontFamily
                                }
                            }
                        }
                    }

                    // Desglose compacto (solo cuando existen cambios pendientes o repos dev protegidos)
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: root.pendingBreakdown.length > 0 || root.hasProtectedChanges
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Theme.borderSubtle
                        }

                        Repeater {
                            model: root.pendingBreakdown

                            delegate: ColumnLayout {
                                required property var modelData

                                Layout.fillWidth: true
                                spacing: 2

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        width: 6
                                        height: 6
                                        radius: 3
                                        color: Theme.accent
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.label || ""
                                        color: Theme.text
                                        font {
                                            pixelSize: Theme.fontSizeBody
                                            bold: true
                                            family: Theme.fontFamily
                                        }
                                    }

                                    Text {
                                        text: modelData.badge || ""
                                        color: Theme.accent
                                        font {
                                            pixelSize: Theme.fontSizeBodySecondary
                                            bold: true
                                            family: Theme.fontFamily
                                        }
                                    }
                                }

                                Text {
                                    visible: (modelData.detail || "") !== ""
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 14
                                    text: modelData.detail || ""
                                    color: Theme.muted
                                    wrapMode: Text.WordWrap
                                    font {
                                        pixelSize: Theme.fontSizeSmall
                                        family: Theme.fontFamily
                                    }
                                }
                            }
                        }

                        RowLayout {
                            visible: root.hasProtectedChanges
                            Layout.fillWidth: true
                            spacing: 6

                            Image {
                                width: 13
                                height: 13
                                source: Theme.iconsPath + "info.svg"
                                sourceSize: Qt.size(width, height)
                                layer.enabled: visible

                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: Theme.muted
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: I18n.t("config.updates.status_dirty", "Local uncommitted changes (protected)")
                                color: Theme.muted
                                wrapMode: Text.WordWrap
                                font {
                                    pixelSize: Theme.fontSizeSmall
                                    family: Theme.fontFamily
                                }
                            }
                        }
                    }

                    // Botones de acción integrados en la tarjeta
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        SettingsActionButton {
                            text: UpdateState.checking
                                ? I18n.t("config.updates.btn_checking", "Checking...")
                                : I18n.t("config.updates.btn_check", "Check for updates")
                            iconSource: Theme.iconsPath + "refresh.svg"
                            iconSpin: UpdateState.checking
                            active: !UpdateState.checking
                            btnColor: root.hasPendingUpdates ? Theme.color8 : Theme.accent
                            textColor: root.hasPendingUpdates ? Theme.text : Theme.accent
                            onClicked: UpdateState.checkUpdates(false)
                        }

                        SettingsActionButton {
                            text: I18n.t("config.updates.btn_update", "Update in terminal")
                            iconSource: Theme.iconsPath + "download.svg"
                            active: !UpdateState.checking
                            btnColor: root.hasPendingUpdates ? Theme.success : Theme.color8
                            textColor: root.hasPendingUpdates ? Theme.success : Theme.text
                            onClicked: UpdateState.launchUpdateTerminal()
                        }

                        Item {
                            Layout.fillWidth: true
                        }
                    }

                    Text {
                        visible: TestConfig.devModeActive && UpdateState.hasChecked
                        Layout.fillWidth: true
                        text: root._formatDevSummary()
                        color: Theme.muted
                        elide: Text.ElideRight
                        font {
                            pixelSize: Theme.fontSizeSmall
                            family: Theme.fontFamilyMonospace
                        }
                    }
                }
            }

            // Opciones de actualización (SettingsRow + SettingsSwitch)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: I18n.t("config.updates.options_header", "Update options")
                    color: Theme.text
                    font {
                        pixelSize: Theme.fontSizeSubheading
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }

                SettingsRow {
                    title: I18n.t("config.updates.opt_notify_startup", "Notify when Quickshell starts")
                    comment: I18n.t("config.updates.opt_notify_startup_desc", "Checks once on session startup (skipped on qs-reload)")
                    SettingsSwitch {
                        checked: UpdateState.notifyOnStartup
                        onToggled: UpdateState.notifyOnStartup = !UpdateState.notifyOnStartup
                    }
                }

                SettingsRow {
                    title: I18n.t("config.updates.opt_pkgs", "Install new missing packages")
                    comment: I18n.t("config.updates.opt_pkgs_desc", "Lists new packages from packages.txt (pacman vs paru) without running a full system upgrade")
                    SettingsSwitch {
                        checked: UpdateState.installMissingPackages
                        onToggled: UpdateState.installMissingPackages = !UpdateState.installMissingPackages
                    }
                }

                SettingsRow {
                    title: I18n.t("config.updates.opt_dots", "Include optional dotfiles (OS/dots)")
                    comment: I18n.t("config.updates.opt_dots_desc", "Uses 3-way hash tracking with backup; protects modified XDG, terminal & app configs")
                    SettingsSwitch {
                        checked: UpdateState.includeOptionalDots
                        onToggled: UpdateState.includeOptionalDots = !UpdateState.includeOptionalDots
                    }
                }

                SettingsRow {
                    visible: UsersState.currentUserIsSudoer
                    title: I18n.t("config.updates.opt_syswide", "Sync /etc/skel and shared binaries")
                    comment: I18n.t("config.updates.opt_syswide_desc", "Keeps system-wide helpers and skeleton templates up to date")
                    SettingsSwitch {
                        checked: UpdateState.syncSystemWide
                        onToggled: UpdateState.syncSystemWide = !UpdateState.syncSystemWide
                    }
                }
            }
        }
    }
}
