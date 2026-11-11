// HardwareInfo.qml — specs estáticas del hardware del sistema.
//
// Lee fuentes sin privilegios: /sys/devices/virtual/dmi/id/, lscpu -J,
// lspci, /proc/meminfo, lsblk -J. No expone stats en vivo, solo
// especificaciones nominales (modelo, capacidad, MHz nominal, etc).
//
// Datos que requieren sudo (RAM type/speed real, módulos individuales,
// SMBIOS detallado) quedan vacíos si dmidecode no se puede leer.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // ── Carga lazy: los 6 procesos de detección solo se disparan cuando el
    // usuario abre la sección "About This PC" del Config. Evita 6 forks al
    // arranque del shell (cat/lscpu/lspci/awk/dmidecode/lsblk).
    // `load()` es idempotente: solo dispara la primera vez.
    property bool _loaded: false
    function load() {
        if (root._loaded) return
        root._loaded = true
        moboProc.running = true
        cpuProc.running = true
        gpuProc.running = true
        ramProc.running = true
        ramModulesProc.running = true
        disksProc.running = true
        batProc.running = true
    }

    // ── Motherboard & Firmware ───────────────────────────────────────────
    property string moboVendor:  ""
    property string moboName:    ""
    property string moboProduct: ""
    property string biosVendor:  ""
    property string biosVersion: ""
    property string biosDate:    ""
    property string bootMode:    ""
    property string secureBoot:  ""
    property string chassisType: ""
    readonly property bool isLaptop: ["8", "9", "10", "11", "14", "31", "32"].indexOf(chassisType) >= 0 || BatteryState.hasBattery

    // ── Battery (specs estáticas) ────────────────────────────────────────
    property string batVendor:   ""
    property string batModel:    ""
    property string batTech:     ""
    property string batCycles:   ""

    // ── CPU ──────────────────────────────────────────────────────────────
    property string cpuModel:    ""
    property string cpuArch:     ""
    property string cpuVendor:   ""
    property int    cpuCores:    0   // núcleos físicos
    property int    cpuThreads:  0   // hilos lógicos
    property real   cpuMaxMHz:   0
    property real   cpuMinMHz:   0
    property int    cpuSockets:  1

    // ── GPU ──────────────────────────────────────────────────────────────
    // Lista de { vendor, model, slot }
    property var gpus: []

    // ── RAM ──────────────────────────────────────────────────────────────
    property real ramTotalGB: 0      // GB redondeados
    property real ramTotalKB: 0
    // Detalle DMI (vacío si no hay sudo)
    property var  ramModules: []     // [{ size, speed, type, locator, manufacturer }]

    // ── Storage ──────────────────────────────────────────────────────────
    // [{ name, size, type, model, transport, rotational, isSSD }]
    property var disks: []

    // ── Loaders ──────────────────────────────────────────────────────────

    // Mobo & Firmware: DMI virtual filesystem + EFI check + Secure Boot efivar
    Process {
        id: moboProc
        running: false
        command: ["sh", "-c",
            "cat /sys/devices/virtual/dmi/id/board_vendor 2>/dev/null; echo '---'; " +
            "cat /sys/devices/virtual/dmi/id/board_name   2>/dev/null; echo '---'; " +
            "cat /sys/devices/virtual/dmi/id/product_name 2>/dev/null; echo '---'; " +
            "cat /sys/devices/virtual/dmi/id/bios_vendor  2>/dev/null; echo '---'; " +
            "cat /sys/devices/virtual/dmi/id/bios_version 2>/dev/null; echo '---'; " +
            "cat /sys/devices/virtual/dmi/id/bios_date    2>/dev/null; echo '---'; " +
            "if [ -d /sys/firmware/efi ]; then echo 'UEFI'; else echo 'BIOS (Legacy)'; fi; echo '---'; " +
            "sb=$(od -An -j4 -N1 -t u1 /sys/firmware/efi/efivars/SecureBoot-* 2>/dev/null | tr -d ' '); " +
            "if [ \"$sb\" = \"1\" ]; then echo 'Habilitado'; elif [ \"$sb\" = \"0\" ]; then echo 'Deshabilitado'; else echo '—'; fi; echo '---'; " +
            "cat /sys/devices/virtual/dmi/id/chassis_type 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                var parts = text.split("---")
                root.moboVendor   = (parts[0] || "").trim()
                root.moboName     = (parts[1] || "").trim()
                root.moboProduct  = (parts[2] || "").trim()
                root.biosVendor   = (parts[3] || "").trim()
                root.biosVersion  = (parts[4] || "").trim()
                root.biosDate     = (parts[5] || "").trim()
                root.bootMode     = (parts[6] || "").trim()
                root.secureBoot   = (parts[7] || "").trim()
                root.chassisType  = (parts[8] || "").trim()
            }
        }
    }

    // CPU: lscpu -J (JSON locale-independent)
    Process {
        id: cpuProc
        running: false
        command: ["sh", "-c", "LC_ALL=C lscpu -J"]
        stdout: StdioCollector {
            onStreamFinished: {
                // log de debug de removido (ruido en producción)
                try {
                    var arr = JSON.parse(text).lscpu || []
                    var get = function(field) {
                        for (var i = 0; i < arr.length; i++)
                            if ((arr[i].field || "").indexOf(field) >= 0)
                                return (arr[i].data || "").trim()
                        return ""
                    }
                    root.cpuModel   = get("Model name:")
                    root.cpuArch    = get("Architecture:")
                    root.cpuVendor  = get("Vendor ID:")
                    root.cpuCores   = parseInt(get("Core(s) per socket:"), 10) * parseInt(get("Socket(s):") || "1", 10) || 0
                    root.cpuThreads = parseInt(get("CPU(s):"), 10) || 0
                    root.cpuMaxMHz  = parseFloat(get("CPU max MHz:").replace(",", ".")) || 0
                    root.cpuMinMHz  = parseFloat(get("CPU min MHz:").replace(",", ".")) || 0
                    root.cpuSockets = parseInt(get("Socket(s):"), 10) || 1
                } catch (e) {
                    console.warn("[HardwareInfo] lscpu parse error:", e)
                }
            }
        }
    }

    // GPU: lspci -mm filtrado por VGA/3D/Display
    Process {
        id: gpuProc
        running: false
        command: ["sh", "-c", "lspci -mm 2>/dev/null | awk -F'\"' 'tolower($2) ~ /vga|3d|display/'"]
        stdout: StdioCollector {
            onStreamFinished: {
                // log de debug de removido (ruido en producción)
                var lines = text.split("\n")
                var out = []
                for (var i = 0; i < lines.length; i++) {
                    var line = lines[i].trim()
                    if (line === "") continue
                    // Formato: slot "class" "vendor" "model" ...
                    var m = line.match(/^(\S+)\s+"([^"]+)"\s+"([^"]+)"\s+"([^"]+)"/)
                    if (m) out.push({ slot: m[1], cls: m[2], vendor: m[3], model: m[4] })
                }
                root.gpus = out
            }
        }
    }

    // RAM total: /proc/meminfo
    Process {
        id: ramProc
        running: false
        command: ["sh", "-c", "awk '/^MemTotal:/ {print $2}' /proc/meminfo"]
        stdout: StdioCollector {
            onStreamFinished: {
                // log de debug de removido (ruido en producción)
                var kb = parseInt(text.trim(), 10) || 0
                root.ramTotalKB = kb
                root.ramTotalGB = Math.round((kb / 1024 / 1024) * 10) / 10
            }
        }
    }

    // RAM módulos (dmidecode -t 17, requiere sudo). Si falla, ramModules queda [].
    Process {
        id: ramModulesProc
        running: false
        command: ["sh", "-c", "sudo -n dmidecode -t 17 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                // log de debug de removido (ruido en producción)
                if (text.trim() === "") return
                // Parser muy simple: split por "Memory Device" y extrae fields.
                var blocks = text.split(/Memory Device/).slice(1)
                var out = []
                for (var i = 0; i < blocks.length; i++) {
                    var b = blocks[i]
                    var get = function(key) {
                        var re = new RegExp(key + ":\\s*(.+)")
                        var m = b.match(re)
                        return m ? m[1].trim() : ""
                    }
                    var size = get("Size")
                    if (size === "" || size === "No Module Installed") continue
                    out.push({
                        size:         size,
                        speed:        get("Configured Memory Speed") || get("Speed"),
                        type:         get("Type"),
                        locator:      get("Locator"),
                        manufacturer: get("Manufacturer"),
                        partNumber:   get("Part Number"),
                    })
                }
                root.ramModules = out
            }
        }
    }

    // Discos: lsblk -dJ (solo top-level)
    Process {
        id: disksProc
        running: false
        command: ["sh", "-c", "lsblk -dJ -o NAME,SIZE,TYPE,ROTA,MODEL,TRAN 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                // log de debug de removido (ruido en producción)
                try {
                    var arr = JSON.parse(text).blockdevices || []
                    var out = []
                    for (var i = 0; i < arr.length; i++) {
                        var d = arr[i]
                        if (d.type !== "disk") continue
                        if ((d.name || "").indexOf("zram") === 0) continue
                        out.push({
                            name:       d.name,
                            size:       d.size,
                            model:      (d.model || "").trim(),
                            transport:  d.tran || "",
                            rotational: d.rota === true || d.rota === 1 || d.rota === "1",
                            isSSD:      d.rota === false || d.rota === 0 || d.rota === "0",
                        })
                    }
                    root.disks = out
                } catch (e) {
                    console.warn("[HardwareInfo] lsblk parse error:", e)
                }
            }
        }
    }

    // Batería: specs estáticas desde /sys/class/power_supply/
    Process {
        id: batProc
        running: false
        command: ["sh", "-c",
            "for b in /sys/class/power_supply/BAT* /sys/class/power_supply/battery; do " +
            "  [ -d \"$b\" ] || continue; " +
            "  cat \"$b/manufacturer\" 2>/dev/null; echo '---'; " +
            "  cat \"$b/model_name\"   2>/dev/null; echo '---'; " +
            "  cat \"$b/technology\"   2>/dev/null; echo '---'; " +
            "  cat \"$b/cycle_count\"  2>/dev/null; " +
            "  break; " +
            "done"]
        stdout: StdioCollector {
            onStreamFinished: {
                var parts = text.split("---")
                root.batVendor = (parts[0] || "").trim()
                root.batModel  = (parts[1] || "").trim()
                root.batTech   = (parts[2] || "").trim()
                root.batCycles = (parts[3] || "").trim()
            }
        }
    }

}