// ─────────────────────────────────────────────────────────────────────────────
// PrivacyPopup.qml  —  Popup de uso de cámara y micrófono
//
// RESPONSABILIDADES:
//   • Mostrar qué aplicaciones están usando la cámara y/o el micrófono
//   • Refrescar la lista al abrirse y cada 2 s mientras esté abierto
//   • Seguir el mismo patrón visual (morphBg + fade) que NotificationPopup
//
// INTEGRACIÓN CON POPUPMANAGER:
//   Clave: "privacy"
//   La píldora de privacidad en MainPanel.qml hace toggle("privacy").
//
// DETECCIÓN DE APPS:
//   Cámara  → lsof -F c /dev/video*  (nombre del comando del proceso)
//   Micrófono → pw-dump + python3     (application.name / node.name del nodo PipeWire)
// ─────────────────────────────────────────────────────────────────────────────

import ".."
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    // ─────────────────────────────────────────────────────────────────────────
    // LAZY LOADER
    // active mientras el popup está abierto (current) O cerrándose (previous).
    // ─────────────────────────────────────────────────────────────────────────
    LazyLoader {
        active: AppletManager.current === "privacy" || AppletManager.previous === "privacy"

        // ─────────────────────────────────────────────────────────────────────
        // VENTANA FULLSCREEN TRANSPARENTE
        // Captura clics fuera del card para cerrar el popup.
        // ─────────────────────────────────────────────────────────────────────
        PanelWindow {
            id: privacyWindow

            screen: AppletManager.anchorScreen ?? Quickshell.screens[0]

            WlrLayershell.namespace:     "privacy_applet"
            WlrLayershell.layer:         WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors.top:    true
            anchors.bottom: true
            anchors.left:   true
            anchors.right:  true
            exclusiveZone:  0
            color:          "transparent"

            readonly property real _sideMargin: 8
            function clampX(rawX, w) {
                return Math.max(_sideMargin,
                       Math.min(width - w - _sideMargin, rawX))
            }

            readonly property real effectiveAnchorX:
                AppletManager.current === "privacy"
                    ? AppletManager.anchorX
                    : AppletManager.prevAnchorX

            // ── Safety timer: evita cierre inmediato al abrir ──────────────────────────
            Timer {
                id: _proximityGuard
                interval: 300
                running: false
                repeat: false
            }
            // Reiniciar el guard cada vez que el applet se abre
            Connections {
                target: AppletManager
                function onCurrentChanged() {
                    if (AppletManager.current === "privacy") _proximityGuard.restart()
                }
            }

            // ── Dismiss por proximidad ─────────────────────────────────────────────────
            MouseArea {
                anchors.fill: parent
                z: 0
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                // Margen = 10% de la dimensión menor de la pantalla, mínimo 80px
                readonly property real _marg: Math.max(80, Math.min(parent.width, parent.height) * 0.10)

                function _checkProx(mx, my) {
                    if (_proximityGuard.running) return
                    if (morphBg.width <= 0 || morphBg.height <= 0) return

                    var minX = morphBg.x - _marg
                    var maxX = morphBg.x + morphBg.width  + _marg
                    var minY = morphBg.y - _marg
                    var maxY = morphBg.y + morphBg.height + _marg

                    // Corredor seguro hacia el MainPanel (barra superior o inferior)
                    if (AppletManager.barAtBottom) maxY = parent.height
                    else                           minY = 0

                    var inZone = mx >= minX && mx <= maxX && my >= minY && my <= maxY
                    if (!inZone) AppletManager.close()
                }

                onPositionChanged: (mouse) => _checkProx(mouse.x, mouse.y)
                onClicked: AppletManager.close()
            }

            // ─────────────────────────────────────────────────────────────────
            // MODELOS DE DATOS — leídos del singleton PrivacyState (single source).
            // ─────────────────────────────────────────────────────────────────
            readonly property var cameraApps:  PrivacyState.cameraApps
            readonly property var micApps:     PrivacyState.micApps
            readonly property var sshSessions: PrivacyState.sshSessions
            readonly property var castApps:    PrivacyState.castApps

            // ─────────────────────────────────────────────────────────────────
            // FONDO MORFABLE (morphBg)
            // Anclado top-LEFT para alinearse con la píldora de privacidad.
            // Mismo patrón que NotificationPopup: snaps a prevCardWidth/Height
            // y luego anima hacia el tamaño real del card.
            // ─────────────────────────────────────────────────────────────────
            ClippingRectangle {
                id: morphBg

                anchors.top:          AppletManager.barAtBottom ? undefined : parent.top
                anchors.bottom:       AppletManager.barAtBottom ? parent.bottom : undefined
                anchors.topMargin:    AppletManager.barAtBottom ? 0 : (privacyWindow.margins.top + AppletManager.barTopOffset + 5)
                anchors.bottomMargin: AppletManager.barAtBottom ? (privacyWindow.margins.bottom + AppletManager.barBottomOffset + 5) : 0

                property bool skipAnim: true
                property bool _rebound: false

                readonly property real targetX: {
                    var w = privacyCard.width
                    var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                    return AppletManager.calcX(privacyWindow.effectiveAnchorX, w, screenW, privacyWindow._sideMargin)
                }
                x: targetX
                Behavior on x      { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on width  { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                radius: 16
                color: BarStyleConfig.appletBgColor

                function rebindWhenReady() {
                    if (_rebound || parent.width <= 0) return
                    _rebound = true
                    var hasPrev = AppletManager.prevAnchorX > 0
                                && AppletManager.prevAnchorScreen === AppletManager.anchorScreen
                    if (hasPrev) {
                        skipAnim = false
                        width  = Qt.binding(function() { return privacyCard.width  })
                        height = Qt.binding(function() { return privacyCard.height })
                        x      = Qt.binding(function() { return morphBg.targetX   })
                    } else {
                        width  = Qt.binding(function() { return privacyCard.width  })
                        height = Qt.binding(function() { return privacyCard.height })
                        x      = Qt.binding(function() { return morphBg.targetX   })
                        skipAnim = false
                    }
                }

                Component.onCompleted: {
                    width  = AppletManager.prevCardWidth  > 0 ? AppletManager.prevCardWidth  : privacyCard.width
                    height = AppletManager.prevCardHeight > 0 ? AppletManager.prevCardHeight : privacyCard.height
                    var sameScreen = AppletManager.prevAnchorScreen === AppletManager.anchorScreen
                    if (AppletManager.prevAnchorX > 0 && sameScreen) {
                        var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                        x = AppletManager.calcX(AppletManager.prevAnchorX, width, screenW, privacyWindow._sideMargin)
                    } else {
                        var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                        x = parent.width > 0 ? targetX : AppletManager.calcX(AppletManager.anchorX, width, screenW, 8)
                    }
                    rebindWhenReady()
                }

                Connections {
                    target: morphBg.parent
                    function onWidthChanged() { morphBg.rebindWhenReady() }
                }

            // ── Tarjeta principal (hijo de morphBg, clippeada por él) ──────
            Rectangle {
                id: privacyCard


                width:  250
                height: Math.min(cardContent.implicitHeight + 24, 400)
                //Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                radius: 16
                color:  "transparent"

                // Fade-in (con delay si hay morph previo)

                // Reportar dimensiones al AppletManager para el morph del próximo popup
                Component.onCompleted: { AppletManager.cardWidth = width; AppletManager.cardHeight = height }
                onWidthChanged:  AppletManager.cardWidth  = width
                onHeightChanged: AppletManager.cardHeight = height

                // Bloquea clics dentro del card para que no lleguen al fondo
                MouseArea { anchors.fill: parent; onClicked: {} }

                // ─────────────────────────────────────────────────────────────
                // LAYOUT PRINCIPAL
                // ─────────────────────────────────────────────────────────────
                ColumnLayout {
                    id: cardContent
                    anchors {
                        top:   parent.top;   topMargin:   12
                        left:  parent.left;  leftMargin:  12
                        right: parent.right; rightMargin: 12
                    }
                    spacing: 8

                    // ── ENCABEZADO ─────────────────────────────────────────────
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        // Ícono de escudo de privacidad
                        Image {
                            width:  14
                            height: 14
                            source: Theme.iconsPath + "shield.svg"
                            sourceSize: Qt.size(14, 14)
                            Layout.alignment: Qt.AlignVCenter

                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization:      1.0
                                colorizationColor: "#3DDC84"
                            }
                        }

                        Text {
                            text:  I18n.t("applets.privacy.title")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                            Layout.fillWidth: true
                        }
                    }

                    // ── DIVISOR ────────────────────────────────────────────────
                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color:  Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                    }

                    // ── SECCIÓN CÁMARA ─────────────────────────────────────────
                    ColumnLayout {
                        visible:         cameraApps.count > 0
                        Layout.fillWidth: true
                        spacing:          5

                        // Etiqueta de sección
                        RowLayout {
                            spacing: 5
                            Image {
                                width:  12;  height: 12
                                source: Theme.iconsPath + "camera.svg"
                                sourceSize: Qt.size(12, 12)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization:      1.0
                                    colorizationColor: "#3DDC84"
                                }
                            }
                            Text {
                                text:  I18n.t("applets.privacy.camera")
                                color: "#3DDC84"
                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            }
                        }

                        // Lista de apps
                        Repeater {
                            model: cameraApps
                            delegate: RowLayout {
                                Layout.fillWidth: true
                                spacing: 7

                                // Bullet
                                Rectangle {
                                    width:  5;  height: 5;  radius: 3
                                    color:  Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.45)
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                Text {
                                    text:             model.appName
                                    color:            Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 12 }
                                    elide:            Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }
                    }

                    // ── DIVISOR ENTRE SECCIONES (solo si ambas están activas) ──
                    Rectangle {
                        visible:          cameraApps.count > 0 && micApps.count > 0
                        Layout.fillWidth: true
                        height:           1
                        color:            Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                    }

                    // ── SECCIÓN MICRÓFONO ──────────────────────────────────────
                    ColumnLayout {
                        visible:          micApps.count > 0
                        Layout.fillWidth: true
                        spacing:          5

                        // Etiqueta de sección
                        RowLayout {
                            spacing: 5
                            Image {
                                width:  12;  height: 12
                                source: Theme.iconsPath + "microphone.svg"
                                sourceSize: Qt.size(12, 12)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization:      1.0
                                    colorizationColor: "#3DDC84"
                                }
                            }
                            Text {
                                text:  I18n.t("applets.privacy.microphone")
                                color: "#3DDC84"
                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            }
                        }

                        // Lista de apps
                        Repeater {
                            model: micApps
                            delegate: RowLayout {
                                Layout.fillWidth: true
                                spacing: 7

                                // Bullet
                                Rectangle {
                                    width:  5;  height: 5;  radius: 3
                                    color:  Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.45)
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                Text {
                                    text:             model.appName
                                    color:            Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 12 }
                                    elide:            Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }
                    }

                    // ── DIVISOR ANTES DE CAST (si hay algo antes y cast activo) ─
                    Rectangle {
                        visible:          (cameraApps.count > 0 || micApps.count > 0) && castApps.count > 0
                        Layout.fillWidth: true
                        height:           1
                        color:            Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                    }

                    // ── SECCIÓN CAST (pantalla compartida) ─────────────────────
                    ColumnLayout {
                        visible:          castApps.count > 0
                        Layout.fillWidth: true
                        spacing:          5

                        RowLayout {
                            spacing: 5
                            Image {
                                width:  12;  height: 12
                                source: Theme.iconsPath + "cast.svg"
                                sourceSize: Qt.size(12, 12)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization:      1.0
                                    colorizationColor: "#3DDC84"
                                }
                            }
                            Text {
                                text:  I18n.t("applets.privacy.screen_share")
                                color: "#3DDC84"
                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            }
                        }

                        Repeater {
                            model: castApps
                            delegate: RowLayout {
                                Layout.fillWidth: true
                                spacing: 7

                                Rectangle {
                                    width:  5;  height: 5;  radius: 3
                                    color:  Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.45)
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                Text {
                                    text:             model.appName
                                    color:            Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 12 }
                                    elide:            Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }
                    }

                    // ── DIVISOR ANTES DE SSH (si hay algo antes y SSH activo) ──
                    Rectangle {
                        visible:          (cameraApps.count > 0 || micApps.count > 0 || castApps.count > 0) && sshSessions.count > 0
                        Layout.fillWidth: true
                        height:           1
                        color:            Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                    }

                    // ── SECCIÓN SSH ────────────────────────────────────────────
                    ColumnLayout {
                        visible:          sshSessions.count > 0
                        Layout.fillWidth: true
                        spacing:          5

                        // Etiqueta de sección
                        RowLayout {
                            spacing: 5
                            Image {
                                width:  12;  height: 12
                                source: Theme.iconsPath + "terminal.svg"
                                sourceSize: Qt.size(12, 12)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization:      1.0
                                    colorizationColor: "#FF8C00"
                                }
                            }
                            Text {
                                text:  I18n.t("applets.privacy.ssh_access")
                                color: "#FF8C00"
                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            }
                        }

                        // Lista de sesiones
                        Repeater {
                            model: sshSessions
                            delegate: RowLayout {
                                Layout.fillWidth: true
                                spacing: 7

                                // Bullet
                                Rectangle {
                                    width:  5;  height: 5;  radius: 3
                                    color:  Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.45)
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                Text {
                                    text:             model.sessionInfo
                                    color:            Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 12 }
                                    elide:            Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }
                    }

                    // ── ESTADO VACÍO (ningún dispositivo activo al abrir) ──────
                    // Raro en la práctica (la píldora solo aparece cuando algo está activo),
                    // pero cubre el momento de transición / delay del polling.
                    Item {
                        visible:          cameraApps.count === 0 && micApps.count === 0 && sshSessions.count === 0 && castApps.count === 0
                        Layout.fillWidth: true
                        implicitHeight:   emptyText.implicitHeight

                        Text {
                            id:               emptyText
                            anchors.centerIn: parent
                            text:             I18n.t("applets.privacy.no_activity")
                            color:            Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.4)
                            font { family: Theme.fontFamily; pixelSize: 12 }
                        }
                    }

                    // Espaciador inferior
                    Item { height: 4 }
                }
            }
            // ── fin Rectangle privacyCard ───────────────────────────────────────

            } // morphBg

            // ── fin PanelWindow ────────────────────────────────────────────────
        }
        // ── fin LazyLoader ─────────────────────────────────────────────────────────
    }
}
