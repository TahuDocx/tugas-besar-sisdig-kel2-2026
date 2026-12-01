import QtQuick
import QtQuick.Controls

// Styled dropdown selector with dark popup list and empty-model placeholder.
ComboBox {
    id: control

    property string emptyText: "None"
    property bool monospace: false

    implicitHeight: Theme.controlHeight
    leftPadding: 10
    rightPadding: 28
    topPadding: 0
    bottomPadding: 0

    font.family: monospace ? Theme.fontMono : Theme.fontSans
    font.pixelSize: Theme.sizeMd

    contentItem: Text {
        text: control.count > 0 ? control.displayText : control.emptyText
        font: control.font
        color: {
            if (!control.enabled)
                return Theme.textDisabled
            return control.count > 0 ? Theme.textPrimary : Theme.textMuted
        }
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    indicator: Canvas {
        id: chevron
        x: control.width - width - 10
        y: (control.height - height) / 2
        width: 10
        height: 6
        contextType: "2d"

        Connections {
            target: control
            function onEnabledChanged() { chevron.requestPaint() }
            function onHoveredChanged() { chevron.requestPaint() }
            function onDownChanged() { chevron.requestPaint() }
        }

        onPaint: {
            let ctx = getContext("2d")
            ctx.reset()
            ctx.strokeStyle = !control.enabled ? Theme.textDisabled
                            : (control.hovered || control.down ? Theme.textPrimary : Theme.textSecondary)
            ctx.lineWidth = 1.6
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            ctx.beginPath()
            ctx.moveTo(1.5, 1.5)
            ctx.lineTo(width / 2, height - 1.5)
            ctx.lineTo(width - 1.5, 1.5)
            ctx.stroke()
        }
    }

    background: Rectangle {
        radius: Theme.radiusSm
        color: {
            if (!control.enabled)
                return Theme.insetBg
            if (control.down)
                return Theme.surfacePressed
            if (control.hovered)
                return Theme.surfaceHover
            return Theme.surfaceRaised
        }
        border.width: 1
        border.color: {
            if (!control.enabled)
                return Theme.borderSubtle
            if (control.activeFocus || control.popup.visible)
                return Theme.accent
            if (control.hovered)
                return Theme.borderStrong
            return Theme.border
        }

        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }
    }

    delegate: ItemDelegate {
        id: itemDelegate
        width: ListView.view ? ListView.view.width : control.width
        height: 30
        highlighted: control.highlightedIndex === index

        contentItem: Text {
            text: modelData
            font.family: control.monospace ? Theme.fontMono : Theme.fontSans
            font.pixelSize: Theme.sizeMd
            font.weight: control.currentIndex === index ? Font.DemiBold : Font.Normal
            color: control.currentIndex === index ? Theme.accent : Theme.textPrimary
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        background: Rectangle {
            radius: 4
            color: itemDelegate.highlighted || itemDelegate.hovered ? Theme.surfaceHover : "transparent"
        }
    }

    popup: Popup {
        y: control.height + 4
        width: control.width
        implicitHeight: Math.min(240, contentItem.implicitHeight + 8)
        padding: 4

        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: control.popup.visible ? control.delegateModel : null
            currentIndex: control.highlightedIndex
            spacing: 2
            ScrollIndicator.vertical: ScrollIndicator {}
        }

        background: Rectangle {
            radius: Theme.radiusSm
            color: Theme.popupBg
            border.width: 1
            border.color: Theme.borderStrong
        }
    }

    HoverHandler {
        cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }
}
