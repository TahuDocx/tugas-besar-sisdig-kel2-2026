import QtQuick
import QtQuick.Controls

// Styled push button supporting primary, secondary, danger and ghost variants.
Button {
    id: control

    property string variant: "secondary"   // "primary" | "secondary" | "danger" | "ghost"
    property bool compact: false

    implicitHeight: compact ? Theme.controlHeightCompact : Theme.controlHeight
    implicitWidth: Math.max(compact ? 58 : 76, contentItem.implicitWidth + leftPadding + rightPadding)
    leftPadding: compact ? 10 : 14
    rightPadding: compact ? 10 : 14
    topPadding: 0
    bottomPadding: 0

    font.family: Theme.fontSans
    font.pixelSize: compact ? Theme.sizeSm : Theme.sizeMd
    font.weight: variant === "primary" ? Font.DemiBold : Font.Medium

    // Returns the background fill for the current variant and interaction state.
    function bgColor() {
        if (!enabled) {
            if (variant === "ghost")
                return "transparent"
            return Theme.insetBg
        }
        if (variant === "primary") {
            if (down)
                return Theme.accentPressed
            if (hovered)
                return Theme.accentHover
            return Theme.accent
        }
        if (variant === "danger") {
            if (down)
                return "#3B1B22"
            if (hovered)
                return "#351920"
            return Theme.dangerBg
        }
        if (variant === "ghost") {
            if (down)
                return Theme.surfacePressed
            if (hovered)
                return Theme.surfaceRaised
            return "transparent"
        }
        if (down)
            return Theme.surfacePressed
        if (hovered)
            return Theme.surfaceHover
        return Theme.surfaceRaised
    }

    // Returns the border color for the current variant and interaction state.
    function borderColor() {
        if (visualFocus)
            return Theme.accent
        if (!enabled)
            return variant === "ghost" ? "transparent" : Theme.borderSubtle
        if (variant === "primary")
            return "transparent"
        if (variant === "danger")
            return hovered ? Theme.danger : Theme.dangerBorder
        if (variant === "ghost")
            return hovered ? Theme.border : "transparent"
        return hovered ? Theme.borderStrong : Theme.border
    }

    // Returns the label color for the current variant and enabled state.
    function fgColor() {
        if (!enabled)
            return Theme.textDisabled
        if (variant === "primary")
            return Theme.textOnAccent
        if (variant === "danger")
            return Theme.danger
        if (variant === "ghost")
            return hovered ? Theme.textPrimary : Theme.textSecondary
        return Theme.textPrimary
    }

    contentItem: Text {
        text: control.text
        font: control.font
        color: control.fgColor()
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight

        Behavior on color { ColorAnimation { duration: 120 } }
    }

    background: Rectangle {
        radius: Theme.radiusSm
        color: control.bgColor()
        border.width: 1
        border.color: control.borderColor()

        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }
    }

    HoverHandler {
        cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }
}
