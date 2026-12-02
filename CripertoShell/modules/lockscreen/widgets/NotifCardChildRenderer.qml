import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell.Widgets
import CripertoShell 1.0
import ".."
import "."

Item {
    id: cell

    required property var childData
    required property var notifItem
    required property var stateRef
    required property real tplCenterX
    required property real tplCenterY
    required property real cardW
    required property real cardH
    required property real cardScale
    required property bool isEditMode
    required property string dismissMode
    required property bool allowDismissNow
    required property string scopeId

    signal dismissRequested(var notifId)

    // Lectura reactiva si el usuario edita el objeto molde seleccionado en el Inspector
    readonly property bool isSel: Boolean(isEditMode && stateRef && childData && stateRef.selectedObjectId === childData.id)
    function numProp(key, defVal) {
        if (isSel && stateRef && stateRef[key] !== undefined) return Number(stateRef[key])
        return (childData && childData[key] !== undefined && childData[key] !== null) ? Number(childData[key]) : defVal
    }
    function strProp(key, defVal) {
        if (isSel && stateRef && stateRef[key] !== undefined) return String(stateRef[key])
        return (childData && childData[key] !== undefined && childData[key] !== null) ? String(childData[key]) : defVal
    }
    function boolProp(key, defVal) {
        if (isSel && stateRef && stateRef[key] !== undefined) return Boolean(stateRef[key])
        return (childData && childData[key] !== undefined && childData[key] !== null) ? Boolean(childData[key]) : defVal
    }

    readonly property string cType: childData ? String(childData.type || "shape") : "shape"
    readonly property bool baseVisible: boolProp("visible", true)

    readonly property bool hasAppIcon: Boolean(notifItem && notifItem.appIcon && notifItem.appIcon !== "")
    readonly property bool hasNotifImg: Boolean(notifItem && notifItem.imgSrc && notifItem.imgSrc !== "" && !(String(notifItem.imgSrc).startsWith("image://qsimage/") && typeof NotificationStore !== "undefined" && NotificationStore.isSecondaryProcess))
    readonly property bool canDismissButton: Boolean(
        (isEditMode ? (dismissMode === "button" || dismissMode === "both") : (allowDismissNow && (dismissMode === "button" || dismissMode === "both")))
    )

    readonly property bool condVisible: {
        var vc = strProp("visibleCondition", "").trim()
        if (vc === "") return true
        if (vc === "canDismissNotif") return cell.canDismissButton
        var _rev = LockExpressionEngine.contextRevision
        var ctx = {
            canDismissNotif: cell.canDismissButton ? 1 : 0,
            hasNotifImage: cell.hasNotifImg ? 1 : 0,
            hasNotifAppIcon: cell.hasAppIcon ? 1 : 0,
            notifUrgency: notifItem ? (Number(notifItem.urgency) || 1) : 1,
            notifIndex: notifItem ? (Number(notifItem.index) || 0) : 0
        }
        return LockExpressionEngine.evalCondition(vc, ctx)
    }

    readonly property bool hideEmptyIcon: cType === "notif_icon" && boolProp("hideWhenEmpty", strProp("notifImageRole", "appIcon") === "image")
    readonly property bool hasResolvedIconSrc: {
        if (cType !== "notif_icon") return true
        var role = strProp("notifImageRole", "appIcon")
        if (role === "image") return cell.hasNotifImg
        return cell.hasAppIcon || !cell.hideEmptyIcon
    }

    readonly property real effScaleX: Math.max(0.05, numProp("scaleX", 1.0) * numProp("uniformScale", 1.0))
    readonly property real effScaleY: Math.max(0.05, numProp("scaleY", 1.0) * numProp("uniformScale", 1.0))
    readonly property real cw: Math.max(4, numProp("baseWidth", cType === "custom_text" ? 200 : (cType === "notif_icon" ? 40 : 300)) * effScaleX * cardScale)
    readonly property real ch: Math.max(4, numProp("baseHeight", cType === "custom_text" ? 24 : (cType === "notif_icon" ? 40 : 80)) * effScaleY * cardScale)
    readonly property real offX: (numProp("groupOffsetX", 0) - tplCenterX) * cardScale
    readonly property real offY: (numProp("groupOffsetY", 0) - tplCenterY) * cardScale

    x: Math.round(cardW * 0.5 + offX - cw * 0.5)
    y: Math.round(cardH * 0.5 + offY - ch * 0.5)
    width: cw
    height: ch
    rotation: numProp("rotation", 0)
    opacity: numProp("elementOpacity", 1.0)
    visible: baseVisible && condVisible && (cType !== "notif_icon" || hasResolvedIconSrc) && opacity > 0.001

    readonly property color resolvedMainCol: {
        if (boolProp("isCustomColor", false)) {
            var baseCust = ColorUtils.resolveCustomColor(
                strProp("customHex", "#ffffff"),
                (childData && childData.customHue !== undefined) ? Number(childData.customHue) : undefined,
                (childData && childData.customSat !== undefined) ? Number(childData.customSat) : undefined,
                (childData && childData.customVal !== undefined) ? Number(childData.customVal) : undefined
            )
            return cType === "shape" ? ColorUtils.withAlpha(baseCust, numProp("fillAlpha", 1.0)) : baseCust
        }
        return ColorUtils.resolveColorWithAlpha(
            strProp("textColorChoice", cType === "shape" ? "surface" : "text"),
            cType === "shape" ? numProp("fillAlpha", 1.0) : 1.0
        )
    }

    readonly property color resolvedStrokeCol: {
        if (!boolProp("strokeEnabled", false)) return "transparent"
        if (boolProp("isCustomStrokeColor", false)) {
            return Qt.hsva(numProp("customStrokeHue", 0), numProp("customStrokeSat", 0), numProp("customStrokeVal", 1), 1.0)
        }
        return ColorUtils.resolveColor(strProp("strokeColorChoice", "accent"))
    }
    readonly property real effRadius: Math.min(Math.min(width, height) * 0.5, Math.max(0, numProp("radiusUniform", 14) * Math.min(effScaleX, effScaleY) * cardScale))

    // 1. Renderizado de Shape
    Rectangle {
        anchors.fill: parent
        visible: cell.cType === "shape" && cell.strProp("shapeType", "rectangle") === "rectangle"
        radius: cell.effRadius
        color: cell.resolvedMainCol
        border.color: cell.resolvedStrokeCol
        border.width: cell.boolProp("strokeEnabled", false) ? Math.max(1, cell.numProp("strokeWidth", 1.5) * cell.cardScale) : 0
    }

    Shape {
        anchors.fill: parent
        visible: cell.cType === "shape" && cell.strProp("shapeType", "rectangle") !== "rectangle"
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: cell.resolvedMainCol
            strokeColor: cell.resolvedStrokeCol
            strokeWidth: cell.boolProp("strokeEnabled", false) ? Math.max(1, cell.numProp("strokeWidth", 1.5) * cell.cardScale) : 0
            PathSvg {
                path: (cell.cType === "shape" && cell.strProp("shapeType", "rectangle") !== "rectangle")
                    ? ShapeGeometryUtils.getVectorShapeSvg(
                        cell.strProp("shapeType", "circle"),
                        cell.width,
                        cell.height,
                        cell.numProp("circleStart", 0),
                        cell.numProp("circleSweep", 360),
                        cell.numProp("circleRatio", 0),
                        Math.round(cell.numProp("starPoints", 5)),
                        cell.numProp("starRatio", 0.382),
                        cell.numProp("starRadius", 0) * Math.min(cell.effScaleX, cell.effScaleY) * cell.cardScale,
                        Math.round(cell.numProp("polygonSides", 3)),
                        cell.numProp("polygonRadius", 0) * Math.min(cell.effScaleX, cell.effScaleY) * cell.cardScale,
                        cell.boolProp("strokeEnabled", false) ? cell.numProp("strokeWidth", 1.5) * cell.cardScale : 0
                    )
                    : ""
            }
        }
    }

    // 2. Renderizado de Texto ({notif.title}, {notif.content}, {notif.app}, {notif.time})
    readonly property string formattedText: {
        if (cell.cType !== "custom_text" && cell.cType !== "date" && cell.cType !== "auth_feedback") return ""
        var raw = cell.strProp("customContent", "")
        var ni = cell.notifItem || ({})
        var evaluated = LockExpressionEngine.interpolateTextExpressions(raw, {
            notifUrgency: Number(ni.urgency) || 1,
            notifIndex: Number(ni.index) || 0,
            hasNotifImage: cell.hasNotifImg ? 1 : 0,
            hasNotifAppIcon: cell.hasAppIcon ? 1 : 0
        }, null)
        evaluated = LockExpressionEngine.interpolateMacros(evaluated, null)

        var titleTxt = String(ni.title || "")
        var bodyTxt = String(ni.content || "")
        var appTxt = String(ni.appName || "")
        var timeTxt = String(ni.timestamp || "")
        var idxTxt = String((Number(ni.index) || 0) + 1)
        var urgTxt = String(ni.urgency !== undefined ? ni.urgency : 1)
        var tokMap = {
            "notif.title": titleTxt, "title": titleTxt,
            "notif.content": bodyTxt, "notif.body": bodyTxt, "content": bodyTxt,
            "notif.appName": appTxt, "notif.app": appTxt, "app": appTxt,
            "notif.time": timeTxt, "time": timeTxt,
            "notif.index": idxTxt,
            "notif.urgency": urgTxt
        }
        return evaluated.replace(/\{([^}]+)\}/g, function(full, key) {
            return Object.prototype.hasOwnProperty.call(tokMap, key) ? tokMap[key] : full
        })
    }

    readonly property string resolvedFontFamily: {
        if (cell.boolProp("useSystemFont", false) && cell.strProp("customFontFamily", "") !== "") {
            return cell.strProp("customFontFamily", Theme.fontFamily)
        }
        var fc = Math.round(cell.numProp("fontChoice", 0))
        if (fc === 0) return Theme.fontFamilyDisplay || Theme.fontFamily
        if (fc === 2) return Theme.fontFamilyRounded || Theme.fontFamily
        if (fc === 3) return "monospace"
        return Theme.fontFamily
    }

    readonly property int resolvedHAlign: {
        var ta = cell.strProp("textAlign", "left")
        if (ta === "center") return Text.AlignHCenter
        if (ta === "right") return Text.AlignRight
        return Text.AlignLeft
    }

    Text {
        anchors.fill: parent
        visible: cell.cType === "custom_text" || cell.cType === "date" || cell.cType === "auth_feedback"
        text: cell.formattedText
        color: cell.resolvedMainCol
        horizontalAlignment: cell.resolvedHAlign
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.Wrap
        maximumLineCount: Math.max(1, Math.floor(cell.height / Math.max(5, font.pixelSize * 1.15)))
        elide: Text.ElideRight
        font {
            family: cell.resolvedFontFamily
            pixelSize: Math.max(4, Math.round(cell.numProp("baseFontSize", 13) * cell.effScaleY * cell.cardScale))
            weight: Math.round(cell.numProp("fontWeight", Font.Normal))
            italic: cell.boolProp("fontItalic", false)
            letterSpacing: cell.numProp("letterSpacing", 0)
        }
    }

    // 3. Renderizado de notif_icon (appIcon o image)
    readonly property string notifImgRole: cell.strProp("notifImageRole", "appIcon")
    readonly property string resolvedIconUrl: {
        if (cell.cType !== "notif_icon" || !cell.notifItem) return ""
        if (cell.notifImgRole === "image") {
            var s = String(cell.notifItem.imgSrc || "")
            if (s === "") return ""
            if (s.startsWith("image://qsimage/") && typeof NotificationStore !== "undefined" && NotificationStore.isSecondaryProcess) {
                return ""
            }
            return s.startsWith("/") ? ("file://" + s) : s
        }
        var ic = String(cell.notifItem.appIcon || "")
        if (ic !== "" && typeof NotificationStore !== "undefined" && NotificationStore.resolveIconUrl) {
            return String(NotificationStore.resolveIconUrl(ic) || "")
        }
        return ""
    }

    ClippingRectangle {
        anchors.fill: parent
        visible: cell.cType === "notif_icon"
        radius: cell.effRadius
        color: (cell.notifImgRole === "image" && cell.resolvedIconUrl !== "") ? "transparent" : cell.resolvedMainCol

        Image {
            anchors.fill: parent
            anchors.margins: cell.notifImgRole === "image" ? 0 : Math.max(2, Math.round(cell.height * 0.14))
            visible: cell.resolvedIconUrl !== ""
            source: cell.resolvedIconUrl
            sourceSize: Qt.size(128, 128)
            fillMode: cell.notifImgRole === "image" ? Image.PreserveAspectCrop : Image.PreserveAspectFit
            asynchronous: true
            cache: false
            smooth: true
        }

        CrispSvgIcon {
            readonly property real pad: Math.max(2, Math.round(Math.min(cell.width, cell.height) * 0.24))
            anchors.centerIn: parent
            width: Math.max(6, cell.width - pad * 2)
            height: Math.max(6, cell.height - pad * 2)
            visible: cell.resolvedIconUrl === "" && (cell.notifImgRole === "appIcon" || cell.isEditMode)
            source: Theme.iconsPath + (cell.notifImgRole === "image" ? "image.svg" : "notifications.svg")
            colorizationColor: Theme.accent
            colorizeEnabled: true
        }

        Rectangle {
            anchors.fill: parent
            radius: cell.effRadius
            color: "transparent"
            border.color: cell.resolvedStrokeCol
            border.width: cell.boolProp("strokeEnabled", false) ? Math.max(1, cell.numProp("strokeWidth", 1.5) * cell.cardScale) : 0
        }
    }

    // 4. Acciones configuradas en el elemento plantilla (ej: botones notif("dismiss"))
    readonly property string tapActionStr: (cell.childData && cell.childData.actions && cell.childData.actions.onTap)
        ? String(cell.childData.actions.onTap) : ""

    MouseArea {
        anchors.fill: parent
        enabled: !cell.isEditMode && cell.tapActionStr !== ""
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: mouse => {
            mouse.accepted = true
            var act = cell.tapActionStr
            if (/\bnotif\s*\(\s*["']dismiss["']\s*\)/i.test(act) && cell.notifItem) {
                if (cell.allowDismissNow) {
                    cell.dismissRequested(cell.notifItem.notifId)
                }
                return
            }
            LockActions.run(act, {
                elementId: cell.childData ? (cell.childData.id || "") : "",
                scopeId: cell.scopeId || "@",
                eventName: "onTap",
                notifId: cell.notifItem ? cell.notifItem.notifId : undefined,
                depth: 0
            })
        }
    }
}
