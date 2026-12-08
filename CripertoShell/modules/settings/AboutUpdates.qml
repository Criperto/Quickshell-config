// AboutUpdates.qml — vista "Acerca de → Actualizar Shell".
//
// Estética alineada con AboutDistro/AboutThisPC sin hero banners ni logos:
// header de texto plano, SpecCard para estado de repos/dot/paquetes,
// SettingsRow + SettingsSwitch para alcance y SettingsActionButton para acciones.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    function _formatRepoStatus(status, behind, isGitDev, dirty) {
        if (!UpdateState.hasChecked)
            return I18n.t("config.updates.status_not_checked", "Not checked yet");
        if (dirty && isGitDev)
            return I18n.t("config.updates.status_dirty", "Local uncommitted changes (protected)");
        if (status === "offline" || UpdateState.offline)
            return I18n.t("config.updates.status_offline", "Offline / remote unreachable");
        if (behind > 0)
            return I18n.t("config.updates.status_behind", "{count} update(s) available").replace("{count}", String(behind));
        if (status === "up_to_date")
            return I18n.t("config.updates.status_uptodate", "Up to date");
        return I18n.t("config.updates.status_local", "Installed cleanly");
    }

    function _formatCommitPair(branch, localSha, remoteSha, behind) {
        var b = branch || "main";
        var l = localSha ? localSha.substring(0, 7) : "—";
        if (behind > 0 && remoteSha) {
            return b + " · " + l + " -> " + remoteSha.substring(0, 7);
        }
        return b + " · " + l;
    }

    function _formatPackagesValue() {
        if (!UpdateState.hasChecked)
            return I18n.t("config.updates.status_not_checked", "Not checked yet");
        var pac = UpdateState.missingPacmanPkgs ? UpdateState.missingPacmanPkgs.length : 0;
        var aur = UpdateState.missingAurPkgs ? UpdateState.missingAurPkgs.length : 0;
        var notes = UpdateState.notesUpdateAvailable ? 1 : 0;
        var total = pac + aur + notes;
        if (total === 0)
            return I18n.t("config.updates.pkgs_none", "All declared packages installed");
        var chunks = [];
        if (pac > 0) chunks.push("Pacman: " + pac);
        if (aur > 0) chunks.push("AUR: " + aur);
        if (notes > 0) chunks.push("criperto-notes");
        return I18n.t("config.updates.pkgs_pending", "{count} new package(s)").replace("{count}", String(total)) + " (" + chunks.join(" · ") + ")";
    }

    function _formatMissingList() {
        var all = [];
        var pac = UpdateState.missingPacmanPkgs || [];
        var aur = UpdateState.missingAurPkgs || [];
        for (var i = 0; i < pac.length; i++) all.push(pac[i]);
        for (var j = 0; j < aur.length; j++) all.push("aur/" + aur[j]);
        if (UpdateState.notesUpdateAvailable) {
            var tag = UpdateState.notesRemoteVersion ? ("criperto-notes " + UpdateState.notesRemoteVersion) : "criperto-notes";
            all.push(tag);
        }
        return all.length > 0 ? all.join(", ") : "—";
    }

    function _formatDotsValue() {
        if (!UpdateState.hasChecked)
            return I18n.t("config.updates.status_not_checked", "Not checked yet");
        if (UpdateState.dotsOutdatedCount === 0)
            return I18n.t("config.updates.dots_none", "No pending upstream changes");
        var msg = I18n.t("config.updates.dots_pending", "{count} updated file(s) available").replace("{count}", String(UpdateState.dotsOutdatedCount));
        if (UpdateState.dotsConflictCount > 0) {
            msg += " · " + I18n.t("config.updates.dots_conflicts", "{count} modified locally").replace("{count}", String(UpdateState.dotsConflictCount));
        }
        return msg;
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

            // Fila de estado general y botones de acción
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
                    onClicked: UpdateState.checkUpdates(false)
                }

                SettingsActionButton {
                    text: I18n.t("config.updates.btn_update", "Update in terminal")
                    iconSource: Theme.iconsPath + "download.svg"
                    btnColor: UpdateState.hasUpdates ? Theme.success : Theme.accent
                    active: !UpdateState.checking
                    onClicked: UpdateState.launchUpdateTerminal()
                }

                Item {
                    Layout.fillWidth: true
                }

                Text {
                    visible: UpdateState.hasChecked && UpdateState.lastCheckedAt !== ""
                    text: UpdateState.offline
                        ? I18n.t("config.updates.status_offline", "Offline")
                        : (UpdateState.hasUpdates
                            ? I18n.t("config.updates.summary_pending", "{count} pending").replace("{count}", String(UpdateState.totalUpdatesCount))
                            : I18n.t("config.updates.status_uptodate", "Up to date"))
                    color: UpdateState.offline
                        ? Theme.warning
                        : (UpdateState.hasUpdates ? Theme.accent : Theme.success)
                    font {
                        pixelSize: Theme.fontSizeBodySecondary
                        bold: true
                        family: Theme.fontFamily
                    }
                }
            }

            Text {
                visible: UpdateState.lastError !== ""
                text: UpdateState.lastError
                color: Theme.danger
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                font {
                    pixelSize: Theme.fontSizeBodySecondary
                    family: Theme.fontFamily
                }
            }

            // Tarjeta 1: CripertoShell
            SpecCard {
                title: "CripertoShell"
                icon: "settings.svg"
                rows: [
                    {
                        label: I18n.t("config.updates.label_status", "Status"),
                        value: root._formatRepoStatus(UpdateState.qsStatus, UpdateState.qsBehind, UpdateState.qsIsGitDev, UpdateState.qsDirty)
                    },
                    {
                        label: I18n.t("config.updates.label_branch", "Branch / Commit"),
                        value: root._formatCommitPair(UpdateState.qsBranch, UpdateState.qsLocalCommit, UpdateState.qsRemoteCommit, UpdateState.qsBehind)
                    },
                    {
                        label: I18n.t("config.updates.label_user_confs", "User settings"),
                        value: I18n.t("config.updates.user_confs_preserved", "~/.config/cripertoshell/*.conf preserved (missing configs auto-regenerate)")
                    }
                ]
            }

            // Tarjeta 2: Hyprland-config
            SpecCard {
                title: "Hyprland"
                icon: "monitor.svg"
                rows: [
                    {
                        label: I18n.t("config.updates.label_status", "Status"),
                        value: root._formatRepoStatus(UpdateState.hyprStatus, UpdateState.hyprBehind, UpdateState.hyprIsGitDev, UpdateState.hyprDirty)
                    },
                    {
                        label: I18n.t("config.updates.label_branch", "Branch / Commit"),
                        value: root._formatCommitPair(UpdateState.hyprBranch, UpdateState.hyprLocalCommit, UpdateState.hyprRemoteCommit, UpdateState.hyprBehind)
                    },
                    {
                        label: I18n.t("config.updates.label_hypr_layers", "Update policy"),
                        value: I18n.t("config.updates.hypr_policy", "Updates defaults/, conf/ & overwrites scripts/; keeps local/*.local.lua ({count})").replace("{count}", String(UpdateState.hyprLocalOverrides))
                    }
                ]
            }

            // Tarjeta 3: CripertoOS, otros .confs y paquetes
            SpecCard {
                title: I18n.t("config.updates.card_extras", "Packages & Optional Dotfiles")
                icon: "download.svg"
                rows: [
                    {
                        label: "CripertoOS",
                        value: root._formatRepoStatus(UpdateState.osStatus, UpdateState.osBehind, false, false) + " (" + root._formatCommitPair(UpdateState.osBranch, UpdateState.osLocalCommit, UpdateState.osRemoteCommit, UpdateState.osBehind) + ")"
                    },
                    {
                        label: I18n.t("config.updates.label_new_pkgs", "New packages"),
                        value: root._formatPackagesValue()
                    },
                    {
                        label: I18n.t("config.updates.label_pkg_list", "Pending list"),
                        value: root._formatMissingList()
                    },
                    {
                        label: I18n.t("config.updates.label_optional_dots", "Optional .confs"),
                        value: root._formatDotsValue()
                    }
                ]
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
