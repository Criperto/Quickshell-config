// ConfigBinder.qml — Helper reutilizable para persistencia y sincronización reactiva de configuraciones.
// Encapsula:
//   1. FileView con detección de cambios (watchChanges) y carga/guardado asíncrono.
//   2. Conexiones dinámicas a las señales changed de las propiedades declaradas en el schema del target.
//   3. Gestión del flag _loading para evitar bucles infinitos de escritura.
//   4. Evitar el bucle de auto-lectura inmediata desactivando watchChanges temporalmente al guardar.
//   5. Generación automática del archivo .conf si no existe, usando valores por defecto.

import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

QtObject {
    id: binder

    required property QtObject target // El singleton de configuración a enlazar (ej: root)
    required property string configName // Nombre del archivo (ej: "notifosd" para notifosd.conf)
    // Ubicación absoluta del archivo de configuración
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/cripertoshell"
    readonly property string configPath: configDir + "/" + configName + ".conf"
    property bool _loading: true
    property Timer reenableWatcherTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: {
            configFile.watchChanges = true;
        }
    }

    // Timer de debounce para consolidar ráfagas de cambios (ej: sliders a 60-144Hz)
    // en una sola serialización y escritura a disco.
    property Timer saveDebounceTimer: Timer {
        interval: 150
        repeat: false
        onTriggered: binder._performSave()
    }

    property FileView configFile

    configFile: FileView {
        path: binder.configPath
        preload: true
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            safetyTimer.stop();
            binder._loading = true;
            var hasMissingKeys = binder.applyConfig(ConfigIO.parseIni(text()));
            binder._loading = false;
            if (hasMissingKeys)
                binder.saveConfig();
        }
        onLoadFailed: function(error) {
            safetyTimer.stop();
            binder._loading = false;
            if (typeof target.onInitialConfigCreated === "function")
                target.onInitialConfigCreated();
            binder._performSave();
        }
        onFileChanged: reload()
    }

    // Timer de seguridad: si después de 1 segundo sigue en estado de carga,
    // avisar y reintentar lectura sin sobrescribir un .conf existente con defaults.
    property Timer safetyTimer: Timer {
        interval: 1000
        running: true
        repeat: false
        onTriggered: {
            if (binder._loading) {
                console.warn("[ConfigBinder] Load timeout for", binder.configName, "- retrying reload");
                binder._loading = false;
                configFile.reload();
            }
        }
    }

    function applyConfig(raw) {
        if (!raw)
            return false;

        var schema = target.schema;
        var hasMissingKeys = false;
        for (var i = 0; i < schema.length; i++) {
            var s = schema[i];
            if (!s.key || s.type === "separator" || s.type === "header")
                continue;
            if (!(s.key in raw)) {
                hasMissingKeys = true;
                continue;
            }

            target[s.key] = ConfigIO.convert(s, raw[s.key], target[s.key]);
        }
        // Ejecutar hook post-carga si está definido en el target
        if (typeof target.postApply === "function")
            target.postApply(raw);

        // Post-apply: resolver passwords del keyring de forma asíncrona
        _resolveKeyringPasswords(raw);
        return hasMissingKeys;
    }

    // Detecta campos password con valor "keyring:" y dispara lookups async
    function _resolveKeyringPasswords(raw) {
        if (ConfigIO._secretToolChecked && !ConfigIO.secretToolAvailable)
            return ;

        var schema = target.schema;
        for (var i = 0; i < schema.length; i++) {
            // Migración automática: si hay enc: y keyring disponible,
            // descifrar → guardar en keyring → se reescribirá como keyring: en el próximo save

            var s = schema[i];
            if (s.type !== "password" || !s.key)
                continue;

            var rawVal = raw[s.key];
            if (rawVal && rawVal.toString().startsWith("keyring:")) {
                ConfigIO.lookupPassword(configName, s.key);
            } else if (rawVal && rawVal.toString().startsWith("enc:")) {
                var decrypted = target[s.key]; // ya fue descifrado por convert()
                if (decrypted && decrypted !== s.default)
                    ConfigIO.storePassword(configName, s.key, decrypted);

            }
        }
    }

    function saveConfig() {
        if (_loading)
            return ;

        saveDebounceTimer.restart();
    }

    function flushSave() {
        if (saveDebounceTimer.running) {
            saveDebounceTimer.stop();
            _performSave();
        }
    }

    function _performSave() {
        if (_loading)
            return ;

        var schema = target.schema;
        if (!schema)
            return ;

        // Desactivar temporalmente el watcher para evitar re-lectura redundante de nuestro propio cambio
        configFile.watchChanges = false;
        var values = {
        };
        for (var i = 0; i < schema.length; i++) {
            var s = schema[i];
            if (!s.key)
                continue;

            values[s.key] = target[s.key];
            // Almacenar passwords en keyring al guardar
            if (s.type === "password" && ConfigIO.secretToolAvailable) {
                var pw = target[s.key];
                if (pw && pw !== "" && pw !== s.default)
                    ConfigIO.storePassword(configName, s.key, pw.toString());

            }
        }
        var header = configName.toUpperCase() + " — Configuración";
        configFile.setText(ConfigIO.serializeIni(schema, values, header, configName));
        // Reactivar el watcher con un leve retraso para absorber eventos de inotify
        reenableWatcherTimer.restart();
    }

    Component.onDestruction: {
        safetyTimer.stop();
        reenableWatcherTimer.stop();
        binder.flushSave();
        configFile.waitForJob();
    }

    // Inicialización y conexiones dinámicas a propiedades del schema
    Component.onCompleted: {
        var schema = target.schema;
        for (var i = 0; i < schema.length; i++) {
            var s = schema[i];
            if (!s.key)
                continue;

            // Conectar dinámicamente: target.propiedadChanged -> binder.saveConfig
            var signalName = s.key + "Changed";
            if (signalName in target)
                target[signalName].connect(binder.saveConfig);

        }
        // Escuchar resolución de passwords del keyring
        ConfigIO.keyringPasswordResolved.connect(function(moduleId, key, password) {
            if (moduleId !== configName)
                return ;
 // Verificar que el key pertenece a este schema
            var schema = target.schema;
            for (var i = 0; i < schema.length; i++) {
                if (schema[i].key === key && schema[i].type === "password") {
                    binder._loading = true; // evitar que el cambio dispare saveConfig
                    target[key] = password;
                    binder._loading = false;
                    return ;
                }
            }
        });
    }
}
