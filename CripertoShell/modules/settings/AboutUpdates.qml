// AboutUpdates.qml — vista "Acerca de → Actualizar Shell".
//
// Estética alineada con todos los submenús de Settings:
// sin subfondo ni banners, botones con esquema Theme.accent, indicador único de carga
// (sin íconos duplicados girando), desglose condicional, rollback y selector de ramas activas.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts

Item {
    id: root

    property var _pendingScrollTarget: null

    readonly property bool hasPendingPackages: UpdateState.installMissingPackages && UpdateState.missingPkgsCount > 0
    readonly property bool hasPendingDots: UpdateState.includeOptionalDots && UpdateState.dotsOutdatedCount > 0
    readonly property bool hasDepsMetaSyncNeeded:
        UpdateState.depsMetaStatus === "missing" || UpdateState.depsMetaStatus === "outdated"
    readonly property bool hasPendingUpdates:
        UpdateState.qsBehind > 0 ||
        UpdateState.hyprBehind > 0 ||
        UpdateState.osBehind > 0 ||
        UpdateState.hasBranchSwitchPending ||
        UpdateState.hasIntegrityIssues ||
        hasPendingPackages ||
        hasPendingDots

    readonly property bool hasProtectedChanges:
        UpdateState.hasChecked &&
        !UpdateState.checking &&
        ((UpdateState.qsDirty && UpdateState.qsIsGitDev) ||
         (UpdateState.hyprDirty && UpdateState.hyprIsGitDev))

    readonly property string statusMode: {
        if (UpdateState.checking) return "checking";
        if (UpdateState.lastError !== "") return "error";
        if (UpdateState.offline) return "offline";
        if (!UpdateState.hasChecked) return "idle";
        if (UpdateState.hasBranchNotFound) return "branch_missing";
        if (UpdateState.hasIntegrityIssues) return "repair";
        if (hasPendingUpdates) return "available";
        return "uptodate";
    }

    readonly property color statusColor: {
        switch (statusMode) {
        case "checking":       return Theme.accent;
        case "error":          return Theme.danger;
        case "repair":         return Theme.warning;
        case "branch_missing": return Theme.warning;
        case "offline":        return Theme.warning;
        case "available":      return Theme.accent;
        case "uptodate":       return Theme.accent;
        default:               return Theme.muted;
        }
    }

    readonly property string statusIcon: {
        switch (statusMode) {
        case "error":          return Theme.iconsPath + "alert.svg";
        case "repair":         return Theme.iconsPath + "alert.svg";
        case "branch_missing": return Theme.iconsPath + "alert.svg";
        case "offline":        return Theme.iconsPath + "wifi-off.svg";
        case "available":      return Theme.iconsPath + "download.svg";
        case "uptodate":       return Theme.iconsPath + "check.svg";
        default:               return Theme.iconsPath + "info.svg";
        }
    }

    readonly property string statusTitle: {
        switch (statusMode) {
        case "checking":       return I18n.t("config.updates.state_checking_title", "Checking for updates...");
        case "error":          return I18n.t("config.updates.state_error_title", "Couldn't check for updates");
        case "branch_missing": return I18n.t("config.updates.state_branch_missing_title", "Selected branch not found");
        case "repair":         return I18n.t("config.updates.state_repair_title", "Integrity issues detected");
        case "offline":        return I18n.t("config.updates.state_offline_title", "No internet connection");
        case "available":      return I18n.t("config.updates.state_available_title", "Updates available");
        case "uptodate":       return I18n.t("config.updates.state_uptodate_title", "You're up to date");
        default:               return I18n.t("config.updates.state_idle_title", "Ready to check");
        }
    }

    readonly property string statusSubtitle: {
        switch (statusMode) {
        case "checking":
            return I18n.t("config.updates.state_checking_desc", "Checking CripertoShell, Hyprland and packages...");
        case "error":
            return UpdateState.lastError;
        case "branch_missing":
            return I18n.t("config.updates.state_branch_missing_desc", "One of the selected branches no longer exists remotely. Switch back to main or pick another branch.");
        case "repair":
            return I18n.t("config.updates.state_repair_desc", "Some core files or binaries are missing or damaged. Run update in terminal to repair safely.");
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
        if (UpdateState.qsStatus === "branch_switch") {
            items.push({
                "label": "CripertoShell",
                "badge": UpdateState.qsActiveBranch + " → " + UpdateState.qsBranch,
                "detail": "",
                "warn": false
            });
        } else if (UpdateState.qsBehind > 0) {
            items.push({
                "label": "CripertoShell",
                "badge": "+" + String(UpdateState.qsBehind),
                "detail": "",
                "warn": false
            });
        }

        if (UpdateState.hyprStatus === "branch_switch") {
            items.push({
                "label": "Hyprland",
                "badge": UpdateState.hyprActiveBranch + " → " + UpdateState.hyprBranch,
                "detail": "",
                "warn": false
            });
        } else if (UpdateState.hyprBehind > 0) {
            items.push({
                "label": "Hyprland",
                "badge": "+" + String(UpdateState.hyprBehind),
                "detail": "",
                "warn": false
            });
        }

        if (UpdateState.osStatus === "branch_switch") {
            items.push({
                "label": "CripertoOS",
                "badge": UpdateState.osActiveBranch + " → " + UpdateState.osBranch,
                "detail": "",
                "warn": false
            });
        } else if (UpdateState.osBehind > 0) {
            items.push({
                "label": "CripertoOS",
                "badge": "+" + String(UpdateState.osBehind),
                "detail": "",
                "warn": false
            });
        }

        if (UpdateState.brokenFiles && UpdateState.brokenFiles.length > 0) {
            items.push({
                "label": I18n.t("config.updates.label_broken_files", "Missing or damaged core files"),
                "badge": String(UpdateState.brokenFiles.length),
                "detail": UpdateState.brokenFiles.join(", "),
                "warn": true
            });
        }

        if (UpdateState.luaErrors && UpdateState.luaErrors.length > 0) {
            items.push({
                "label": I18n.t("config.updates.label_lua_errors", "Lua syntax errors in overrides"),
                "badge": String(UpdateState.luaErrors.length),
                "detail": UpdateState.luaErrors.join(", "),
                "warn": true
            });
        }

        if (UpdateState.missingBins && UpdateState.missingBins.length > 0 && !root.hasPendingPackages) {
            items.push({
                "label": I18n.t("config.updates.label_missing_bins", "Missing required binaries"),
                "badge": String(UpdateState.missingBins.length),
                "detail": UpdateState.missingBins.join(", "),
                "warn": true
            });
        }

        if (root.hasPendingPackages) {
            items.push({
                "label": I18n.t("config.updates.label_missing_pkgs", "Missing / new packages"),
                "badge": String(UpdateState.missingPkgsCount),
                "detail": root._formatMissingList(),
                "warn": false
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
                "detail": dotsInfo,
                "warn": false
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

    function _formatBackupLabel(raw) {
        if (!raw) return "";
        // Convierte "20261209_191522" en "2026-12-09 19:15"
        var m = String(raw).match(/^(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})$/);
        if (m) return m[1] + "-" + m[2] + "-" + m[3] + " " + m[4] + ":" + m[5];
        return String(raw);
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

    function _unifiedInstalledLabel() {
        var q = UpdateState.qsActiveBranch || "main";
        var h = UpdateState.hyprActiveBranch || "main";
        var o = UpdateState.osActiveBranch || "main";
        if (q === h && h === o) return q;
        return I18n.t("config.updates.branch_mixed", "mixed");
    }

    function _buildBranchOptions(branchList, currentActive, currentSelected, includeAuto) {
        var seen = {};
        var opts = [];
        if (includeAuto) {
            var autoSuffix = currentActive ? (" (" + currentActive + ")") : "";
            opts.push({
                "value": "",
                "label": I18n.t("config.updates.branch_auto", "Follow installed branch") + autoSuffix
            });
            seen[""] = true;
        }
        var addBranch = function(name) {
            if (!name || seen[name]) return;
            seen[name] = true;
            var lbl = name === "main"
                ? ("main · " + I18n.t("config.updates.branch_stable", "Stable"))
                : name;
            opts.push({ "value": name, "label": lbl });
        };
        addBranch("main");
        if (Array.isArray(branchList)) {
            for (var i = 0; i < branchList.length; i++) {
                addBranch(String(branchList[i] || ""));
            }
        }
        // Conservar visible la rama actualmente instalada o seleccionada aunque haya envejecido
        if (currentSelected) addBranch(currentSelected);
        if (currentActive && currentActive !== I18n.t("config.updates.branch_mixed", "mixed")) {
            addBranch(currentActive);
        }
        return opts;
    }

    function _formatDevSummary() {
        var parts = [];
        if (UpdateState.qsBranch)
            parts.push("QS " + UpdateState.qsBranch + (UpdateState.qsLocalCommit ? " · " + UpdateState.qsLocalCommit.substring(0, 7) : ""));
        if (UpdateState.hyprBranch)
            parts.push("Hypr " + UpdateState.hyprBranch + (UpdateState.hyprLocalCommit ? " · " + UpdateState.hyprLocalCommit.substring(0, 7) : ""));
        if (UpdateState.osBranch)
            parts.push("OS " + UpdateState.osBranch + (UpdateState.osLocalCommit ? " · " + UpdateState.osLocalCommit.substring(0, 7) : ""));
        return parts.join("  |  ");
    }

    function _scheduleEnsureVisible(item) {
        if (!item) return;
        root._pendingScrollTarget = item;
        comboScrollTimer.interval = (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 195 : 20;
        comboScrollTimer.restart();
    }

    function _applyEnsureVisible() {
        var item = root._pendingScrollTarget;
        root._pendingScrollTarget = null;
        if (!item || !item.visible) return;
        var pos = item.mapToItem(col, 0, 0);
        var bottom = pos.y + item.height + 12;
        var maxY = Math.max(0, scroll.contentHeight - scroll.height);
        if (bottom > scroll.contentY + scroll.height) {
            var targetY = Math.min(maxY, Math.max(0, bottom - scroll.height));
            if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                comboScrollAnim.to = targetY;
                comboScrollAnim.restart();
            } else {
                scroll.contentY = targetY;
            }
        }
    }

    Timer {
        id: comboScrollTimer
        repeat: false
        onTriggered: root._applyEnsureVisible()
    }

    NumberAnimation {
        id: comboScrollAnim
        target: scroll
        property: "contentY"
        duration: 150
        easing.type: Easing.OutCubic
    }

    Component.onCompleted: {
        if (!UpdateState.hasChecked && !UpdateState.checking) {
            UpdateState.checkUpdates(false);
        }
        if (!UpdateState.branchesLoaded && !UpdateState.loadingBranches) {
            UpdateState.fetchAvailableBranches();
        }
    }

    Component.onDestruction: {
        comboScrollTimer.stop();
        comboScrollAnim.stop();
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
                Layout.bottomMargin: 2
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

            // Bloque limpio de estado + acciones (sin subfondo, coherente con el resto de Settings)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12

                // Cabecera de estado (sin ícono giratorio duplicado; el spinner vive únicamente en el botón)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Image {
                        visible: !UpdateState.checking
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: 2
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

                // Desglose compacto únicamente cuando hay elementos pendientes o avisos concretos
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.pendingBreakdown.length > 0 || root.hasProtectedChanges || (root.hasDepsMetaSyncNeeded && UpdateState.hasChecked && !UpdateState.checking)
                    spacing: 8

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
                                    color: modelData.warn ? Theme.warning : Theme.accent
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
                                    color: modelData.warn ? Theme.warning : Theme.accent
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
                        visible: root.hasDepsMetaSyncNeeded && UpdateState.hasChecked && !UpdateState.checking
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
                            text: I18n.t("config.updates.deps_meta_pending", "quickshell-deps meta-package will sync on next update to protect dependencies from orphan cleanup.")
                            color: Theme.muted
                            wrapMode: Text.WordWrap
                            font {
                                pixelSize: Theme.fontSizeSmall
                                family: Theme.fontFamily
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

                // Botones siguiendo exactamente el esquema Theme.accent del resto de Settings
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
                        btnColor: Theme.accent
                        onClicked: {
                            UpdateState.checkUpdates(false);
                            UpdateState.fetchAvailableBranches();
                        }
                    }

                    SettingsActionButton {
                        text: UpdateState.hasIntegrityIssues
                            ? I18n.t("config.updates.btn_repair", "Repair in terminal")
                            : I18n.t("config.updates.btn_update", "Update in terminal")
                        iconSource: Theme.iconsPath + "download.svg"
                        active: !UpdateState.checking && !UpdateState.hasBranchNotFound && root.statusMode !== "uptodate"
                        tooltipText: root.statusMode === "uptodate"
                            ? I18n.t("config.updates.state_uptodate_title", "You're up to date")
                            : ""
                        btnColor: Theme.accent
                        onClicked: UpdateState.launchUpdateTerminal(UpdateState.hasIntegrityIssues)
                    }

                    SettingsActionButton {
                        visible: UpdateState.hasBranchNotFound
                        text: I18n.t("config.updates.btn_back_main", "Back to main")
                        iconSource: Theme.iconsPath + "refresh.svg"
                        active: !UpdateState.checking
                        btnColor: Theme.warning
                        onClicked: UpdateState.resetBranchesToMain()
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

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.borderSubtle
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
                    title: I18n.t("config.updates.opt_pkgs", "Install missing or new packages")
                    comment: I18n.t("config.updates.opt_pkgs_desc", "Lists missing/new packages from packages.txt (pacman vs paru) and syncs quickshell-deps")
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

                SettingsRow {
                    visible: UpdateState.hasRollback
                    title: I18n.t("config.updates.rollback_title", "Restore previous update backup")
                    comment: I18n.t("config.updates.rollback_desc", "Revert the last update using saved snapshot ({date})").replace("{date}", root._formatBackupLabel(UpdateState.lastBackupAt))
                    SettingsActionButton {
                        text: I18n.t("config.updates.btn_rollback", "Revert")
                        iconSource: Theme.iconsPath + "refresh.svg"
                        btnColor: Theme.accent
                        active: !UpdateState.checking
                        onClicked: UpdateState.launchRollbackTerminal()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.borderSubtle
            }

            // Canal / Ramas activas de prueba (betas)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: I18n.t("config.updates.branches_header", "Update branch (testing / betas)")
                    color: Theme.text
                    font {
                        pixelSize: Theme.fontSizeSubheading
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }

                SettingsComboBox {
                    id: unifiedBranchCombo
                    visible: !UpdateState.customBranchesMode
                    title: I18n.t("config.updates.branch_channel_label", "Target branch")
                    comment: I18n.t("config.updates.branch_channel_desc", "Switch to a beta or feature branch to test changes; repos without that branch stay on main.")
                    currentValue: UpdateState.channelBranch
                    active: !UpdateState.checking
                    options: root._buildBranchOptions(
                        UpdateState.availableAllBranches,
                        root._unifiedInstalledLabel(),
                        UpdateState.channelBranch,
                        true
                    )
                    onMenuOpenChanged: if (menuOpen) root._scheduleEnsureVisible(unifiedBranchCombo)
                    onSelected: value => UpdateState.selectUnifiedBranch(String(value))
                }

                SettingsRow {
                    title: I18n.t("config.updates.opt_custom_branches", "Choose branch per repository")
                    comment: I18n.t("config.updates.opt_custom_branches_desc", "Set independent testing branches for CripertoShell, Hyprland and CripertoOS")
                    SettingsSwitch {
                        checked: UpdateState.customBranchesMode
                        onToggled: {
                            UpdateState.customBranchesMode = !UpdateState.customBranchesMode;
                            if (!UpdateState.checking) UpdateState.checkUpdates(false);
                        }
                    }
                }

                ColumnLayout {
                    visible: UpdateState.customBranchesMode
                    Layout.fillWidth: true
                    spacing: 8

                    SettingsComboBox {
                        id: qsBranchCombo
                        title: "CripertoShell"
                        currentValue: UpdateState.qsBranchOverride
                        active: !UpdateState.checking
                        options: root._buildBranchOptions(
                            UpdateState.availableQsBranches,
                            UpdateState.qsActiveBranch,
                            UpdateState.qsBranchOverride,
                            true
                        )
                        onMenuOpenChanged: if (menuOpen) root._scheduleEnsureVisible(qsBranchCombo)
                        onSelected: value => UpdateState.selectRepoBranch("qs", String(value))
                    }

                    SettingsComboBox {
                        id: hyprBranchCombo
                        title: "Hyprland"
                        currentValue: UpdateState.hyprBranchOverride
                        active: !UpdateState.checking
                        options: root._buildBranchOptions(
                            UpdateState.availableHyprBranches,
                            UpdateState.hyprActiveBranch,
                            UpdateState.hyprBranchOverride,
                            true
                        )
                        onMenuOpenChanged: if (menuOpen) root._scheduleEnsureVisible(hyprBranchCombo)
                        onSelected: value => UpdateState.selectRepoBranch("hypr", String(value))
                    }

                    SettingsComboBox {
                        id: osBranchCombo
                        title: "CripertoOS"
                        currentValue: UpdateState.osBranchOverride
                        active: !UpdateState.checking
                        options: root._buildBranchOptions(
                            UpdateState.availableOsBranches,
                            UpdateState.osActiveBranch,
                            UpdateState.osBranchOverride,
                            true
                        )
                        onMenuOpenChanged: if (menuOpen) root._scheduleEnsureVisible(osBranchCombo)
                        onSelected: value => UpdateState.selectRepoBranch("os", String(value))
                    }
                }
            }
        }
    }
}
