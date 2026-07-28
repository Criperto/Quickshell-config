// AboutThisPC.qml — vista "Acerca de → Esta PC".
//
// Muestra specs estáticas del hardware (no stats en vivo). Datos de
// HardwareInfo singleton. Layout: header + cards por sección
// (motherboard, CPU, GPU, RAM, almacenamiento).

import "."
import ".."
import "./Singletons"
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
    // los 6 procesos de HardwareInfo solo corren al abrir esta sección).
    Component.onCompleted: HardwareInfo.load()

    Flickable {
        id: scroll
        anchors.fill: parent
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollIndicatorOverlay {}
        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: !Theme.hideScrollbars && (size < 1.0)
            contentItem: Rectangle {
                implicitWidth: 4; radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }
        }

        ColumnLayout {
            id: col
            x: 10
            width: scroll.width - 22
            spacing: 14

            // ── Header ──────────────────────────────────────────────────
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

            // ── Placa madre ─────────────────────────────────────────────
            SpecCard {
                title: I18n.t("config.about.motherboard", "Placa madre")
                icon:  "settings.svg"
                rows: [
                    { label: I18n.t("config.about.vendor", "Fabricante"), value: root._dash(HardwareInfo.moboVendor) },
                    { label: I18n.t("config.about.model", "Modelo"),     value: root._dash(HardwareInfo.moboName) },
                    { label: I18n.t("config.about.product", "Producto"),   value: root._dash(HardwareInfo.moboProduct) },
                ]
            }

            // ── CPU ─────────────────────────────────────────────────────
            SpecCard {
                title: I18n.t("config.about.processor", "Procesador")
                icon:  "bolt.svg"
                rows: [
                    { label: I18n.t("config.about.model", "Modelo"),          value: root._dash(HardwareInfo.cpuModel) },
                    { label: I18n.t("config.about.architecture", "Arquitectura"),    value: root._dash(HardwareInfo.cpuArch) },
                    { label: I18n.t("config.about.sockets", "Sockets"),         value: HardwareInfo.cpuSockets > 0 ? String(HardwareInfo.cpuSockets) : "—" },
                    { label: I18n.t("config.about.physical_cores", "Núcleos físicos"), value: HardwareInfo.cpuCores > 0 ? String(HardwareInfo.cpuCores) : "—" },
                    { label: I18n.t("config.about.threads", "Hilos"),           value: HardwareInfo.cpuThreads > 0 ? String(HardwareInfo.cpuThreads) : "—" },
                    { label: I18n.t("config.about.max_freq", "Frecuencia máx"),  value: root._ghz(HardwareInfo.cpuMaxMHz) },
                    { label: I18n.t("config.about.min_freq", "Frecuencia mín"),  value: root._ghz(HardwareInfo.cpuMinMHz) },
                ]
            }

            // ── GPU ─────────────────────────────────────────────────────
            SpecCard {
                title: I18n.t("config.about.graphics", "Gráfica") + (HardwareInfo.gpus.length > 1 ? "s" : "")
                icon:  "image.svg"
                rows: {
                    var out = []
                    if (HardwareInfo.gpus.length === 0) {
                        out.push({ label: I18n.t("config.about.model", "Modelo"), value: "—" })
                    } else {
                        for (var i = 0; i < HardwareInfo.gpus.length; i++) {
                            var g = HardwareInfo.gpus[i]
                            out.push({ label: I18n.t("config.about.vendor", "Fabricante") + (HardwareInfo.gpus.length > 1 ? " #" + (i+1) : ""), value: g.vendor })
                            out.push({ label: I18n.t("config.about.model", "Modelo")     + (HardwareInfo.gpus.length > 1 ? " #" + (i+1) : ""), value: g.model })
                            out.push({ label: I18n.t("config.about.pci_slot", "Slot PCI")   + (HardwareInfo.gpus.length > 1 ? " #" + (i+1) : ""), value: g.slot })
                        }
                    }
                    return out
                }
            }

            // ── RAM ─────────────────────────────────────────────────────
            SpecCard {
                title: I18n.t("config.about.ram", "Memoria RAM")
                icon:  "chart-line.svg"
                rows: {
                    var out = []
                    out.push({ label: I18n.t("config.about.total", "Total"), value: HardwareInfo.ramTotalGB > 0 ? HardwareInfo.ramTotalGB + " GB" : "—" })
                    if (HardwareInfo.ramModules.length > 0) {
                        out.push({ label: I18n.t("config.about.modules", "Módulos"), value: String(HardwareInfo.ramModules.length) })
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
                        out.push({ label: I18n.t("config.about.dmi_detail", "Detalle DMI"), value: I18n.t("config.about.dmi_unavailable", "no disponible (requiere sudo dmidecode)") })
                    }
                    return out
                }
            }

            // ── Almacenamiento ─────────────────────────────────────────
            SpecCard {
                title: I18n.t("config.about.storage", "Almacenamiento")
                icon:  "folder.svg"
                rows: {
                    var out = []
                    if (HardwareInfo.disks.length === 0) {
                        out.push({ label: I18n.t("config.about.disks", "Discos"), value: "—" })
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
        }
    }
}
