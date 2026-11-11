import QtQuick
import CripertoShell 1.0

Item {
    id: propValue

    property string propName: ""
    property real baseValue: 0.0
    property string expression: ""
    property bool isHovered: false
    property bool isPressed: false
    property var player: undefined
    property string scopeId: "@"
    property string objId: ""
    property var motionConfig: null
    property var tapSource: parent

    readonly property bool hasActiveExpression: Boolean(expression && expression.trim() !== "")
    readonly property bool hasExpression: hasActiveExpression
    readonly property real value: (hasActiveExpression && driverLoader.item) ? driverLoader.item.value : baseValue
    readonly property bool isAnimating: Boolean(hasActiveExpression && driverLoader.item && driverLoader.item.isAnimating)

    signal driverTapRequested()

    function replayOnce() {
        if (driverLoader.item) driverLoader.item.replayOnce()
    }

    Loader {
        id: driverLoader
        active: propValue.hasActiveExpression
        sourceComponent: LockPropertyDriverImpl {
            propName: propValue.propName
            baseValue: propValue.baseValue
            expression: propValue.expression
            isHovered: propValue.isHovered
            isPressed: propValue.isPressed
            player: propValue.player
            scopeId: propValue.scopeId
            objId: propValue.objId
            motionConfig: propValue.motionConfig
            hostItem: propValue.parent
            tapSource: propValue.tapSource || propValue.parent
        }
    }
}
