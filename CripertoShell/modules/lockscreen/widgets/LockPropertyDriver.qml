import QtQuick
import CripertoShell 1.0

Item {
    id: driver

    property string propName: ""
    property real baseValue: 0.0
    property string expression: ""
    property bool isHovered: false
    property bool isPressed: false
    property var player: (parent && parent.player !== undefined) ? parent.player : undefined
    property string scopeId: (parent && parent.scopeId !== undefined) ? parent.scopeId : "@"
    property string objId: (parent && parent.effectiveData && parent.effectiveData.id) ? parent.effectiveData.id : ""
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
        active: driver.hasActiveExpression
        sourceComponent: LockPropertyDriverImpl {
            propName: driver.propName
            baseValue: driver.baseValue
            expression: driver.expression
            isHovered: driver.isHovered
            isPressed: driver.isPressed
            player: driver.player
            scopeId: driver.scopeId
            objId: driver.objId
            motionConfig: driver.motionConfig
            hostItem: driver.parent
            tapSource: driver.tapSource || driver.parent
        }
    }
}
