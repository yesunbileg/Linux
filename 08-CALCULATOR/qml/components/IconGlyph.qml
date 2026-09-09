import QtQuick

Item {
    id: root
    property string name: "menu"
    property color color: "#f4f4f4"
    property real strokeWidth: 1.7

    Canvas {
        id: canvas
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.strokeStyle = root.color
            ctx.fillStyle = root.color
            ctx.lineWidth = root.strokeWidth
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            const w = width
            const h = height
            if (root.name === "menu") {
                for (let i = 0; i < 3; ++i) {
                    ctx.beginPath(); ctx.moveTo(w * 0.18, h * (0.28 + i * 0.22)); ctx.lineTo(w * 0.82, h * (0.28 + i * 0.22)); ctx.stroke()
                }
            } else if (root.name === "close") {
                ctx.beginPath(); ctx.moveTo(w * 0.25, h * 0.25); ctx.lineTo(w * 0.75, h * 0.75); ctx.moveTo(w * 0.75, h * 0.25); ctx.lineTo(w * 0.25, h * 0.75); ctx.stroke()
            } else if (root.name === "minimize") {
                ctx.beginPath(); ctx.moveTo(w * 0.2, h * 0.65); ctx.lineTo(w * 0.8, h * 0.65); ctx.stroke()
            } else if (root.name === "maximize") {
                ctx.strokeRect(w * 0.23, h * 0.23, w * 0.54, h * 0.54)
            } else if (root.name === "restore") {
                ctx.strokeRect(w * 0.30, h * 0.20, w * 0.48, h * 0.48)
                ctx.strokeRect(w * 0.20, h * 0.31, w * 0.48, h * 0.48)
            } else if (root.name === "backspace") {
                ctx.beginPath(); ctx.moveTo(w * 0.08, h * 0.5); ctx.lineTo(w * 0.30, h * 0.20); ctx.lineTo(w * 0.84, h * 0.20); ctx.lineTo(w * 0.84, h * 0.80); ctx.lineTo(w * 0.30, h * 0.80); ctx.closePath(); ctx.stroke()
                ctx.beginPath(); ctx.moveTo(w * 0.42, h * 0.38); ctx.lineTo(w * 0.66, h * 0.62); ctx.moveTo(w * 0.66, h * 0.38); ctx.lineTo(w * 0.42, h * 0.62); ctx.stroke()
            } else if (root.name === "chevron") {
                ctx.beginPath(); ctx.moveTo(w * 0.25, h * 0.40); ctx.lineTo(w * 0.50, h * 0.65); ctx.lineTo(w * 0.75, h * 0.40); ctx.stroke()
            } else if (root.name === "history") {
                ctx.beginPath(); ctx.arc(w * 0.52, h * 0.50, w * 0.30, -Math.PI * 0.75, Math.PI * 1.25); ctx.stroke()
                ctx.beginPath(); ctx.moveTo(w * 0.52, h * 0.30); ctx.lineTo(w * 0.52, h * 0.50); ctx.lineTo(w * 0.66, h * 0.58); ctx.stroke()
            } else if (root.name === "back") {
                ctx.beginPath(); ctx.moveTo(w * 0.78, h * 0.50); ctx.lineTo(w * 0.22, h * 0.50); ctx.moveTo(w * 0.22, h * 0.50); ctx.lineTo(w * 0.46, h * 0.25); ctx.moveTo(w * 0.22, h * 0.50); ctx.lineTo(w * 0.46, h * 0.75); ctx.stroke()
            } else if (root.name === "refresh") {
                ctx.beginPath(); ctx.arc(w * 0.50, h * 0.50, w * 0.30, -Math.PI * 0.85, Math.PI * 0.85); ctx.stroke()
                ctx.beginPath(); ctx.moveTo(w * 0.73, h * 0.19); ctx.lineTo(w * 0.78, h * 0.43); ctx.lineTo(w * 0.55, h * 0.36); ctx.stroke()
            } else if (root.name === "swap") {
                ctx.beginPath(); ctx.moveTo(w * 0.18, h * 0.35); ctx.lineTo(w * 0.80, h * 0.35); ctx.moveTo(w * 0.80, h * 0.35); ctx.lineTo(w * 0.62, h * 0.18); ctx.moveTo(w * 0.80, h * 0.35); ctx.lineTo(w * 0.62, h * 0.52); ctx.stroke()
                ctx.beginPath(); ctx.moveTo(w * 0.82, h * 0.65); ctx.lineTo(w * 0.20, h * 0.65); ctx.moveTo(w * 0.20, h * 0.65); ctx.lineTo(w * 0.38, h * 0.48); ctx.moveTo(w * 0.20, h * 0.65); ctx.lineTo(w * 0.38, h * 0.82); ctx.stroke()
            } else if (root.name === "copy") {
                ctx.strokeRect(w * 0.30, h * 0.28, w * 0.52, h * 0.56)
                ctx.strokeRect(w * 0.18, h * 0.16, w * 0.52, h * 0.56)
            }
        }
    }

    onNameChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()
}
