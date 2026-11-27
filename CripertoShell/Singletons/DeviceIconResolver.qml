pragma Singleton
import QtQuick
import Quickshell
import CripertoShell 1.0

Singleton {
    id: root

    readonly property string iconsPath: Qt.resolvedUrl("../icons/").toString()

    // Helper para íconos de dispositivos Bluetooth según Class of Device (CoD) / Icon / Nombre
    function getBtDeviceIcon(device) {
        if (!device) return iconsPath + "bluetooth.svg"

        var rawIcon = (device.icon || "").toLowerCase()
        var name = (device.name || "").toLowerCase()

        // 1. Auriculares / Audio Sink / Headsets / Earbuds
        if (rawIcon.indexOf("headset") !== -1 || rawIcon.indexOf("headphone") !== -1 || rawIcon.indexOf("audio-card") !== -1 ||
            name.indexOf("headphone") !== -1 || name.indexOf("headset") !== -1 || name.indexOf("auricul") !== -1 ||
            name.indexOf("airpod") !== -1 || name.indexOf("buds") !== -1 || name.indexOf("wh-") !== -1 || name.indexOf("wf-") !== -1 ||
            name.indexOf("freebuds") !== -1 || name.indexOf("earphone") !== -1 || name.indexOf("earbud") !== -1) {
            return iconsPath + "headphones.svg"
        }

        // 2. Altavoces / Parlantes / Speakers
        if (rawIcon.indexOf("speaker") !== -1 || rawIcon.indexOf("audio-speakers") !== -1 ||
            name.indexOf("speaker") !== -1 || name.indexOf("parlante") !== -1 || name.indexOf("altavoz") !== -1 ||
            name.indexOf("soundbar") !== -1 || name.indexOf("boombox") !== -1 || name.indexOf("jbl") !== -1) {
            return iconsPath + "speaker.svg"
        }

        // 3. Micrófonos
        if (rawIcon.indexOf("microphone") !== -1 || name.indexOf("mic") !== -1 || name.indexOf("microfono") !== -1) {
            return iconsPath + "microphone.svg"
        }

        // 4. Teclados
        if (rawIcon.indexOf("keyboard") !== -1 || name.indexOf("keyboard") !== -1 || name.indexOf("teclado") !== -1 || name.indexOf("keychron") !== -1) {
            return iconsPath + "keyboard.svg"
        }

        // 5. Ratón / Pointer / Trackpad
        if (rawIcon.indexOf("mouse") !== -1 || rawIcon.indexOf("pointing") !== -1 || rawIcon.indexOf("tablet") !== -1 ||
            name.indexOf("mouse") !== -1 || name.indexOf("raton") !== -1 || name.indexOf("trackpad") !== -1 || name.indexOf("touchpad") !== -1 || name.indexOf("mx master") !== -1) {
            return iconsPath + "mouse.svg"
        }

        // 6. Gaming / Mandos / Controllers / Joysticks / Toys
        if (rawIcon.indexOf("gaming") !== -1 || rawIcon.indexOf("joystick") !== -1 || rawIcon.indexOf("gamepad") !== -1 || rawIcon.indexOf("toy") !== -1 ||
            name.indexOf("controller") !== -1 || name.indexOf("gamepad") !== -1 || name.indexOf("joystick") !== -1 || name.indexOf("dualsense") !== -1 || name.indexOf("dualshock") !== -1 || name.indexOf("xbox") !== -1 || name.indexOf("switch") !== -1) {
            return iconsPath + "toy.svg"
        }

        // 7. Teléfonos / Smartphone / Celulares
        if (rawIcon.indexOf("phone") !== -1 || rawIcon.indexOf("cellular") !== -1 ||
            name.indexOf("phone") !== -1 || name.indexOf("iphone") !== -1 || name.indexOf("android") !== -1 || name.indexOf("galaxy") !== -1 || name.indexOf("pixel") !== -1) {
            return iconsPath + "phone.svg"
        }

        // 8. Computadoras / Laptops / Desktop
        if (rawIcon.indexOf("computer") !== -1 || rawIcon.indexOf("desktop") !== -1 || rawIcon.indexOf("laptop") !== -1 ||
            name.indexOf("pc") !== -1 || name.indexOf("laptop") !== -1 || name.indexOf("desktop") !== -1 || name.indexOf("macbook") !== -1 || name.indexOf("thinkpad") !== -1) {
            return iconsPath + "computer.svg"
        }

        // 9. Pantallas / Monitores / TV
        if (rawIcon.indexOf("display") !== -1 || rawIcon.indexOf("monitor") !== -1 || rawIcon.indexOf("tv") !== -1 ||
            name.indexOf("tv") !== -1 || name.indexOf("monitor") !== -1 || name.indexOf("display") !== -1) {
            return iconsPath + "monitor.svg"
        }

        // 10. Relojes / Wearables
        if (rawIcon.indexOf("watch") !== -1 || rawIcon.indexOf("wearable") !== -1 ||
            name.indexOf("watch") !== -1 || name.indexOf("reloj") !== -1 || name.indexOf("band") !== -1 || name.indexOf("garmin") !== -1) {
            return iconsPath + "watch.svg"
        }

        // 11. Vehículos / Autos
        if (rawIcon.indexOf("car") !== -1 || rawIcon.indexOf("automotive") !== -1 ||
            name.indexOf("car") !== -1 || name.indexOf("auto") !== -1 || name.indexOf("carplay") !== -1) {
            return iconsPath + "car.svg"
        }

        // 12. Cámaras / Video
        if (rawIcon.indexOf("camera") !== -1 || rawIcon.indexOf("camcorder") !== -1 ||
            name.indexOf("camera") !== -1 || name.indexOf("camara") !== -1 || name.indexOf("webcam") !== -1) {
            return iconsPath + "videocam.svg"
        }

        // 13. Impresoras / Escáneres
        if (rawIcon.indexOf("printer") !== -1 || rawIcon.indexOf("scanner") !== -1 ||
            name.indexOf("printer") !== -1 || name.indexOf("impresora") !== -1) {
            return iconsPath + "print.svg"
        }

        // 14. Salud / Médico
        if (rawIcon.indexOf("health") !== -1 || name.indexOf("health") !== -1 || name.indexOf("thermometer") !== -1) {
            return iconsPath + "health-and-safety.svg"
        }

        // Fallback genérico a bluetooth.svg
        return iconsPath + "bluetooth.svg"
    }

    // Helper estándar USB-IF + subsistemas kernel sysfs para íconos USB (sin hardcodear marcas/modelos)
    function getUsbDeviceIcon(props) {
        if (!props) return iconsPath + "cable.svg"

        var ifaces = (props.interfaces || "").toLowerCase()
        var devType = (props.type || "").toLowerCase()
        var caps = (props.caps || "").toLowerCase()

        // 1. HID Boot Keyboard (03/01/01)
        if (ifaces.indexOf(":030101:") !== -1) {
            return iconsPath + "keyboard.svg"
        }

        // 2. HID Boot Mouse (03/01/02)
        if (ifaces.indexOf(":030102:") !== -1) {
            return iconsPath + "mouse.svg"
        }

        // 3. Joystick / Gamepad reportado por sysfs/udev
        if (caps.indexOf("joystick") !== -1 || props.isJoystick) {
            return iconsPath + "toy.svg"
        }

        // 4. Wireless Controller / Adaptador Bluetooth (sysfs bluetooth o e0/01/01 == 224/1/1)
        if (caps.indexOf("bluetooth") !== -1 || devType.indexOf("224/1/1") === 0 || ifaces.indexOf(":e00101:") !== -1) {
            return iconsPath + "bluetooth.svg"
        }

        // 5. Video / Cámara (sysfs video4linux, V4L2 o USB Video Class 0e)
        if (caps.indexOf("video") !== -1 || props.isVideo || ifaces.indexOf(":0e") !== -1) {
            return iconsPath + "videocam.svg"
        }

        // 6. Adaptador Wi-Fi (sysfs net/*/wireless o phy80211)
        if (caps.indexOf("wifi") !== -1) {
            return iconsPath + "wifi-3.svg"
        }

        // 7. Ethernet / CDC / RNDIS (sysfs net o clases 02, 0a, e0/01/03)
        if (caps.indexOf("net") !== -1 || ifaces.indexOf(":02") !== -1 || ifaces.indexOf(":0a") !== -1 || ifaces.indexOf(":e00103:") !== -1) {
            return iconsPath + "ethernet.svg"
        }

        // 8. Impresora (sysfs usbmisc/lp* o USB Printer Class 07)
        if (caps.indexOf("printer") !== -1 || ifaces.indexOf(":07") !== -1) {
            return iconsPath + "print.svg"
        }

        // 9. USB Mass Storage Class (08 - pendrives, discos externos, lectores)
        if (ifaces.indexOf(":08") !== -1) {
            return iconsPath + "usb.svg"
        }

        // 10. PTP/MTP/ADB (teléfonos, cámaras digitales: 06/01/01, ff/42/01)
        if (props.isMtp || ifaces.indexOf(":060101:") !== -1 || ifaces.indexOf(":ff4201:") !== -1) {
            return iconsPath + "phone.svg"
        }

        // 11. Micrófono dedicado (ALSA capture sin playback)
        if (caps.indexOf("mic") !== -1) {
            return iconsPath + "microphone.svg"
        }

        // 12. USB Audio Class (01 - auriculares, DACs, parlantes)
        if (caps.indexOf("audio") !== -1 || ifaces.indexOf(":01") !== -1) {
            return iconsPath + "headphones.svg"
        }

        // Fallback genérico estándar (hubs, adaptadores vendor-specific, cables/serial)
        return iconsPath + "cable.svg"
    }
}
