// ─────────────────────────────────────────────────────────────────────────────
// EditablePasswordInput — Campo de entrada visual de contraseña para el Lockscreen.
//
// Muestra placeholder localizado cuando está vacío y glifos animados (círculos o
// formas vectoriales personalizadas) al escribir la contraseña con soporte para
// auto-scroll horizontal al desbordar el tamaño del widget.
// ─────────────────────────────────────────────────────────────────────────────
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import quickshell 1.0
import "."
import ".."

WidgetWrapper {
    id: root

    /** Datos del widget provenientes de EditorState */
    property var passwordData: null

    /** Contexto de autenticación PAM (LockContext) */
    property var context: null

    /** Factor de escala de monitor asignado */
    property real monitorScaleFactor: 1.0

    /** Señal emitida al hacer clic para enfocar la entrada en modo producción */
    signal inputClicked()

    objectData: passwordData

    // Dimensiones base y escala
    readonly property real baseW: effectiveData ? (effectiveData.baseWidth ?? 280) : 280
    readonly property real baseH: effectiveData ? (effectiveData.baseHeight ?? 44) : 44
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)

    contentWidth: Math.max(20, Math.round(baseW * effScaleX))
    contentHeight: Math.max(20, Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH

    // ── Estado de Contraseña y Reactividad ──
    readonly property string passwordText: root.context ? root.context.currentText : ""
    property int prevLength: 0
    readonly property bool placeholderVisible: passwordText.length === 0
    readonly property int dotsCount: passwordText.length

    readonly property bool isCustomShapesActive: {
        if (!effectiveData) return false
        return (effectiveData.useCustomShapes === true) && !!effectiveData.glyphGroupId
    }

    readonly property var glyphList: (isCustomShapesActive && root.stateRef && effectiveData && effectiveData.glyphGroupId)
        ? root.stateRef.resolvePasswordGlyphs(effectiveData.glyphGroupId)
        : []
    readonly property int glyphCount: glyphList.length

    readonly property real effectiveGlyphSize: isCustomShapesActive && effectiveData && effectiveData.glyphSize
        ? Math.max(4, Math.round(effectiveData.glyphSize * effScaleY))
        : Math.max(6, Math.round(root.renderedFontSize * 0.45))

    property var archetypeItemMap: ({})
    property int archetypeUpdateCounter: 0
    readonly property alias dotsRowRef: dotsRow

    function registerArchetype(idx, item) {
        archetypeItemMap[idx] = item
        archetypeUpdateCounter++
    }

    function unregisterArchetype(idx) {
        delete archetypeItemMap[idx]
        archetypeUpdateCounter++
    }

    function getArchetypeItem(idx) {
        var _ = archetypeUpdateCounter
        return archetypeItemMap[idx] ?? null
    }

    onPasswordTextChanged: {
        Qt.callLater(function() {
            prevLength = passwordText.length
        })
    }

    // ── Propiedades Tipográficas ──
    readonly property string fontFamily: {
        if (!effectiveData) return Theme.fontFamily
        if (effectiveData.useSystemFont && effectiveData.customFontFamily && effectiveData.customFontFamily !== "") {
            return effectiveData.customFontFamily
        }
        var fc = effectiveData.fontChoice ?? 0
        if (fc === 0) return Theme.fontFamilyDisplay || Theme.fontFamily
        if (fc === 1) return Theme.fontFamily
        if (fc === 2) return Theme.fontFamilyRounded || Theme.fontFamily
        if (fc === 3) return "monospace"
        return (effectiveData.customFontFamily && effectiveData.customFontFamily !== "") ? effectiveData.customFontFamily : Theme.fontFamily
    }

    readonly property real baseFontSize: effectiveData ? (effectiveData.baseFontSize ?? 20) : 20
    readonly property real renderedFontSize: Math.max(8, Math.round(baseFontSize * effScaleY))

    readonly property int effectiveFontWeight: effectiveData ? (effectiveData.fontWeight ?? Font.Normal) : Font.Normal
    readonly property bool effectiveFontItalic: effectiveData ? (effectiveData.fontItalic ?? false) : false
    readonly property real effectiveLetterSpacing: effectiveData ? (effectiveData.letterSpacing ?? 3.0) : 3.0

    readonly property color effectiveTextColor: {
        if (!effectiveData) return Theme.text
        if (effectiveData.isCustomColor) {
            return ColorUtils.resolveCustomColor(effectiveData.customHex, effectiveData.customHue, effectiveData.customSat, effectiveData.customVal)
        }
        return ColorUtils.resolveColor(effectiveData.textColorChoice ?? "text")
    }

    readonly property string objTextAlign: effectiveData ? (effectiveData.textAlign ?? "center") : "center"
    readonly property int effectiveHAlign: {
        if (objTextAlign === "left") return Text.AlignLeft
        if (objTextAlign === "right") return Text.AlignRight
        if (objTextAlign === "justify") return Text.AlignJustify
        return Text.AlignHCenter
    }

    readonly property real effectiveOpacity: effectiveData ? (effectiveData.elementOpacity ?? 1.0) : 1.0

    // ── Sombras ──
    readonly property bool objShadowEnabled: effectiveData ? (effectiveData.shadowEnabled ?? false) : false
    readonly property real objShadowOffsetX: effectiveData ? (effectiveData.shadowOffsetX ?? 4.0) : 4.0
    readonly property real objShadowOffsetY: effectiveData ? (effectiveData.shadowOffsetY ?? 6.0) : 6.0
    readonly property real objShadowBlur: effectiveData ? (effectiveData.shadowBlur ?? 0.5) : 0.5
    readonly property color objShadowColor: {
        if (!effectiveData) return "#000000"
        if (effectiveData.isCustomShadowColor) return effectiveData.customShadowHex || "#000000"
        return ColorUtils.resolveColor(effectiveData.shadowColorChoice ?? "black")
    }
    readonly property real objShadowAlpha: effectiveData ? (effectiveData.customShadowAlpha ?? 0.85) : 0.85

    // ── Contenedor Principal con Transformaciones ──
    Item {
        id: visualContainer
        x: Math.round(root.objPosX - root.contentWidth / 2)
        y: Math.round(root.objPosY - root.contentHeight / 2)
        width: root.contentWidth
        height: root.contentHeight
        rotation: root.objRotation
        transformOrigin: Item.Center
        opacity: root.effectiveOpacity

        transform: [
            PerspectiveTransform {
                originX: root.contentWidth / 2
                originY: root.contentHeight / 2
                perspX: root.objPerspX
                perspY: root.objPerspY
                focalDistance: root.objPerspDist
            },
            Translate {
                id: shakeTranslate
                x: 0
            }
        ]

        // Aislar CurveRendering de proyección no afín
        layer.enabled: (root.hasPerspective || root.objShadowEnabled) && root.visible
        layer.smooth: true
        layer.effect: MultiEffect {
            shadowEnabled: root.objShadowEnabled
            shadowHorizontalOffset: root.objShadowOffsetX
            shadowVerticalOffset: root.objShadowOffsetY
            shadowBlur: root.objShadowBlur
            shadowColor: Qt.hsva(root.objShadowColor.hsvHue, root.objShadowColor.hsvSaturation, root.objShadowColor.hsvValue, root.objShadowAlpha)
        }

        // Shake animado al fallar contraseña (deshabilitado a petición del usuario; pendiente hacerlo personalizable)
        Connections {
            target: root.context
            function onShowFailureChanged() {
                // Deshabilitado: no ejecutar animación de temblor al fallar contraseña
                // if (root.context && root.context.showFailure && Theme.animationsEnabled) {
                //     shakeAnim.start()
                // }
            }
        }

        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: shakeTranslate; property: "x"; to: -10; duration: 50; easing.type: Easing.OutQuad }
            NumberAnimation { target: shakeTranslate; property: "x"; to:  10; duration: 50; easing.type: Easing.InOutQuad }
            NumberAnimation { target: shakeTranslate; property: "x"; to:  -8; duration: 50; easing.type: Easing.InOutQuad }
            NumberAnimation { target: shakeTranslate; property: "x"; to:   8; duration: 50; easing.type: Easing.InOutQuad }
            NumberAnimation { target: shakeTranslate; property: "x"; to:  -4; duration: 40; easing.type: Easing.InOutQuad }
            NumberAnimation { target: shakeTranslate; property: "x"; to:   0; duration: 40; easing.type: Easing.InQuad }
        }

        // ── Contenedor con Recorte (Clip a las dimensiones del gizmo) ──
        Item {
            id: contentClipItem
            anchors.fill: parent
            clip: true

            // ── 1. PLACEHOLDER CUANDO ESTÁ VACÍO ──
            Text {
                id: placeholderText
                anchors.fill: parent
                anchors.leftMargin: Math.round(8 * effScaleX)
                anchors.rightMargin: Math.round(8 * effScaleX)
                visible: root.placeholderVisible
                text: {
                    if (root.context && root.context.pendingPowerAction && root.context.pendingPowerAction !== "") {
                        var act = root.context.pendingPowerAction
                        if (act === "shutdown") return "Contraseña para apagar…"
                        if (act === "reboot") return "Contraseña para reiniciar…"
                        if (act === "suspend") return "Contraseña para suspender…"
                        if (act === "logout") return "Contraseña para cerrar sesión…"
                        return "Contraseña…"
                    }
                    return I18n.t("common.auth.password_placeholder")
                }
                color: root.effectiveTextColor
                opacity: 0.45
                font {
                    family: root.fontFamily
                    pixelSize: root.renderedFontSize
                    weight: root.effectiveFontWeight
                    italic: root.effectiveFontItalic
                    letterSpacing: root.effectiveLetterSpacing
                }
                horizontalAlignment: root.effectiveHAlign
                verticalAlignment: Text.AlignVCenter
                renderType: Text.CurveRendering
                elide: Text.ElideRight
            }

            // ── Pool de Arquetipos de Glifos (Offscreen) ──
            // Renderiza exactamente UNA instancia por figura o subgrupo del grupo de contraseña.
            // Los delegados en dotsRow simplemente muestran una textura GPU ligera (ShaderEffectSource)
            // de su arquetipo correspondiente, evitando duplicar decenas de renderizadores en memoria.
            // NOTA TÉCNICA: Se posiciona offscreen (x: -99999, y: -99999) con visible: true en lugar
            // de visible: false. Esto es vital porque en Qt Quick, si un ancestro tiene visible: false,
            // el scene graph omite la pasada de renderizado FBO de items con layer.enabled (usados por
            // las máscaras MultiEffect de MicroShapeRenderer), haciendo que las figuras con máscara
            // se muestren en blanco. Estando en coordenadas fuera de pantalla dentro de contentClipItem,
            // la GPU ejecuta el FBO de la máscara sin ningún impacto visual o de rendimiento.
            Item {
                id: glyphArchetypesContainer
                x: -99999
                y: -99999
                width: root.effectiveGlyphSize * Math.max(1, root.glyphCount)
                height: root.effectiveGlyphSize
                visible: root.isCustomShapesActive && root.glyphCount > 0

                Repeater {
                    id: archetypesRepeater
                    model: root.glyphList

                    delegate: Item {
                        id: archetypeWrap
                        required property var modelData
                        required property int index

                        width: root.effectiveGlyphSize
                        height: root.effectiveGlyphSize
                        x: index * root.effectiveGlyphSize

                        readonly property var archetypeObj: modelData

                        Loader {
                            anchors.fill: parent
                            active: Boolean(archetypeWrap.archetypeObj) && archetypeWrap.archetypeObj.type === "shape"
                            sourceComponent: MicroShapeRenderer {
                                shapeData: archetypeWrap.archetypeObj
                                stateRef: root.stateRef
                                glyphWidth: root.effectiveGlyphSize
                                glyphHeight: root.effectiveGlyphSize
                                fallbackColor: root.effectiveTextColor
                            }
                        }

                        Loader {
                            anchors.fill: parent
                            active: Boolean(archetypeWrap.archetypeObj) && archetypeWrap.archetypeObj.type === "group"
                            sourceComponent: CompositeGlyphRenderer {
                                groupData: archetypeWrap.archetypeObj
                                stateRef: root.stateRef
                                glyphWidth: root.effectiveGlyphSize
                                glyphHeight: root.effectiveGlyphSize
                                fallbackColor: root.effectiveTextColor
                            }
                        }

                        Component.onCompleted: {
                            root.registerArchetype(index, archetypeWrap)
                        }
                        Component.onDestruction: {
                            root.unregisterArchetype(index)
                        }
                    }
                }
            }

            // ── 2. PUNTOS ANIMADOS AL ESCRIBIR LA CONTRASEÑA ──
            Item {
                id: dotsContainer
                anchors.fill: parent
                anchors.leftMargin: Math.round(8 * effScaleX)
                anchors.rightMargin: Math.round(8 * effScaleX)
                visible: !root.placeholderVisible

                Row {
                    id: dotsRow
                    spacing: root.isCustomShapesActive && effectiveData && effectiveData.glyphSpacing !== undefined
                        ? Math.round(effectiveData.glyphSpacing * effScaleX)
                        : Math.max(4, Math.round(root.renderedFontSize * 0.35))
                    anchors.verticalCenter: parent.verticalCenter

                    // Posicionamiento horizontal según textAlign y auto-scroll cuando desborda:
                    x: {
                        var availW = dotsContainer.width
                        var dotsW = dotsRow.implicitWidth
                        if (dotsW <= availW) {
                            if (root.objTextAlign === "left") return 0
                            if (root.objTextAlign === "right") return availW - dotsW
                            return Math.round((availW - dotsW) / 2)
                        } else {
                            // Al desbordar el tamaño del gizmo, mantener visible el extremo de escritura
                            return availW - dotsW
                        }
                    }

                    Behavior on x {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
                    }

                    Repeater {
                        model: root.dotsCount

                        delegate: Item {
                            id: glyphDelegate
                            required property int index

                            readonly property int archeIndex: {
                                if (!root.glyphCount) return 0
                                if (effectiveData && effectiveData.glyphDistribution === "random") {
                                    return Math.floor(Math.abs(Math.sin(index + 1) * 10000)) % root.glyphCount
                                }
                                return index % root.glyphCount
                            }

                            readonly property Item archeItem: {
                                var _ = root.archetypeUpdateCounter
                                return root.archetypeItemMap[archeIndex] ?? null
                            }

                            width: root.effectiveGlyphSize
                            height: root.effectiveGlyphSize
                            scale: 1.0

                            Component.onCompleted: {
                                if (index >= root.prevLength && Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                                    glyphDelegate.scale = 0.0
                                    glyphAnim.start()
                                }
                            }

                            // Regla Global: NumberAnimation en property "scale", NUNCA ScaleAnimator
                            NumberAnimation {
                                id: glyphAnim
                                target: glyphDelegate
                                property: "scale"
                                from: 0.0
                                to: 1.0
                                duration: 220
                                easing.type: Easing.OutBack
                                easing.overshoot: 2.5
                            }

                            // 1. Forma por defecto: círculo simple
                            Rectangle {
                                anchors.fill: parent
                                visible: !root.isCustomShapesActive || !archeItem
                                radius: width / 2
                                color: root.effectiveTextColor
                                antialiasing: true
                                smooth: true
                            }

                            // 2. Glifo vectorial GPU optimizado vía ShaderEffectSource
                            ShaderEffectSource {
                                anchors.fill: parent
                                visible: root.isCustomShapesActive && Boolean(archeItem)
                                sourceItem: archeItem
                                live: true
                                hideSource: true
                                smooth: true
                            }
                        }
                    }
                }
            }
        }

        // ── Indicador visual de modo prueba activo en el editor ──
        Rectangle {
            anchors.fill: parent
            radius: 8
            color: "transparent"
            border.color: Theme.accent
            border.width: 1.5
            opacity: (root.isEditMode && root.stateRef && root.stateRef.passwordTestingActive) ? 0.85 : 0.0
            visible: opacity > 0

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150 }
            }
        }

        // ── Interacción en Lockscreen Normal y Test de Modo Editor ──
        MouseArea {
            anchors.fill: parent
            enabled: !root.isEditMode || (root.stateRef && root.stateRef.selectedObjectId === (root.objectData ? root.objectData.id : ""))
            cursorShape: Qt.IBeamCursor
            onClicked: {
                if (!root.isEditMode) {
                    root.inputClicked()
                } else if (root.stateRef) {
                    root.stateRef.passwordTestingActive = true
                }
            }
        }
    }
}
