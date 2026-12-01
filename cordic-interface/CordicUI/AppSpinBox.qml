import QtQuick
import QtQuick.Controls

// Styled integer SpinBox matching CordicUI control height and dark slate palette.
SpinBox {
    id: control

    implicitHeight: Theme.controlHeight
    implicitWidth: 102
    editable: true

    font.family: Theme.fontMono
    font.pixelSize: Theme.sizeMd

    contentItem: TextInput {
        z: 2
        text: control.textFromValue(control.value, control.locale)
        font: control.font
        color: control.enabled ? Theme.textPrimary : Theme.textDisabled
        selectionColor: Theme.accentBg
        selectedTextColor: Theme.textPrimary
        horizontalAlignment: Qt.AlignHCenter
        verticalAlignment: Qt.AlignVCenter
        readOnly: !control.editable
        validator: control.validator
        inputMethodHints: Qt.ImhFormattedNumbersOnly
        selectByMouse: true
    }

    down.indicator: Rectangle {
        x: 1
        y: 1
        width: 26
        height: control.height - 2
        radius: Theme.radiusSm - 1
        color: {
            if (!control.enabled)
                return "transparent"
            if (control.down.pressed)
                return Theme.surfacePressed
            if (control.down.hovered)
                return Theme.surfaceHover
            return Theme.surfaceRaised
        }

        Text {
            anchors.centerIn: parent
            text: "−"
            font.family: Theme.fontSans
            font.pixelSize: 14
            font.weight: Font.Medium
            color: control.enabled && control.value > control.from
                   ? Theme.textPrimary : Theme.textDisabled
        }

        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 1
            color: control.enabled ? Theme.border : Theme.borderSubtle
        }
    }

    up.indicator: Rectangle {
        x: control.width - width - 1
        y: 1
        width: 26
        height: control.height - 2
        radius: Theme.radiusSm - 1
        color: {
            if (!control.enabled)
                return "transparent"
            if (control.up.pressed)
                return Theme.surfacePressed
            if (control.up.hovered)
                return Theme.surfaceHover
            return Theme.surfaceRaised
        }

        Text {
            anchors.centerIn: parent
            text: "+"
            font.family: Theme.fontSans
            font.pixelSize: 14
            font.weight: Font.Medium
            color: control.enabled && control.value < control.to
                   ? Theme.textPrimary : Theme.textDisabled
        }

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 1
            color: control.enabled ? Theme.border : Theme.borderSubtle
        }
    }

    background: Rectangle {
        radius: Theme.radiusSm
        color: control.enabled ? Theme.insetBg : Theme.bg
        border.width: 1
        border.color: {
            if (!control.enabled)
                return Theme.borderSubtle
            if (control.activeFocus)
                return Theme.accent
            if (control.hovered)
                return Theme.borderStrong
            return Theme.border
        }

        Behavior on border.color { ColorAnimation { duration: 120 } }
    }
}
