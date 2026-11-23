import "."
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import CripertoShell 1.0

// WelcomeOverlay.qml — Overlay no cerrable que actúa como vista previa de opacidad, radius y gapsOut.
PanelWindow {
    id: win

    property var modelData
    property string targetScreenName: ""
    property bool showWindow: false
    property bool closing: false
    property bool testMode: false

    signal closeRequested()

    readonly property bool isTargetScreen: targetScreenName !== ""
        ? (screen && screen.name === targetScreenName)
        : (Quickshell.screens && Quickshell.screens.length > 0 && screen === Quickshell.screens[0])

    readonly property int cardGap: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.gapsOut >= 0)
        ? HyprlandConfig.gapsOut
        : 10
    readonly property int cardRadius: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.rounding >= 0)
        ? HyprlandConfig.rounding
        : 20

    property real animatedGap: cardGap
    Behavior on animatedGap {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation {
            spring: 10.0
            damping: 0.85
            mass: 1.0
            epsilon: 0.30
        }
    }

    screen: modelData
    visible: win.showWindow && win.isTargetScreen
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (win.visible && !win.closing && !(previewCard.currentStep === 3 && appsPage.isInstalling))
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.OnDemand
    // qsf-welcome activa ignore_alpha = 0.1 en Hyprland para conservar blur en opacidades < 50%
    WlrLayershell.namespace: Theme.panelOpacity < 0.5 ? "qsf-welcome" : "qs-welcome"
    color: "transparent"

    anchors {
        top: true
        left: true
        bottom: true
        right: true
    }

    onVisibleChanged: {
        if (visible && !win.closing) {
            contentItem.forceActiveFocus()
        }
    }

    contentItem {
        focus: true
        // Overlay no cerrable: absorber Escape sin cerrar
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                event.accepted = true
            }
        }
    }

    // Bloquea cualquier clic en el margen exterior para no cerrar ni filtrar al escritorio
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: {}
    }

    Rectangle {
        id: previewCard

        property int currentStep: 0
        readonly property int totalSteps: 4

        anchors.fill: parent
        anchors.margins: win.animatedGap
        radius: win.cardRadius
        clip: true

        opacity: (win.showWindow && !win.closing) ? 1.0 : 0.0
        color: Qt.hsva(
            Theme.surface.hsvHue < 0 ? 0.0 : Theme.surface.hsvHue,
            Math.min(1.0, Theme.surface.hsvSaturation),
            Math.min(1.0, Theme.surface.hsvValue + 0.06),
            GamemodeService.gamemodeActive ? 1.0 : Theme.panelOpacity
        )
        border.width: 1
        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation {
                duration: 200
                easing.type: Easing.OutCubic
            }
        }

        Behavior on radius {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring: 10.0
                damping: 0.85
                mass: 1.0
                epsilon: 0.30
            }
        }

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 120 }
        }

        // Contenedor de páginas (cross-fade determinístico)
        Item {
            id: pagesHost
            anchors.fill: parent

            WelcomeHeroPage {
                anchors.fill: parent
                opacity: previewCard.currentStep === 0 ? 1.0 : 0.0
                visible: opacity > 0.001
                enabled: previewCard.currentStep === 0

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
            }

            WelcomeHyprlandPage {
                anchors.fill: parent
                opacity: previewCard.currentStep === 1 ? 1.0 : 0.0
                visible: opacity > 0.001
                enabled: previewCard.currentStep === 1

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
            }

            WelcomeShellPage {
                anchors.fill: parent
                opacity: previewCard.currentStep === 2 ? 1.0 : 0.0
                visible: opacity > 0.001
                enabled: previewCard.currentStep === 2

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
            }

            WelcomeAppsPage {
                id: appsPage
                anchors.fill: parent
                testMode: win.testMode
                opacity: previewCard.currentStep === 3 ? 1.0 : 0.0
                visible: opacity > 0.001
                enabled: previewCard.currentStep === 3
                onCompleted: {
                    if (previewCard.currentStep < previewCard.totalSteps - 1) {
                        previewCard.currentStep++
                    } else {
                        win.closeRequested()
                    }
                }

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
            }
        }

        // Barra inferior de acciones:
        // - En Página 1: "Hacerlo más tarde" y "Continuar" juntos abajo a la derecha.
        // - Desde Página 2: "Hacerlo más tarde" se desliza con spring a la izquierda y "Atrás" crece con spring.
        Item {
            id: footerBar
            property bool _ready: false
            Component.onCompleted: Qt.callLater(function() { footerBar._ready = true; })

            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
                leftMargin: 32
                rightMargin: 32
                bottomMargin: 28
            }
            height: Math.max(laterBtn.implicitHeight, nextBtn.implicitHeight)

            SettingsActionButton {
                id: laterBtn
                implicitHeight: 36
                horizontalPadding: 24
                fontSize: Theme.fontSizeBody
                text: I18n.t("welcome.actions.later", "Hacerlo más tarde")
                btnColor: Theme.accent
                active: !(previewCard.currentStep === 3 && appsPage.isInstalling)
                anchors.verticalCenter: parent.verticalCenter
                x: previewCard.currentStep === 0
                    ? Math.max(0, footerBar.width - nextBtn.width - 12 - width)
                    : 0
                onClicked: win.closeRequested()

                Behavior on x {
                    enabled: win.visible && footerBar._ready && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 10.0
                        damping: 0.85
                        mass: 1.0
                        epsilon: 0.50
                    }
                }
            }

            Item {
                id: backBtnSlot
                property real revealScale: previewCard.currentStep > 0 ? 1.0 : 0.35

                anchors {
                    right: nextBtn.left
                    rightMargin: 12
                    verticalCenter: parent.verticalCenter
                }
                width: backBtn.implicitWidth
                height: backBtn.implicitHeight
                opacity: previewCard.currentStep > 0 ? 1.0 : 0.0
                visible: opacity > 0.001
                enabled: previewCard.currentStep > 0

                transform: Scale {
                    origin.x: backBtnSlot.width / 2
                    origin.y: backBtnSlot.height / 2
                    xScale: backBtnSlot.revealScale
                    yScale: backBtnSlot.revealScale
                }

                Behavior on revealScale {
                    enabled: win.visible && footerBar._ready && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 10.0
                        damping: 0.85
                        mass: 1.0
                        epsilon: 0.005
                    }
                }

                Behavior on opacity {
                    enabled: win.visible && footerBar._ready && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation {
                        duration: 150
                        easing.type: Easing.OutCubic
                    }
                }

                SettingsActionButton {
                    id: backBtn
                    anchors.fill: parent
                    implicitHeight: 36
                    horizontalPadding: 20
                    fontSize: Theme.fontSizeBody
                    text: I18n.t("welcome.actions.back", "Atrás")
                    iconSource: Theme.iconsPath + "chevron-left.svg"
                    iconSize: 14
                    btnColor: Theme.accent
                    active: !(previewCard.currentStep === 3 && appsPage.isInstalling)
                    onClicked: {
                        if (previewCard.currentStep > 0) {
                            previewCard.currentStep--
                        }
                    }
                }
            }

            SettingsActionButton {
                id: nextBtn
                readonly property bool isAppsStep: previewCard.currentStep === 3
                readonly property bool isFinalStep: previewCard.currentStep >= previewCard.totalSteps - 1
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                implicitHeight: 36
                horizontalPadding: 24
                fontSize: Theme.fontSizeBody
                active: !(isAppsStep && appsPage.isInstalling)
                iconSpin: isAppsStep && appsPage.isInstalling
                text: {
                    if (isAppsStep) {
                        if (appsPage.isInstalling) return I18n.t("welcome.actions.installing", "Instalando...")
                        if (appsPage.hasPendingInstall) return I18n.t("welcome.actions.install", "Instalar")
                    }
                    return isFinalStep
                        ? I18n.t("welcome.actions.finish", "Finalizar")
                        : I18n.t("welcome.actions.continue", "Continuar")
                }
                iconSource: {
                    if (isAppsStep) {
                        if (appsPage.isInstalling) return Theme.iconsPath + "loading.svg"
                        if (appsPage.hasPendingInstall) return Theme.iconsPath + "download.svg"
                    }
                    return Theme.iconsPath + (isFinalStep ? "check.svg" : "chevron-right.svg")
                }
                iconSize: 14
                btnColor: Theme.accent
                onClicked: {
                    if (isAppsStep) {
                        appsPage.commitAndProceed()
                    } else if (!isFinalStep) {
                        previewCard.currentStep++
                    } else {
                        win.closeRequested()
                    }
                }
            }
        }
    }
}
