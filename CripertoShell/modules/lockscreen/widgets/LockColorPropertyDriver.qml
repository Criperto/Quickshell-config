import QtQuick
import CripertoShell 1.0

Item {
    id: driver

    property string propName: ""
    property color baseColor: "#ffffff"
    property string expression: ""
    property bool isHovered: false
    property bool isPressed: false
    property var player: (parent && parent.player !== undefined) ? parent.player : undefined
    property string scopeId: (parent && parent.scopeId !== undefined) ? parent.scopeId : "@"
    property string objId: (parent && parent.stableObjId !== undefined && parent.stableObjId !== "")
        ? parent.stableObjId
        : ((parent && parent.effectiveData && parent.effectiveData.id) ? parent.effectiveData.id : "")
    property var tapSource: parent
    property string screenName: (parent && parent.screenName !== undefined) ? parent.screenName : ""
    property real screenW: (parent && parent.screenWidth !== undefined) ? parent.screenWidth : 0
    property real screenH: (parent && parent.screenHeight !== undefined) ? parent.screenHeight : 0
    property bool isFocusedScreen: (parent && parent.isFocusedScreen !== undefined) ? parent.isFocusedScreen : true

    readonly property bool hasActiveExpression: Boolean(expression && expression.trim() !== "")
    readonly property bool hasExpression: hasActiveExpression
    readonly property color value: (hasActiveExpression && !LockEnv.gamemodeActive && driverLoader.item) ? driverLoader.item.value : baseColor

    function replayOnce() {
        if (driverLoader.item) driverLoader.item.replayOnce()
    }

    Loader {
        id: driverLoader
        active: driver.hasActiveExpression && !LockEnv.gamemodeActive
        sourceComponent: LockColorPropertyDriverImpl {
            propName: driver.propName
            baseColor: driver.baseColor
            expression: driver.expression
            isHovered: driver.isHovered
            isPressed: driver.isPressed
            player: driver.player
            scopeId: driver.scopeId
            objId: driver.objId
            tapSource: driver.tapSource || driver.parent
            screenName: driver.screenName
            screenW: driver.screenW
            screenH: driver.screenH
            isFocusedScreen: driver.isFocusedScreen
        }
    }
}
