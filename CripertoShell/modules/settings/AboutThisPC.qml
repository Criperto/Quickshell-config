// AboutThisPC.qml — vista "Acerca de → Esta PC".
//
// Muestra specs estáticas del hardware (no stats en vivo). Datos de
// HardwareInfo singleton. Layout: header + cards por sección
// (motherboard, CPU, GPU, RAM, almacenamiento).

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell

Item {
    id: root

    function _ghz(mhz)  { return mhz > 0 ? (mhz / 1000).toFixed(2) + " GHz" : "—" }
    function _dash(s)   { return (s === undefined || s === null || s === "") ? "—" : s }
    function _diskKind(d) {
        if (!d) return ""
        var parts = []
        if (d.transport) parts.push(d.transport.toUpperCase())
        parts.push(d.isSSD ? "SSD" : d.rotational ? "HDD" : "—")
        return parts.join(" · ")
    }

    // Disparar la detección de hardware al instanciar la vista (carga lazy:
    // los procesos de HardwareInfo solo corren al abrir esta sección).
    Component.onCompleted: HardwareInfo.load()

    // Loader de Vistas (Desk 2.5D vs Clásica)
    // Carga perezosa (Lazy): evita instanciar la compleja mesa interactiva
    // (ThisPCDesk) y la lista de tarjetas Flickable en simultáneo.
    Loader {
        id: viewLoader
        anchors.fill: parent
        sourceComponent: GeneralConfig.effectiveClassicThisPc ? classicViewComp : deskViewComp
    }

    // Componente: Vista de Mesa Interactiva 2.5D (por defecto)
    Component {
        id: deskViewComp
        ThisPCDesk {
            anchors.fill: parent
        }
    }

    // Componente: Vista Clásica Suelta (con switch en General o Gamemode)
    Component {
        id: classicViewComp
        Flickable {
            id: scroll
            anchors.fill: parent
            contentHeight: col.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: col
            x: 10
            width: scroll.width - 20 - vbar.reservedSpace
            spacing: 14

            // Header
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                spacing: 4
                Text {
                    text: I18n.t("config.about.pc_title", "Esta PC")
                    color: Theme.text
                    font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    text: I18n.t("config.about.pc_subtitle", "Especificaciones de hardware del sistema")
                    color: Theme.muted
                    font { pixelSize: 12; family: Theme.fontFamily }
                }
            }

            // Placa madre
            SpecCard {
                title: I18n.t("config.about.motherboard", "Motherboard")
                icon:  "thispc/motherboard.svg"
                rows: {
                    var sbText = (HardwareInfo.secureBoot === "enabled" || HardwareInfo.secureBoot === "Habilitado")
                        ? I18n.t("common.states.enabled", "Enabled")
                        : ((HardwareInfo.secureBoot === "disabled" || HardwareInfo.secureBoot === "Deshabilitado")
                            ? I18n.t("common.states.disabled", "Disabled")
                            : root._dash(HardwareInfo.secureBoot))
                    return [
                        { label: I18n.t("config.about.vendor", "Vendor"),           value: root._dash(HardwareInfo.moboVendor) },
                        { label: I18n.t("config.about.model", "Model"),             value: root._dash(HardwareInfo.moboName) },
                        { label: I18n.t("config.about.product", "Product"),         value: root._dash(HardwareInfo.moboProduct) },
                        { label: I18n.t("config.about.bios_version", "BIOS version"), value: root._dash(HardwareInfo.biosVersion) + (HardwareInfo.biosDate ? " (" + HardwareInfo.biosDate + ")" : "") },
                        { label: I18n.t("config.about.bios_vendor", "BIOS vendor"), value: root._dash(HardwareInfo.biosVendor) },
                        { label: I18n.t("config.about.boot_mode", "Boot mode"),     value: root._dash(HardwareInfo.bootMode) },
                        { label: I18n.t("config.about.secure_boot", "Secure Boot"), value: sbText },
                    ]
                }
            }

            // CPU
            SpecCard {
                title: I18n.t("config.about.processor", "Processor")
                icon:  "thispc/cpu.svg"
                rows: [
                    { label: I18n.t("config.about.model", "Model"),                   value: root._dash(HardwareInfo.cpuModel) },
                    { label: I18n.t("config.about.architecture", "Architecture"),     value: root._dash(HardwareInfo.cpuArch) },
                    { label: I18n.t("config.about.sockets", "Sockets"),               value: HardwareInfo.cpuSockets > 0 ? String(HardwareInfo.cpuSockets) : "—" },
                    { label: I18n.t("config.about.physical_cores", "Physical cores"), value: HardwareInfo.cpuCores > 0 ? String(HardwareInfo.cpuCores) : "—" },
                    { label: I18n.t("config.about.threads", "Threads"),               value: HardwareInfo.cpuThreads > 0 ? String(HardwareInfo.cpuThreads) : "—" },
                    { label: I18n.t("config.about.max_freq", "Max frequency"),        value: root._ghz(HardwareInfo.cpuMaxMHz) },
                    { label: I18n.t("config.about.min_freq", "Min frequency"),        value: root._ghz(HardwareInfo.cpuMinMHz) },
                ]
            }

            // GPU
            SpecCard {
                title: I18n.t("config.about.graphics", "Graphics")
                icon:  "thispc/gpu.svg"
                rows: {
                    var out = []
                    if (HardwareInfo.gpus.length === 0) {
                        out.push({ label: I18n.t("config.about.model", "Model"), value: "—" })
                    } else {
                        for (var i = 0; i < HardwareInfo.gpus.length; i++) {
                            var g = HardwareInfo.gpus[i]
                            out.push({ label: I18n.t("config.about.vendor", "Vendor")     + (HardwareInfo.gpus.length > 1 ? " #" + (i+1) : ""), value: g.vendor })
                            out.push({ label: I18n.t("config.about.model", "Model")       + (HardwareInfo.gpus.length > 1 ? " #" + (i+1) : ""), value: g.model })
                            out.push({ label: I18n.t("config.about.pci_slot", "PCI slot") + (HardwareInfo.gpus.length > 1 ? " #" + (i+1) : ""), value: g.slot })
                        }
                    }
                    return out
                }
            }

            // Pantallas
            SpecCard {
                title: {
                    var count = (DisplaysState.monitors && DisplaysState.monitors.length > 0)
                        ? DisplaysState.monitors.length
                        : (Quickshell.screens ? Quickshell.screens.length : 1);
                    return count > 1 ? I18n.t("config.about.displays", "Displays") : I18n.t("config.about.display", "Display");
                }
                icon: "monitor.svg"
                rows: {
                    var out = [];
                    var mons = DisplaysState.monitors;
                    if (mons && mons.length > 0) {
                        for (var i = 0; i < mons.length; i++) {
                            var m = mons[i];
                            var prefix = (mons.length > 1) ? " #" + (i + 1) : "";
                            var modelName = (m.model || m.make) ? ((m.make ? m.make + " " : "") + (m.model || "")).trim() : m.description;
                            out.push({
                                label: (m.name || I18n.t("config.about.display", "Display")) + prefix,
                                value: modelName || "—"
                            });
                            out.push({
                                label: I18n.t("config.about.resolution", "Resolution") + prefix,
                                value: m.width + "x" + m.height + " @ " + (m.refresh ? m.refresh + " Hz" : "—")
                            });
                            out.push({
                                label: I18n.t("config.about.scale", "Scale") + prefix,
                                value: Math.round(m.scale * 100) + "%" + (m.vrr ? " · VRR" : "")
                            });
                        }
                    } else if (Quickshell.screens && Quickshell.screens.length > 0) {
                        for (var j = 0; j < Quickshell.screens.length; j++) {
                            var s = Quickshell.screens[j];
                            var p = (Quickshell.screens.length > 1) ? " #" + (j + 1) : "";
                            out.push({
                                label: (s.name || I18n.t("config.about.display", "Display")) + p,
                                value: s.width + "x" + s.height
                            });
                        }
                    } else {
                        out.push({ label: I18n.t("config.about.displays", "Displays"), value: "—" });
                    }
                    return out;
                }
            }

            // RAM
            SpecCard {
                title: I18n.t("config.about.ram", "RAM")
                icon:  "thispc/ram.svg"
                rows: {
                    var out = []
                    out.push({ label: I18n.t("config.about.total", "Total"), value: HardwareInfo.ramTotalGB > 0 ? HardwareInfo.ramTotalGB + " GB" : "—" })
                    if (HardwareInfo.ramModules.length > 0) {
                        out.push({ label: I18n.t("config.about.modules", "Modules"), value: String(HardwareInfo.ramModules.length) })
                        for (var i = 0; i < HardwareInfo.ramModules.length; i++) {
                            var m = HardwareInfo.ramModules[i]
                            var prefix = m.locator ? m.locator : ("#" + (i+1))
                            var parts = []
                            if (m.size)  parts.push(m.size)
                            if (m.type)  parts.push(m.type)
                            if (m.speed) parts.push(m.speed)
                            out.push({ label: prefix, value: parts.join(" · ") || "—" })
                            if (m.manufacturer || m.partNumber) {
                                out.push({ label: "  " + (m.manufacturer || ""), value: m.partNumber || "" })
                            }
                        }
                    } else {
                        out.push({ label: I18n.t("config.about.dmi_detail", "DMI detail"), value: I18n.t("config.about.dmi_unavailable", "not available (requires sudo dmidecode)") })
                    }
                    return out
                }
            }

            // Almacenamiento
            SpecCard {
                title: I18n.t("config.about.storage", "Storage")
                icon:  HardwareInfo.disks.some(d => d.transport === "nvme") ? "thispc/nvme.svg" : (HardwareInfo.disks.some(d => d.isSSD) ? "thispc/ssd.svg" : "thispc/hdd.svg")
                rows: {
                    var out = []
                    if (HardwareInfo.disks.length === 0) {
                        out.push({ label: I18n.t("config.about.disks", "Disks"), value: "—" })
                    } else {
                        for (var i = 0; i < HardwareInfo.disks.length; i++) {
                            var d = HardwareInfo.disks[i]
                            var label = "/dev/" + d.name + "  " + root._diskKind(d)
                            var value = (d.model || "—") + "  ·  " + d.size
                            out.push({ label: label, value: value })
                        }
                    }
                    return out
                }
            }

            // Batería
            SpecCard {
                visible: BatteryState.hasBattery
                title: I18n.t("config.about.battery", "Battery")
                icon: "battery-full.svg"
                rows: {
                    var out = [];
                    if (!BatteryState.hasBattery) return out;

                    var modelStr = [HardwareInfo.batVendor, HardwareInfo.batModel].filter(Boolean).join(" ");
                    if (modelStr) {
                        out.push({ label: I18n.t("config.about.model", "Model"), value: modelStr });
                    }
                    if (HardwareInfo.batTech) {
                        out.push({ label: I18n.t("config.about.technology", "Technology"), value: HardwareInfo.batTech });
                    }

                    var st = BatteryState.state === 1 ? I18n.t("config.about.charging", "Charging")
                           : BatteryState.state === 4 ? I18n.t("config.about.full", "Full")
                           : I18n.t("config.about.discharging", "Discharging");

                    out.push({
                        label: I18n.t("config.about.battery_level", "Current level"),
                        value: Math.round(BatteryState.percentage) + "% (" + st + ")"
                    });

                    if (BatteryState.healthPercentage >= 0) {
                        out.push({
                            label: I18n.t("config.about.battery_health", "Health"),
                            value: Math.round(BatteryState.healthPercentage) + "%"
                        });
                    }
                    if (BatteryState.energyCapacity > 0) {
                        out.push({
                            label: I18n.t("config.about.energy_capacity", "Capacity"),
                            value: BatteryState.energyCapacity.toFixed(1) + " Wh"
                        });
                    }
                    if (BatteryState.changeRate !== 0) {
                        var wattLabel = BatteryState.state === 1
                            ? I18n.t("config.about.charge_rate", "Charge rate")
                            : I18n.t("config.about.power_draw", "Power draw");
                        out.push({
                            label: wattLabel,
                            value: Math.abs(BatteryState.changeRate).toFixed(1) + " W"
                        });
                    }
                    if (HardwareInfo.batCycles && HardwareInfo.batCycles !== "0") {
                        out.push({
                            label: I18n.t("config.about.cycle_count", "Cycle count"),
                            value: HardwareInfo.batCycles
                        });
                    }
                    return out;
                }
            }
        }
    }
}
}
