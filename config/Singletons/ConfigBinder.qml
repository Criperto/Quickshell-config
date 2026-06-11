// ConfigBinder.qml — Helper reutilizable para persistencia y sincronización reactiva de configuraciones.
//
// Encapsula:
//   1. FileView con detección de cambios (watchChanges) y carga/guardado asíncrono.
//   2. Conexiones dinámicas a las señales changed de las propiedades declaradas en el schema del target.
//   3. Gestión del flag _loading para evitar bucles infinitos de escritura.
//   4. Evitar el bucle de auto-lectura inmediata desactivando watchChanges temporalmente al guardar.
//   5. Generación automática del archivo .conf si no existe, usando valores por defecto.

import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: binder

    required property QtObject target     // El singleton de configuración a enlazar (ej: root)
    required property string configName   // Nombre del archivo (ej: "notifosd" para notifosd.conf)

    // Ubicación absoluta del archivo de configuración
    readonly property string configPath:
        Quickshell.shellDir.toString().replace("file://", "") + "/config/" + configName + ".conf"

    property bool _loading: true

    function applyConfig(raw) {
        if (!raw) return
        var schema = target.schema
        for (var i = 0; i < schema.length; i++) {
            var s = schema[i]
            if (!s.key || !(s.key in raw)) continue
            target[s.key] = ConfigIO.convert(s, raw[s.key], target[s.key])
        }
        // Ejecutar hook post-carga si está definido en el target
        if (typeof target.postApply === "function") {
            target.postApply(raw)
        }
    }

    function saveConfig() {
        if (_loading) return

        // Desactivar temporalmente el watcher para evitar re-lectura redundante de nuestro propio cambio
        configFile.watchChanges = false

        var schema = target.schema
        var values = {}
        for (var i = 0; i < schema.length; i++) {
            var s = schema[i]
            if (s.key) values[s.key] = target[s.key]
        }

        var header = configName.toUpperCase() + " — Configuración"
        configFile.setText(ConfigIO.serializeIni(schema, values, header))

        // Reactivar el watcher con un leve retraso para absorber eventos de inotify
        reenableWatcherTimer.restart()
    }

    property Timer reenableWatcherTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: {
            configFile.watchChanges = true
        }
    }

    property FileView configFile: FileView {
        path: binder.configPath
        preload: true
        watchChanges: true
        printErrors: false

        onLoaded: {
            binder._loading = true
            binder.applyConfig(ConfigIO.parseIni(text()))
            binder._loading = false
        }
        onLoadFailed: function(error) {
            binder._loading = false
            binder.saveConfig()
        }
        onFileChanged: reload()
    }

    // Timer de seguridad: si después de 1 segundo sigue en estado de carga (ej: archivos vacíos),
    // forzar la desactivación de _loading y persistir los defaults.
    property Timer safetyTimer: Timer {
        interval: 1000
        running: true
        repeat: false
        onTriggered: {
            if (binder._loading) {
                binder._loading = false
                binder.saveConfig()
            }
        }
    }

    // Inicialización y conexiones dinámicas a propiedades del schema
    Component.onCompleted: {
        var schema = target.schema
        for (var i = 0; i < schema.length; i++) {
            var s = schema[i]
            if (!s.key) continue

            // Conectar dinámicamente: target.propiedadChanged -> binder.saveConfig
            var signalName = s.key + "Changed"
            if (signalName in target) {
                target[signalName].connect(binder.saveConfig)
            }
        }
    }
}
