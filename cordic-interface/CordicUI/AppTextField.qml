import QtQuick
import QtQuick.Controls

// Styled single-line input with optional leading prefix label and invalid state.
TextField {
    id: control

    property bool invalid: false
    property bool monospace: false
    property string prefixText: ""

    implicitHeight: Theme.controlHeight
    leftPadding: prefixText.length > 0 ? prefixLabel.implicitWidth + 24 : 10
    rightPadding: 10
    topPadding: 0
    bottomPadding: 0
    verticalAlignment: TextInput.AlignVCenter
    selectByMouse: true

    font.family: monospace ? Theme.fontMono : Theme.fontSans
    font.pixelSize: Theme.sizeMd
    color: enabled ? Theme.textPrimary : Theme.textDisabled
    placeholderTextColor: Theme.textMuted
    selectionColor: Theme.accentBg
    selectedTextColor: Theme.textPrimary

    Text {
        id: prefixLabel
        visible: control.prefixText.length > 0
        text: control.prefixText
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        font.family: Theme.fontMono
        font.pixelSize: Theme.sizeSm
        color: control.invalid ? Theme.danger : Theme.textMuted
    }

    Rectangle {
        visible: control.prefixText.length > 0
        anchors.left: prefixLabel.right
        anchors.leftMargin: 7
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: 14
        color: control.invalid ? Theme.dangerBorder : Theme.borderSubtle
    }

    background: Rectangle {
        radius: Theme.radiusSm
        color: control.enabled ? Theme.insetBg : Theme.bg
        border.width: 1
        border.color: {
            if (!control.enabled)
                return Theme.borderSubtle
            if (control.invalid)
                return Theme.danger
            if (control.activeFocus)
                return Theme.accent
            if (control.hovered)
                return Theme.borderStrong
            return Theme.border
        }

        Behavior on border.color { ColorAnimation { duration: 120 } }
    }
}
