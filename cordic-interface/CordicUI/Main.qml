// CORDIC interface: pick a function and its input, Start sends one request frame to the FPGA,
// the reply is post-processed and compared with the real value. Console shows TX/RX bytes.
// `serial` is the SerialBackend context property set in main.py.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: root
    width: 860
    height: 690
    minimumWidth: 700
    minimumHeight: 560
    visible: true
    title: "CORDIC Interface"
    color: Theme.bg

    // reason the current input cannot be sent, "" when it is valid
    property string inputProblem: serial.wordWidth > 0 ? serial.inputError(funcBox.currentText, tField.text) : ""

    // latest result & error state for the FPGA readout panel
    property bool hasResult: false
    property string resultTitle: ""
    property string resultValue: "—"
    property string resultReal: "—"
    property string resultAbsErr: "—"
    property string resultRelErr: "—"
    property string resultBits: "—"
    property string resultModel: "—"
    property bool resultModelMatch: true
    property string resultRegs: "—"
    // timing of the same job: FPGA counters T1 and T2 (50 MHz clocks shown as time) and the
    // laptop round trip; filled by timingReady, which follows resultReady by ~1 ms
    property string timeFpgaT1: "—"
    property string timeFpgaT2: "—"
    property string timeLaptop: "—"
    property string lastFailure: ""

    // plain-text copy buffer for the console
    property string plainLog: ""
    property bool copiedResult: false
    property bool copiedLog: false

    // === HELPERS ===

    // Escapes HTML entities before inserting text into the rich-text console.
    function escapeHtml(str) {
        return str.replace(/&/g, "&amp;")
                  .replace(/</g, "&lt;")
                  .replace(/>/g, "&gt;")
    }

    // Copies plain text to the system clipboard via the hidden TextEdit helper.
    function copyText(text) {
        clipHelper.text = text
        clipHelper.selectAll()
        clipHelper.copy()
    }

    // Formats the latest FPGA result as a plain-text block for clipboard export.
    function resultSummaryText() {
        return root.resultTitle + "\n"
             + "Architecture:   " + serial.hwSummary + "\n"
             + "FPGA result:    " + root.resultValue + "\n"
             + "Reference:      " + root.resultReal + "\n"
             + "Absolute error: " + root.resultAbsErr + "\n"
             + "Relative error: " + root.resultRelErr + "\n"
             + "Accuracy:       " + root.resultBits + "\n"
             + "Model check:    " + root.resultModel + "\n"
             + "Registers:      " + root.resultRegs + "\n"
             + "FPGA T1:        " + root.timeFpgaT1 + "  (first request bit to last Zn bit)\n"
             + "FPGA T2:        " + root.timeFpgaT2 + "  (FSM Start to Done)\n"
             + "Laptop:         " + root.timeLaptop + "  (write to result frame read)"
    }

    // === CONSOLE HELPERS ===

    // Appends a semantic, color-coded log line to the serial console and scrolls to the bottom.
    function logLine(text) {
        let trimmed = text.replace(/\r?\n$/, "")
        root.plainLog += (root.plainLog.length > 0 ? "\n" : "") + "[app] " + trimmed

        let esc = root.escapeHtml(trimmed)
        let html = ""
        if (trimmed.indexOf("TX ") === 0) {
            html = "<span style='color:#38BDF8;font-weight:600;'>TX</span> "
                 + "<span style='color:#DCE7F5;'>" + root.escapeHtml(trimmed.slice(3)) + "</span>"
        } else if (trimmed.indexOf("RX ") === 0) {
            html = "<span style='color:#34D399;font-weight:600;'>RX</span> "
                 + "<span style='color:#C6F2DF;'>" + root.escapeHtml(trimmed.slice(3)) + "</span>"
        } else if (trimmed.indexOf("Opened ") === 0) {
            html = "<span style='color:#34D399;'>●</span> "
                 + "<span style='color:#B7C7DC;'>" + esc + "</span>"
        } else if (trimmed.indexOf("Closed ") === 0) {
            html = "<span style='color:#7E91AA;'>○</span> "
                 + "<span style='color:#9FB0C7;'>" + esc + "</span>"
        } else if (trimmed.indexOf("Cannot ") === 0 || trimmed.indexOf("No ") === 0
                   || trimmed.indexOf("Serial error") === 0 || trimmed.indexOf("Not ") === 0
                   || trimmed.indexOf("the FPGA rejected") === 0 || trimmed.indexOf("Reply without") === 0) {
            html = "<span style='color:#F87171;font-weight:600;'>ERR</span> "
                 + "<span style='color:#FCA5A5;'>" + esc + "</span>"
        } else {
            html = "<span style='color:#7E91AA;'>[app]</span> "
                 + "<span style='color:#CBD5E1;'>" + esc + "</span>"
        }
        consoleText.append(html)
        consoleText.cursorPosition = consoleText.length
    }

    // === RESULT PANEL ===

    // Fills the result panel from a SerialBackend.resultReady map.
    function showResult(r) {
        root.hasResult = true
        root.lastFailure = ""
        root.resultTitle = r.title
        root.resultValue = r.value
        root.resultReal = r.real
        root.resultAbsErr = r.absErr
        root.resultRelErr = r.relErr
        root.resultBits = r.bits
        root.resultModel = r.model
        root.resultModelMatch = r.modelMatch
        root.resultRegs = r.registers
        // the timing frame arrives right after; show a placeholder until then
        root.timeFpgaT1 = "…"
        root.timeFpgaT2 = "…"
        root.timeLaptop = "…"
    }

    // Fills the timing row from a SerialBackend.timingReady map.
    function showTiming(r) {
        root.timeFpgaT1 = r.t1
        root.timeFpgaT2 = r.t2
        root.timeLaptop = r.laptop
    }

    // Shows why the last job gave no result; keeps the previous numbers visible.
    function showFailure(reason) {
        root.lastFailure = reason
    }

    // Sends the current function and input if they are valid.
    function start() {
        if (serial.connected && root.inputProblem === "" && !serial.waiting)
            serial.startJob(funcBox.currentText, tField.text)
    }

    // Hidden helper used only to put text on the clipboard.
    TextEdit {
        id: clipHelper
        visible: false
    }

    Timer {
        id: copyResultTimer
        interval: 1400
        onTriggered: root.copiedResult = false
    }

    Timer {
        id: copyLogTimer
        interval: 1400
        onTriggered: root.copiedLog = false
    }

    // Created hidden; the Simulator button shows it with the current function and input.
    SimWindow { id: simWindow }

    Connections {
        target: serial
        function onLogged(text) { root.logLine(text) }
        function onResultReady(r) { root.showResult(r) }
        function onTimingReady(r) { root.showTiming(r) }
        function onJobFailed(reason) { root.showFailure(reason) }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        // === HEADER BAR ===
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: "CORDIC Interface"
                font.family: Theme.fontSans
                font.pixelSize: Theme.sizeLg
                font.weight: Font.DemiBold
                color: Theme.textPrimary
            }

            Rectangle {
                height: 22
                implicitWidth: hwTag.implicitWidth + 14
                radius: Theme.radiusSm
                color: Theme.surface
                border.width: 1
                border.color: Theme.border

                Text {
                    id: hwTag
                    anchors.centerIn: parent
                    text: serial.hwSummary
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.sizeXs
                    color: Theme.textSecondary
                }
            }

            Item { Layout.fillWidth: true }

            // Live UART link status pill
            Rectangle {
                height: 26
                implicitWidth: statusRow.implicitWidth + 18
                radius: Theme.radiusPill
                color: serial.waiting ? Theme.warningBg
                     : (serial.connected ? Theme.successBg : Theme.surface)
                border.width: 1
                border.color: serial.waiting ? Theme.warningBorder
                            : (serial.connected ? Theme.successBorder : Theme.border)

                RowLayout {
                    id: statusRow
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        width: 7
                        height: 7
                        radius: 4
                        color: serial.waiting ? Theme.warning
                             : (serial.connected ? Theme.success : Theme.textMuted)
                    }

                    Text {
                        text: serial.waiting ? "Waiting for FPGA"
                            : (serial.connected ? "Connected" : "Disconnected")
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        font.weight: Font.Medium
                        color: serial.waiting ? Theme.warning
                             : (serial.connected ? Theme.success : Theme.textSecondary)
                    }
                }
            }

            AppButton {
                text: "Simulator"
                compact: false
                onClicked: simWindow.openWith(tField.text, funcBox.currentText, serial.wordWidth <= 32 ? serial.wordWidth : 0)
            }
        }

        // === SERIAL CONNECTION & COMPUTE CONTROLS ===
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: controlsCol.implicitHeight + 24
            radius: Theme.radiusMd
            color: Theme.surface
            border.width: 1
            border.color: Theme.border

            ColumnLayout {
                id: controlsCol
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                // Port row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "Port"
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                    }

                    AppComboBox {
                        id: portBox
                        Layout.preferredWidth: 150
                        model: serial.ports
                        emptyText: "No ports"
                        monospace: true
                        enabled: !serial.connected
                    }

                    AppButton {
                        text: "Refresh"
                        enabled: !serial.connected
                        onClicked: serial.refreshPorts()
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 20
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
                        color: Theme.border
                    }

                    Text {
                        text: "Baud"
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                    }

                    AppTextField {
                        id: baudField
                        Layout.preferredWidth: 96
                        text: serial.defaultBaud
                        monospace: true
                        enabled: !serial.connected
                        validator: IntValidator { bottom: 300; top: 4000000 }
                    }

                    Item { Layout.fillWidth: true }

                    AppButton {
                        text: serial.connected ? "Disconnect" : "Connect"
                        variant: serial.connected ? "danger" : "secondary"
                        onClicked: serial.connected
                                   ? serial.closePort()
                                   : serial.openPort(portBox.currentText,
                                                     parseInt(baudField.text) || serial.defaultBaud)
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.borderSubtle
                }

                // Architecture row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "Arch"
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                    }

                    AppComboBox {
                        id: archBox
                        Layout.preferredWidth: 168
                        model: ["Standard (16-bit)", "Generic (N-bit)"]
                        enabled: !serial.waiting
                        currentIndex: serial.archMode === "generic" ? 1 : 0
                        onActivated: function(index) {
                            serial.setArchMode(index === 0 ? "standard" : "generic")
                            currentIndex = Qt.binding(function() { return serial.archMode === "generic" ? 1 : 0 })
                        }
                    }

                    Text {
                        text: "Width"
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        font.weight: Font.Medium
                        color: serial.archMode === "generic" ? Theme.textSecondary : Theme.textDisabled
                        Layout.leftMargin: 4
                    }

                    AppComboBox {
                        id: widthBox
                        Layout.preferredWidth: 152
                        model: ["16-bit (Q2.14)", "24-bit (Q2.22)", "32-bit (Q2.30)", "128-bit (Q2.126)"]
                        enabled: serial.archMode === "generic" && !serial.waiting
                        currentIndex: Math.max(0, serial.validWidths.indexOf(serial.wordWidth))
                        onActivated: function(index) {
                            serial.setWordWidth(serial.validWidths[index])
                            currentIndex = Qt.binding(function() { return Math.max(0, serial.validWidths.indexOf(serial.wordWidth)) })
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        height: Theme.controlHeight
                        implicitWidth: frameBadgeText.implicitWidth + 16
                        radius: Theme.radiusSm
                        color: Theme.insetBg
                        border.width: 1
                        border.color: Theme.borderSubtle

                        Text {
                            id: frameBadgeText
                            anchors.centerIn: parent
                            text: serial.frameBytes + " B frame · Q2." + (serial.wordWidth - 2)
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.sizeSm
                            color: Theme.textSecondary
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.borderSubtle
                }

                // Compute input row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "Function"
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                    }

                    AppComboBox {
                        id: funcBox
                        Layout.preferredWidth: 106
                        model: serial.funcs
                        monospace: true
                    }

                    AppTextField {
                        id: tField
                        Layout.fillWidth: true
                        monospace: true
                        prefixText: serial.inputName(funcBox.currentText) + " ="
                        placeholderText: "e.g. 0.5"
                        invalid: tField.text.trim().length > 0 && root.inputProblem !== ""
                        onAccepted: root.start()
                    }

                    Rectangle {
                        height: Theme.controlHeight
                        implicitWidth: rangeText.implicitWidth + 16
                        radius: Theme.radiusSm
                        color: Theme.insetBg
                        border.width: 1
                        border.color: Theme.borderSubtle

                        Text {
                            id: rangeText
                            anchors.centerIn: parent
                            text: serial.wordWidth > 0 ? serial.inputRange(funcBox.currentText) : ""
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.sizeSm
                            color: Theme.textSecondary
                        }
                    }

                    AppButton {
                        id: startButton
                        text: serial.waiting ? "Waiting…" : "Start"
                        variant: "primary"
                        Layout.minimumWidth: 88
                        enabled: serial.connected && root.inputProblem === "" && !serial.waiting
                        onClicked: root.start()
                    }
                }

                // Inline input validation message, shown only once something is typed
                Text {
                    Layout.fillWidth: true
                    visible: tField.text.trim().length > 0 && root.inputProblem !== ""
                    text: root.inputProblem
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.sizeSm
                    color: Theme.danger
                    wrapMode: Text.WordWrap
                }
            }
        }

        // === RESULT READOUT PANEL ===
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: resultCol.implicitHeight + 24
            radius: Theme.radiusMd
            color: Theme.surface
            border.width: 1
            border.color: Theme.border

            ColumnLayout {
                id: resultCol
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                // Panel header: expression title + model badge + copy action
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: "Result"
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        font.weight: Font.DemiBold
                        color: Theme.textSecondary
                    }

                    Text {
                        id: statusLabel
                        Layout.fillWidth: true
                        text: root.hasResult
                              ? root.resultTitle
                              : "Connect to the DE1 serial port, enter an input, and press Start."
                        font.family: root.hasResult ? Theme.fontMono : Theme.fontSans
                        font.pixelSize: Theme.sizeMd
                        font.weight: root.hasResult ? Font.DemiBold : Font.Normal
                        color: root.hasResult ? Theme.textPrimary : Theme.textMuted
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        visible: root.hasResult
                        height: 22
                        implicitWidth: matchBadgeText.implicitWidth + 14
                        radius: Theme.radiusPill
                        color: root.resultModelMatch ? Theme.successBg : Theme.dangerBg
                        border.width: 1
                        border.color: root.resultModelMatch ? Theme.successBorder : Theme.dangerBorder

                        Text {
                            id: matchBadgeText
                            anchors.centerIn: parent
                            text: root.resultModelMatch ? "Bit-exact match" : "Model mismatch"
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.sizeXs
                            font.weight: Font.DemiBold
                            color: root.resultModelMatch ? Theme.success : Theme.danger
                        }
                    }

                    AppButton {
                        visible: root.hasResult
                        compact: true
                        variant: "ghost"
                        text: root.copiedResult ? "Copied" : "Copy"
                        onClicked: {
                            root.copyText(root.resultSummaryText())
                            root.copiedResult = true
                            copyResultTimer.restart()
                        }
                    }
                }

                // Job failure banner (preserves previous readout below)
                Rectangle {
                    Layout.fillWidth: true
                    visible: root.lastFailure.length > 0
                    implicitHeight: failText.implicitHeight + 12
                    radius: Theme.radiusSm
                    color: Theme.dangerBg
                    border.width: 1
                    border.color: Theme.dangerBorder

                    Text {
                        id: failText
                        anchors.fill: parent
                        anchors.margins: 6
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        text: root.lastFailure
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        font.weight: Font.Medium
                        color: Theme.danger
                        wrapMode: Text.WordWrap
                    }
                }

                // Primary comparison strip: FPGA Result vs Reference Value
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: primaryRow.implicitHeight + 16
                    radius: Theme.radiusSm
                    color: Theme.insetBg
                    border.width: 1
                    border.color: Theme.borderSubtle

                    RowLayout {
                        id: primaryRow
                        anchors.fill: parent
                        anchors.margins: 8
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 16

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                text: "FPGA result"
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.sizeXs
                                font.weight: Font.Medium
                                color: Theme.textMuted
                            }

                            TextEdit {
                                id: valueLabel
                                Layout.fillWidth: true
                                wrapMode: TextEdit.WrapAnywhere
                                readOnly: true
                                selectByMouse: true
                                text: root.resultValue
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.sizeValue
                                font.weight: Font.Bold
                                color: root.hasResult ? Theme.textPrimary : Theme.textDisabled
                                selectionColor: Theme.accentBg
                                selectedTextColor: Theme.textPrimary
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            Layout.topMargin: 2
                            Layout.bottomMargin: 2
                            color: Theme.borderSubtle
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                text: "Real value (math)"
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.sizeXs
                                font.weight: Font.Medium
                                color: Theme.textMuted
                            }

                            TextEdit {
                                id: realLabel
                                Layout.fillWidth: true
                                wrapMode: TextEdit.WrapAnywhere
                                readOnly: true
                                selectByMouse: true
                                text: root.resultReal
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.sizeValue
                                color: root.hasResult ? Theme.textSecondary : Theme.textDisabled
                                selectionColor: Theme.accentBg
                                selectedTextColor: Theme.textPrimary
                            }
                        }
                    }
                }

                // Error metrics strip: Absolute error | Relative error | Accuracy
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Absolute error"
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.sizeXs
                            color: Theme.textMuted
                        }

                        TextEdit {
                            id: absLabel
                            Layout.fillWidth: true
                            readOnly: true
                            selectByMouse: true
                            text: root.resultAbsErr
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.sizeMd
                            color: root.hasResult ? Theme.textPrimary : Theme.textDisabled
                            selectionColor: Theme.accentBg
                            selectedTextColor: Theme.textPrimary
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 30
                        color: Theme.borderSubtle
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Relative error"
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.sizeXs
                            color: Theme.textMuted
                        }

                        TextEdit {
                            id: relLabel
                            Layout.fillWidth: true
                            readOnly: true
                            selectByMouse: true
                            text: root.resultRelErr
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.sizeMd
                            color: root.hasResult ? Theme.textPrimary : Theme.textDisabled
                            selectionColor: Theme.accentBg
                            selectedTextColor: Theme.textPrimary
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 30
                        color: Theme.borderSubtle
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Accuracy"
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.sizeXs
                            color: Theme.textMuted
                        }

                        TextEdit {
                            id: bitsLabel
                            Layout.fillWidth: true
                            readOnly: true
                            selectByMouse: true
                            text: root.resultBits
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.sizeMd
                            font.weight: root.hasResult ? Font.DemiBold : Font.Normal
                            color: root.hasResult ? Theme.accent : Theme.textDisabled
                            selectionColor: Theme.accentBg
                            selectedTextColor: Theme.textPrimary
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.borderSubtle
                }

                // Hardware registers and model verification detail row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Text {
                        text: "Registers"
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeXs
                        color: Theme.textMuted
                    }

                    TextEdit {
                        id: regsLabel
                        Layout.fillWidth: true
                        wrapMode: TextEdit.WrapAnywhere
                        readOnly: true
                        selectByMouse: true
                        text: root.resultRegs
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.sizeSm
                        color: root.hasResult ? Theme.textPrimary : Theme.textDisabled
                        selectionColor: Theme.accentBg
                        selectedTextColor: Theme.textPrimary
                    }

                    Text {
                        id: modelLabel
                        text: root.hasResult ? root.resultModel : "Model check: —"
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.sizeSm
                        color: !root.hasResult ? Theme.textDisabled
                             : (root.resultModelMatch ? Theme.success : Theme.danger)
                        elide: Text.ElideRight
                        Layout.maximumWidth: 340
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.borderSubtle
                }

                // Timing row: FPGA counters T1 and T2 and the laptop round trip, in seconds
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "FPGA T1 · first request bit → last Zn bit"
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.sizeXs
                            color: Theme.textMuted
                        }

                        TextEdit {
                            id: t1Label
                            Layout.fillWidth: true
                            readOnly: true
                            selectByMouse: true
                            text: root.timeFpgaT1
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.sizeSm
                            color: root.hasResult ? Theme.textPrimary : Theme.textDisabled
                            selectionColor: Theme.accentBg
                            selectedTextColor: Theme.textPrimary
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 30
                        color: Theme.borderSubtle
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "FPGA T2 · FSM Start → Done"
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.sizeXs
                            color: Theme.textMuted
                        }

                        TextEdit {
                            id: t2Label
                            Layout.fillWidth: true
                            readOnly: true
                            selectByMouse: true
                            text: root.timeFpgaT2
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.sizeSm
                            color: root.hasResult ? Theme.textPrimary : Theme.textDisabled
                            selectionColor: Theme.accentBg
                            selectedTextColor: Theme.textPrimary
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 30
                        color: Theme.borderSubtle
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Laptop round trip · write → result read"
                            font.family: Theme.fontSans
                            font.pixelSize: Theme.sizeXs
                            color: Theme.textMuted
                        }

                        TextEdit {
                            id: laptopLabel
                            Layout.fillWidth: true
                            readOnly: true
                            selectByMouse: true
                            text: root.timeLaptop
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.sizeSm
                            color: root.hasResult ? Theme.textPrimary : Theme.textDisabled
                            selectionColor: Theme.accentBg
                            selectedTextColor: Theme.textPrimary
                        }
                    }
                }
            }
        }

        // === SERIAL CONSOLE ===
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Console"
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.sizeSm
                    font.weight: Font.DemiBold
                    color: Theme.textPrimary
                }

                Text {
                    text: "TX / RX UART frames"
                    font.family: Theme.fontSans
                    font.pixelSize: Theme.sizeXs
                    color: Theme.textMuted
                }

                Item { Layout.fillWidth: true }

                AppButton {
                    compact: true
                    variant: "ghost"
                    text: root.copiedLog ? "Copied" : "Copy"
                    enabled: root.plainLog.length > 0
                    onClicked: {
                        root.copyText(root.plainLog)
                        root.copiedLog = true
                        copyLogTimer.restart()
                    }
                }

                AppButton {
                    compact: true
                    variant: "ghost"
                    text: "Clear"
                    enabled: root.plainLog.length > 0
                    onClicked: {
                        consoleText.clear()
                        root.plainLog = ""
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radiusMd
                color: Theme.terminalBg
                border.width: 1
                border.color: Theme.border
                clip: true

                ScrollView {
                    anchors.fill: parent
                    anchors.margins: 2

                    TextArea {
                        id: consoleText
                        readOnly: true
                        textFormat: TextEdit.RichText
                        wrapMode: TextArea.WrapAnywhere
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        color: Theme.textPrimary
                        selectByMouse: true
                        selectionColor: Theme.accentBg
                        selectedTextColor: Theme.textPrimary
                        leftPadding: 10
                        rightPadding: 10
                        topPadding: 8
                        bottomPadding: 8
                        placeholderText: "Serial traffic and connection events will appear here."
                        placeholderTextColor: Theme.textMuted
                        background: null
                    }
                }
            }
        }
    }
}
