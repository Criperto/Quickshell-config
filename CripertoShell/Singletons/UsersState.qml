// UsersState.qml — estado + acciones del módulo "Usuarios".
//
// Lee la lista de usuarios humanos del sistema (uid >= 1000 + root)
// vía `getent passwd` y detecta admins por pertenencia al grupo `wheel`.
//
// Las mutaciones (chfn, gpasswd, passwd, useradd, install avatar) se
// implementan en fases posteriores vía `sudo -A` + SudoAskDialog. Acá
// quedan declaradas como placeholders callable.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
Singleton {
    id: root

    // Estado expuesto
    property var users: []                 // [{ username, uid, gecos, home, shell, isAdmin, isSystem, avatarPath }, ...]
    property string selectedUsername: ""
    property bool createMode: false
    property bool loading: false
    property string lastError: ""
    property string pickedAvatarPath: ""       // path elegido en el file picker
    property string pendingAvatarTempPath: ""  // path temp generado por el cropper

    // root locked-by-default: requiere auth (sudo -A true) antes de exponer data
    // y de habilitar la edición. Se resetea al cambiar de usuario seleccionado.
    property bool rootUnlocked: false

    // true si el usuario que ejecuta Quickshell pertenece al grupo wheel (o es root).
    // Se actualiza en cada refresh(). Usado por ConfigRegistry para decidir
    // si el módulo "users" es visible en el sidebar.
    property bool currentUserIsSudoer: false

    readonly property bool opInFlight: _opRunning
    property string _creatingUsername: ""
    property string _completedCreatedUsername: ""

    signal usersRefreshed()
    signal rootUnlockFailed()
    signal userCreated(string username)

    onSelectedUsernameChanged: {
        if (selectedUsername !== "root") rootUnlocked = false
    }

    // Derivadas
    readonly property var selectedUser: {
        if (!selectedUsername) return null
        for (var i = 0; i < users.length; i++) {
            if (users[i].username === selectedUsername) return users[i]
        }
        return null
    }

    readonly property int adminCount: {
        var n = 0
        for (var i = 0; i < users.length; i++) {
            if (users[i].isAdmin) n++
        }
        return n
    }

    readonly property bool isLastAdmin:
        !!(selectedUser && selectedUser.isAdmin && adminCount === 1)

    // Refresh (lectura paralela getent passwd + grupo wheel)
    property string _passwdBuf: ""
    property string _wheelBuf: ""
    property bool _passwdDone: false
    property bool _wheelDone: false

    function refresh() {
        loading = true
        _passwdBuf = ""
        _wheelBuf = ""
        _passwdDone = false
        _wheelDone = false
        getentProc.running = false
        wheelProc.running = false
        getentProc.running = true
        wheelProc.running = true
    }

    Process {
        id: getentProc
        command: ["sh", "-c", "getent passwd | awk -F: '$3>=1000 && $3<65534 || $1==\"root\"'"]
        stdout: StdioCollector {
            onStreamFinished: {
                root._passwdBuf = text
                root._passwdDone = true
                root._tryAssemble()
            }
        }
    }

    property string _adminGroup: "wheel"

    Process {
        id: wheelProc
        command: ["sh", "-c",
            "w=$(getent group wheel 2>/dev/null | cut -d: -f4); " +
            "s=$(getent group sudo 2>/dev/null | cut -d: -f4); " +
            "admin_grp=\"wheel\"; " +
            "if getent group wheel >/dev/null 2>&1; then admin_grp=\"wheel\"; elif getent group sudo >/dev/null 2>&1; then admin_grp=\"sudo\"; fi; " +
            "cur=$(id -Gn 2>/dev/null); " +
            "printf 'ADMIN_GRP=%s\\nCUR_GROUPS=%s\\nMEMBERS=%s,%s\\n' \"$admin_grp\" \"$cur\" \"$w\" \"$s\""]
        stdout: StdioCollector {
            onStreamFinished: {
                root._wheelBuf = text
                root._wheelDone = true
                root._tryAssemble()
            }
        }
    }

    function _tryAssemble() {
        if (!_passwdDone || !_wheelDone) return

        // Parse miembros de wheel/sudo y grupos del usuario actual (id -Gn).
        var wheelMembers = {}
        var curUserGroups = {}
        var bufLines = _wheelBuf.split("\n")
        for (var b = 0; b < bufLines.length; b++) {
            var line = bufLines[b].trim()
            if (line.indexOf("ADMIN_GRP=") === 0) {
                var grp = line.substring(10).trim()
                if (grp === "wheel" || grp === "sudo") root._adminGroup = grp
            } else if (line.indexOf("CUR_GROUPS=") === 0) {
                var cg = line.substring(11).trim().split(/\s+/)
                for (var g = 0; g < cg.length; g++) {
                    if (cg[g] !== "") curUserGroups[cg[g]] = true
                }
            } else if (line.indexOf("MEMBERS=") === 0) {
                var members = line.substring(8).split(",")
                for (var k = 0; k < members.length; k++) {
                    var m = members[k].trim()
                    if (m !== "") wheelMembers[m] = true
                }
            }
        }

        // ¿El usuario que corre Quickshell puede escalar privilegios?
        var _currentUser = Quickshell.env("USER") ?? ""
        root.currentUserIsSudoer = !!curUserGroups["wheel"] || !!curUserGroups["sudo"] || !!wheelMembers[_currentUser] || _currentUser === "root"

        var list = []
        var lines = _passwdBuf.split("\n")
        for (var i = 0; i < lines.length; i++) {
            var ln = lines[i]
            if (ln === "") continue
            // user:x:uid:gid:gecos:home:shell
            var parts = ln.split(":")
            if (parts.length < 7) continue
            var username = parts[0]
            var uid      = parseInt(parts[2], 10)
            var gecos    = parts[4]
            var home     = parts[5]
            var shell    = parts[6]
            var isAdmin  = !!wheelMembers[username]
            var isSystem = (uid < 1000) && (username !== "root")

            list.push({
                username: username,
                uid: uid,
                gecos: gecos,
                home: home,
                shell: shell,
                isAdmin: isAdmin,
                isSystem: isSystem,
                // Path canónico de AccountsService. Si no existe, el QML
                // resuelve fallback en el delegate (Image.onStatusChanged
                // probando <home>/.face).
                avatarPath: "file:///var/lib/AccountsService/icons/" + username
            })
        }

        root.users = list
        root.loading = false
        root.usersRefreshed()
        if (root._completedCreatedUsername !== "") {
            var createdName = root._completedCreatedUsername
            root._completedCreatedUsername = ""
            for (var j = 0; j < list.length; j++) {
                if (list[j].username === createdName) {
                    root.userCreated(createdName)
                    break
                }
            }
        }
    }

    // Helpers de quoting / askpass
    function _askpass() {
        return ConfigIO.shellDir + "/modules/polkit/asksudo"
    }

    function _safeUser(username) {
        // Username POSIX: letras, dígitos, guion bajo, guion. Resto se descarta.
        return String(username).replace(/[^a-zA-Z0-9_-]/g, "")
    }

    function _shSingleQuote(s) {
        // Wrap en comillas simples seguras escapando ' como '\''.
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
    }

    // Cola de operaciones (serializa sudo -A)
    property var _opQueue: []
    property bool _opRunning: false

    function _enqueue(opFn) {
        _opQueue.push(opFn)
        if (!_opRunning) _drainQueue()
    }

    function _drainQueue() {
        if (_opQueue.length === 0) {
            _opRunning = false
            if (root._creatingUsername !== "" && root.lastError === "") {
                root._completedCreatedUsername = root._creatingUsername
            }
            root._creatingUsername = ""
            root.refresh()
            return
        }
        _opRunning = true
        var fn = _opQueue.shift()
        fn()
    }

    // setGecos
    Process {
        id: setGecosProc
        command: []
        onExited: (code, status) => {
            if (code !== 0) root.lastError = "chfn failed (" + code + ")"
            root._drainQueue()
        }
    }

    function setGecos(username, newGecos) {
        var u = _safeUser(username)
        if (u === "") return
        var safeGecos = _shSingleQuote(newGecos)
        var safeUser  = _shSingleQuote(u)
        var askpass   = _shSingleQuote(_askpass())
        _enqueue(function() {
            var cmd = "env SUDO_ASKPASS=" + askpass
                    + " sudo -A chfn -f " + safeGecos + " " + safeUser
            setGecosProc.command = ["sh", "-c", cmd]
            setGecosProc.running = false
            setGecosProc.running = true
        })
    }

    // setAdmin (agregar / quitar de wheel)
    Process {
        id: setAdminAddProc
        command: []
        onExited: (code, status) => {
            if (code !== 0) root.lastError = "gpasswd -a failed (" + code + ")"
            root._drainQueue()
        }
    }

    Process {
        id: setAdminDelProc
        command: []
        onExited: (code, status) => {
            if (code !== 0) root.lastError = "gpasswd -d failed (" + code + ")"
            root._drainQueue()
        }
    }

    function setAdmin(username, makeAdmin) {
        var u = _safeUser(username)
        if (u === "") return
        var safeUser = _shSingleQuote(u)
        var askpass  = _shSingleQuote(_askpass())
        _enqueue(function() {
            if (makeAdmin) {
                var cmd = "env SUDO_ASKPASS=" + askpass
                        + " sudo -A gpasswd -a " + safeUser + " " + root._adminGroup
                setAdminAddProc.command = ["sh", "-c", cmd]
                setAdminAddProc.running = false
                setAdminAddProc.running = true
            } else {
                var cmd2 = "env SUDO_ASKPASS=" + askpass
                         + " sudo -A gpasswd -d " + safeUser + " " + root._adminGroup
                setAdminDelProc.command = ["sh", "-c", cmd2]
                setAdminDelProc.running = false
                setAdminDelProc.running = true
            }
        })
    }

    // changePassword (chpasswd leyendo de stdin)
    //
    // chpasswd lee líneas "user:password\n" de stdin hasta EOF. Para
    // cerrar el pipe usamos `stdinEnabled = false` (la API de
    // Quickshell.Io.Process no expone closeStdin explícito).
    property string _pendingPwUser: ""
    property string _pendingPwValue: ""

    Process {
        id: chpasswdProc
        command: []
        stdinEnabled: true
        onStarted: {
            chpasswdProc.write(root._pendingPwUser + ":" + root._pendingPwValue + "\n")
            // Limpiar pwd de memoria apenas se escribió al pipe.
            root._pendingPwValue = ""
            // Cerrar stdin para que chpasswd vea EOF y termine.
            chpasswdProc.stdinEnabled = false
        }
        onExited: (code, status) => {
            root._pendingPwUser = ""
            root._pendingPwValue = ""
            // Reabilitar stdin para próxima invocación.
            chpasswdProc.stdinEnabled = true
            if (code !== 0) {
                root.lastError = "chpasswd failed (" + code + ")"
                root._creatingUsername = ""
            }
            root._drainQueue()
        }
    }

    function changePassword(username, password) {
        var u = _safeUser(username)
        if (u === "") return
        var askpass = _shSingleQuote(_askpass())
        _enqueue(function() {
            root._pendingPwUser  = u
            root._pendingPwValue = String(password)
            chpasswdProc.command = ["sh", "-c",
                "env SUDO_ASKPASS=" + askpass + " sudo -A chpasswd"]
            chpasswdProc.running = false
            chpasswdProc.stdinEnabled = true
            chpasswdProc.running = true
        })
    }

    // deleteUser
    Process {
        id: userdelProc
        command: []
        onExited: (code, status) => {
            if (code !== 0) root.lastError = "userdel failed (" + code + ")"
            // Nota: si se borró el usuario seleccionado, el manager
            // deberá deseleccionar al ver users[] actualizado tras refresh.
            root._drainQueue()
        }
    }

    function deleteUser(username) {
        var u = _safeUser(username)
        if (u === "") return
        var safeUser = _shSingleQuote(u)
        var askpass  = _shSingleQuote(_askpass())
        _enqueue(function() {
            var cmd = "env SUDO_ASKPASS=" + askpass
                    + " sudo -A userdel -r " + safeUser
            userdelProc.command = ["sh", "-c", cmd]
            userdelProc.running = false
            userdelProc.running = true
        })
    }

    // createUser (useradd + chpasswd encadenados via cola)
    Process {
        id: useraddProc
        command: []
        onExited: (code, status) => {
            if (code !== 0) {
                root.lastError = "useradd failed (" + code + ")"
                root._creatingUsername = ""
                // Descartar ops siguientes (incluido el changePassword
                // encolado): no queremos setear password sobre un user
                // que no se creó.
                root._opQueue = []
            }
            root._drainQueue()
        }
    }

    function createUser(username, gecos, password, asAdmin) {
        root.lastError = ""
        root._creatingUsername = ""
        root._completedCreatedUsername = ""
        // Validaciones en QML antes de invocar shell
        var uname = String(username)
        if (!/^[a-z_][a-z0-9_-]{0,31}$/.test(uname)) {
            root.lastError = "Invalid username"
            return
        }
        for (var i = 0; i < root.users.length; i++) {
            if (root.users[i].username === uname) {
                root.lastError = I18n.t("config.users.error_username_taken",
                                        "Username already exists")
                return
            }
        }
        if (String(password).length === 0) {
            root.lastError = "Empty password"
            return
        }

        root._creatingUsername = uname

        // Op 1: useradd
        var safeUser  = _shSingleQuote(uname)
        var safeGecos = _shSingleQuote(gecos)
        var askpass   = _shSingleQuote(_askpass())
        var groupFlag = asAdmin === true ? (" -G " + root._adminGroup) : ""
        _enqueue(function() {
            var cmd = "env SUDO_ASKPASS=" + askpass
                    + " sudo -A useradd -m -c " + safeGecos
                    + " -s /bin/bash" + groupFlag + " " + safeUser
            useraddProc.command = ["sh", "-c", cmd]
            useraddProc.running = false
            useraddProc.running = true
        })

        // Op 2: setear password
        // changePassword hace su propio _enqueue → queda encolado DESPUÉS
        // de useradd. Si useradd falla, su onExited vacía _opQueue antes
        // de _drainQueue() y este enqueue queda descartado.
        changePassword(uname, password)
    }

    // File picker via qs-helper file-picker (xdg-desktop-portal)
    Process {
        id: pickerProc
        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                var path = text.replace(/\s+$/, "")
                console.log("[UsersState] pickerProc stdout:", JSON.stringify(path))
                if (path !== "") {
                    // Forzar trigger del Connections aunque sea el mismo path
                    // (re-pick del mismo archivo).
                    root.pickedAvatarPath = ""
                    root.pickedAvatarPath = path
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.length > 0)
                    console.warn("[UsersState] pickerProc stderr:", text)
            }
        }
        onExited: (code, status) => {
            console.log("[UsersState] pickerProc exit:", code, "status:", status)
        }
    }

    function openFilePicker() {
        if (pickerProc.running) {
            console.log("[UsersState] openFilePicker: ya hay un picker corriendo, ignorando")
            return
        }
        var binPath = ConfigIO.qsHelperBin
        console.log("[UsersState] openFilePicker invoking:", binPath)
        pickerProc.command = [binPath, "file-picker", "--title", I18n.t("config.users.select_image", "Seleccionar imagen"), "--filter", I18n.t("config.users.image_filter_label", "Imágenes") + ":*.png:*.jpg:*.jpeg:*.webp:*.bmp:*.svg:*.tiff:*.avif"]
        pickerProc.running = true
    }

    // Fase 4A: setAvatar (install a AccountsService + ~/.face)
    //
    // 3 acciones en una sola invocación sudo -A:
    //   1) install -m 0644 <src> /var/lib/AccountsService/icons/<user>
    //   2) install -m 0644 <src> <home>/.face
    //   3) chown <user>:<user> <home>/.face
    Process {
        id: setAvatarProc
        command: []
        onExited: (code, status) => {
            if (code !== 0) root.lastError = "setAvatar failed (" + code + ")"
            root._drainQueue()
        }
    }

    function setAvatar(username, srcPath) {
        if (!srcPath || srcPath === "") return
        var u = _safeUser(username)
        if (u === "") return

        // Encontrar home del user destino.
        var home = ""
        for (var i = 0; i < users.length; i++) {
            if (users[i].username === u) { home = users[i].home; break }
        }
        if (home === "") return

        var safeUser = _shSingleQuote(u)
        var safeSrc  = _shSingleQuote(srcPath)
        var safeHome = _shSingleQuote(home)
        var askpass  = _shSingleQuote(_askpass())

        _enqueue(function() {
            // Composición segura: encadenar las 3 acciones en un sh -c.
            var sh =
                "install -m 0644 -D " + safeSrc + " /var/lib/AccountsService/icons/" + safeUser + " && " +
                "install -m 0644 " + safeSrc + " " + safeHome + "/.face && " +
                "chown " + safeUser + ":" + safeUser + " " + safeHome + "/.face"
            var cmd = "env SUDO_ASKPASS=" + askpass +
                      " sudo -A sh -c " + _shSingleQuote(sh)
            setAvatarProc.command = ["sh", "-c", cmd]
            setAvatarProc.running = false
            setAvatarProc.running = true
        })
    }

    // unlockRoot: verifica que el usuario actual pueda escalar (sudo -A true)
    Process {
        id: unlockRootProc
        command: []
        onExited: (code, status) => {
            if (code === 0) {
                root.rootUnlocked = true
            } else {
                root.rootUnlocked = false
                root.lastError = "auth failed (" + code + ")"
                root.rootUnlockFailed()
            }
        }
    }

    function unlockRoot() {
        var askpass = _shSingleQuote(_askpass())
        unlockRootProc.command = ["sh", "-c",
            "env SUDO_ASKPASS=" + askpass + " sudo -A -k true"]
        unlockRootProc.running = false
        unlockRootProc.running = true
    }

    Component.onCompleted: refresh()

    Component.onDestruction: {
        root._creatingUsername = ""
        root._completedCreatedUsername = ""
        if (getentProc.running)      getentProc.running      = false
        if (wheelProc.running)       wheelProc.running       = false
        if (setGecosProc.running)    setGecosProc.running    = false
        if (setAdminAddProc.running) setAdminAddProc.running = false
        if (setAdminDelProc.running) setAdminDelProc.running = false
        if (chpasswdProc.running)    chpasswdProc.running    = false
        if (userdelProc.running)     userdelProc.running     = false
        if (useraddProc.running)     useraddProc.running     = false
        if (pickerProc.running)      pickerProc.running      = false
        if (setAvatarProc.running)   setAvatarProc.running   = false
        if (unlockRootProc.running)  unlockRootProc.running  = false
    }
}
