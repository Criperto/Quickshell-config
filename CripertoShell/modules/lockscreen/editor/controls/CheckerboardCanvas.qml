import QtQuick

Canvas {
    id: root

    property int cellSize: 10
    property color lightColor: "#18181e"
    property color darkColor: "#22222a"
    property bool clearBeforePaint: false

    onPaint: {
        var ctx = getContext("2d")
        if (root.clearBeforePaint) {
            ctx.clearRect(0, 0, width, height)
        }
        var sz = Math.max(1, root.cellSize)
        for (var y = 0; y < height; y += sz) {
            for (var x = 0; x < width; x += sz) {
                ctx.fillStyle = ((Math.floor(x / sz) + Math.floor(y / sz)) % 2 === 0)
                    ? root.lightColor
                    : root.darkColor
                ctx.fillRect(x, y, sz, sz)
            }
        }
    }

    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onCellSizeChanged: requestPaint()
    onLightColorChanged: requestPaint()
    onDarkColorChanged: requestPaint()
}
