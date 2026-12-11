import QtQuick 2.15

Canvas {
    implicitWidth: 42
    implicitHeight: 34
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        ctx.scale(width / 48, height / 36)
        ctx.lineWidth = 3
        ctx.lineCap = "round"
        ctx.save()
        ctx.translate(17, 18)
        ctx.rotate(-0.65)
        ctx.beginPath()
        ctx.ellipse(-16, -8, 32, 16)
        ctx.strokeStyle = "#ffda25"
        ctx.stroke()
        ctx.restore()
        ctx.beginPath()
        ctx.moveTo(24, 21)
        ctx.lineTo(30, 21)
        ctx.lineTo(34, 15)
        ctx.lineTo(38, 27)
        ctx.lineTo(42, 21)
        ctx.lineTo(47, 21)
        ctx.strokeStyle = "#159bff"
        ctx.stroke()
    }
}
