import QtQuick
import QtQuick.Controls

// Styled CheckBox with crisp check mark and high-contrast label on dark surfaces.
CheckBox {
    id: control

    implicitHeight: Theme.controlHeight
    spacing: 8
    leftPadding: 2
    rightPadding: 4
    topPadding: 0
    bottomPadding: 0

    font.family: Theme.fontSans
    font.pixelSize: Theme.sizeMd
    font.weight: Font.Medium

    indicator: Rectangle {
        implicitWidth: 16
        implicitHeight: 16
        x: control.leftPadding
        y: (control.height - height) / 2
        radius: 4
        color: {
            if (!control.enabled)
                return Theme.insetBg
            if (control.checked)
                return control.hovered ? Theme.accentHover : Theme.accent
            return control.hovered ? Theme.surfaceHover : Theme.insetBg
        }
        border.width: 1
        border.color: {
            if (control.visualFocus)
                return Theme.accent
            if (!control.enabled)
                return Theme.borderSubtle
            if (control.checked)
                return "transparent"
            return control.hovered ? Theme.borderStrong : Theme.border
        }

        Canvas {
            id: checkCanvas
            anchors.fill: parent
            visible: control.checked
            onVisibleChanged: if (visible) requestPaint()
            onPaint: {
                let ctx = getContext("2d")
                ctx.reset()
                ctx.strokeStyle = Theme.textOnAccent
                ctx.lineWidth = 2
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.beginPath()
                ctx.moveTo(3.5, 8.2)
                ctx.lineTo(6.6, 11.4)
                ctx.lineTo(12.4, 4.8)
                ctx.stroke()
            }
        }

        Behavior on color { ColorAnimation { duration: 120 } }
    }

    contentItem: Text {
        text: control.text
        font: control.font
        color: control.enabled ? Theme.textPrimary : Theme.textDisabled
        verticalAlignment: Text.AlignVCenter
        leftPadding: control.indicator.width + control.spacing
    }

    HoverHandler {
        cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }
}
