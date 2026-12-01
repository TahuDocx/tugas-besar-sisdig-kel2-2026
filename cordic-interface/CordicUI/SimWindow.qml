// CORDIC simulator window: runs ../cordic-sim-py through the `sim` context property
// (SimBackend) and prints the iteration report and error-vs-iterations sweep. Opened from Main.qml.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: simWin
    width: 920
    height: 720
    minimumWidth: 740
    minimumHeight: 580
    title: "CORDIC Simulator (cordic-sim-py)"
    color: Theme.bg

    property bool hasRun: false
    property string timingSummary: ""
    property string minSummary: ""
    property bool minIsError: false
    property bool minReached: false
    property bool copiedReport: false

    // === HELPERS ===

    // Returns the mathematical input variable name for the selected function.
    function inputVar(func) {
        if (func === "atanh")
            return "a"
        if (func === "ln" || func === "sqrt")
            return "w"
        return "t"
    }

    // Formats a positive error value concisely in scientific notation for plot tooltips.
    function fmtErr(e) {
        if (e === 0)
            return "0 (exact)"
        if (e === undefined || e === null)
            return "—"
        return e.toExponential(2)
    }

    // Copies the iteration report to the system clipboard.
    function copyReport() {
        clipHelper.text = report.text
        clipHelper.selectAll()
        clipHelper.copy()
        simWin.copiedReport = true
        copyTimer.restart()
    }

    // === ACTIONS ===

    // Opens the window with t, the function, and optional word width prefilled, and brings it to the front.
    function openWith(t_text, func, width) {
        if (t_text.trim().length > 0)
            tField.text = t_text
        let idx = funcBox.find(func)
        if (idx >= 0)
            funcBox.currentIndex = idx
        if (width !== undefined && width > 0) {
            fixedBox.checked = true
            nBox.value = width
            widthBox.value = width
            fracBox.value = width - 2
        }
        simWin.show()
        simWin.raise()
        simWin.requestActivate()
    }

    // Runs the simulator with the current form values; shows the report, the timing line,
    // redraws the error-vs-iterations plot for n = 1 .. current n, and shows the smallest n
    // whose worst-case |error| over all inputs is <= tolerance.
    function runSim() {
        let out = sim.run(funcBox.currentText, tField.text, nBox.value, fixedBox.checked,
                          fracBox.value, widthBox.value, parseFloat(clockField.text))
        report.text = out.report
        simWin.timingSummary = out.timing
        simWin.hasRun = true

        let sw = sim.sweep(funcBox.currentText, tField.text, nBox.value, fixedBox.checked,
                           fracBox.value, widthBox.value, tolField.text)
        plot.fixedPts = sw.fixed
        plot.idealPts = sw.ideal
        plot.worstPts = sw.worst
        plot.nMax = nBox.value
        plot.lsb = fixedBox.checked ? Math.pow(2, -fracBox.value) : 0
        plot.fracBits = fracBox.value
        plot.tol = sw.tol
        plot.minN = fixedBox.checked ? sw.minFixed : sw.minIdeal
        plot.hoveredN = -1
        if (sw.error.length > 0)
            plot.message = sw.error
        else if (sw.ideal.length === 0)
            plot.message = "Expected value is undefined for this input: no error to plot."
        else
            plot.message = ""
        plot.requestPaint()

        simWin.minIsError = sw.tolError.length > 0 || sw.error.length > 0
        simWin.minReached = !simWin.minIsError && plot.minN > 0
        simWin.minSummary = simWin.minText(sw)
    }

    // Returns the summary of the smallest n meeting the tolerance, for the summary strip.
    function minText(sw) {
        if (sw.error.length > 0 || sw.ideal.length === 0)
            return ""
        if (sw.tolError.length > 0)
            return "Tolerance error: " + sw.tolError + "."
        let part = function (name, m) {
            return name + ": " + (m > 0 ? "n = " + m
                                        : "not reached by n = " + nBox.value + " (raise n)")
        }
        let s = "Worst-case |error| ≤ " + sw.tol + " (" + sw.worstPoints
                + " inputs, up to n = " + nBox.value + "):  "
        if (fixedBox.checked)
            s += part("fixed", sw.minFixed) + "  ·  "
        return s + part("float", sw.minIdeal)
    }

    TextEdit {
        id: clipHelper
        visible: false
    }

    Timer {
        id: copyTimer
        interval: 1400
        onTriggered: simWin.copiedReport = false
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        // === PARAMETER TOOLBAR ===
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: paramsCol.implicitHeight + 24
            radius: Theme.radiusMd
            color: Theme.surface
            border.width: 1
            border.color: Theme.border

            ColumnLayout {
                id: paramsCol
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                // Row 1: Function, input, n, tolerance, Run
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
                        Layout.preferredWidth: 102
                        model: sim.funcs
                        monospace: true
                    }

                    AppTextField {
                        id: tField
                        Layout.preferredWidth: 120
                        monospace: true
                        prefixText: simWin.inputVar(funcBox.currentText) + " ="
                        text: "0.5"
                        onAccepted: simWin.runSim()
                    }

                    Text {
                        text: "n"
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.sizeSm
                        color: Theme.textSecondary
                        Layout.leftMargin: 4
                    }

                    AppSpinBox {
                        id: nBox
                        from: 1
                        to: 64
                        value: 16
                        Layout.preferredWidth: 100
                    }

                    Text {
                        text: "Max |error|"
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                        Layout.leftMargin: 4
                    }

                    AppTextField {
                        id: tolField
                        Layout.preferredWidth: 86
                        monospace: true
                        text: "1e-3"
                        onAccepted: simWin.runSim()
                    }

                    Item { Layout.fillWidth: true }

                    AppButton {
                        text: "Run Simulation"
                        variant: "primary"
                        onClicked: simWin.runSim()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.borderSubtle
                }

                // Row 2: Fixed-point settings + FPGA clock
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    AppCheckBox {
                        id: fixedBox
                        text: "Fixed-point"
                        checked: true
                    }

                    Text {
                        text: "Frac"
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        color: fixedBox.checked ? Theme.textSecondary : Theme.textDisabled
                        Layout.leftMargin: 4
                    }

                    AppSpinBox {
                        id: fracBox
                        from: 0
                        to: widthBox.value - 1
                        value: 14
                        enabled: fixedBox.checked
                        Layout.preferredWidth: 96
                    }

                    Text {
                        text: "Width"
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        color: fixedBox.checked ? Theme.textSecondary : Theme.textDisabled
                        Layout.leftMargin: 4
                    }

                    AppSpinBox {
                        id: widthBox
                        from: 2
                        to: 64
                        value: 16
                        enabled: fixedBox.checked
                        Layout.preferredWidth: 96
                    }

                    Rectangle {
                        height: 24
                        implicitWidth: fmtLabel.implicitWidth + 14
                        radius: Theme.radiusSm
                        color: fixedBox.checked ? Theme.accentBg : Theme.insetBg
                        border.width: 1
                        border.color: fixedBox.checked ? Theme.accentBorder : Theme.borderSubtle

                        Text {
                            id: fmtLabel
                            anchors.centerIn: parent
                            text: fixedBox.checked
                                  ? "Q" + (widthBox.value - fracBox.value) + "." + fracBox.value
                                  : "float64"
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.sizeXs
                            font.weight: Font.DemiBold
                            color: fixedBox.checked ? Theme.accent : Theme.textSecondary
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: "FPGA clock (MHz)"
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        font.weight: Font.Medium
                        color: Theme.textSecondary
                    }

                    AppTextField {
                        id: clockField
                        Layout.preferredWidth: 74
                        monospace: true
                        text: "50"   // DE1 CLOCK_50
                        validator: DoubleValidator { bottom: 0.001; top: 1000 }
                        onAccepted: simWin.runSim()
                    }
                }
            }
        }

        // === TIMING & CONVERGENCE SUMMARY STRIP ===
        Rectangle {
            Layout.fillWidth: true
            visible: simWin.timingSummary.length > 0 || simWin.minSummary.length > 0
            implicitHeight: summaryCol.implicitHeight + 18
            radius: Theme.radiusMd
            color: Theme.surface
            border.width: 1
            border.color: Theme.border

            ColumnLayout {
                id: summaryCol
                anchors.fill: parent
                anchors.margins: 9
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    visible: simWin.timingSummary.length > 0
                    spacing: 10

                    Rectangle {
                        height: 20
                        implicitWidth: 66
                        radius: 4
                        color: Theme.accentBg
                        border.width: 1
                        border.color: Theme.accentBorder

                        Text {
                            anchors.centerIn: parent
                            text: "TIMING"
                            font.family: Theme.fontSans
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: Theme.accent
                        }
                    }

                    Text {
                        id: timingLabel
                        Layout.fillWidth: true
                        text: simWin.timingSummary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.sizeSm
                        color: Theme.textPrimary
                        wrapMode: Text.WordWrap
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: simWin.minSummary.length > 0
                    spacing: 10

                    Rectangle {
                        height: 20
                        implicitWidth: 66
                        radius: 4
                        color: simWin.minIsError ? Theme.dangerBg
                             : (simWin.minReached ? Theme.successBg : Theme.warningBg)
                        border.width: 1
                        border.color: simWin.minIsError ? Theme.dangerBorder
                                    : (simWin.minReached ? Theme.successBorder : Theme.warningBorder)

                        Text {
                            anchors.centerIn: parent
                            text: simWin.minIsError ? "ERROR" : "MIN n"
                            font.family: Theme.fontSans
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: simWin.minIsError ? Theme.danger
                                 : (simWin.minReached ? Theme.success : Theme.warning)
                        }
                    }

                    Text {
                        id: minLabel
                        Layout.fillWidth: true
                        text: simWin.minSummary
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.sizeSm
                        font.weight: Font.DemiBold
                        color: simWin.minIsError ? Theme.danger
                             : (simWin.minReached ? Theme.success : Theme.warning)
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }

        // === VIEW SWITCHER ROW ===
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            TabBar {
                id: tabs
                background: Rectangle {
                    radius: Theme.radiusSm
                    color: Theme.insetBg
                    border.width: 1
                    border.color: Theme.border
                }
                padding: 3

                TabButton {
                    text: "Iteration report"
                    width: implicitWidth
                    implicitWidth: Math.max(140, tabText1.implicitWidth + 28)
                    implicitHeight: 28
                    contentItem: Text {
                        id: tabText1
                        text: parent.text
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        font.weight: parent.checked ? Font.DemiBold : Font.Medium
                        color: parent.checked ? Theme.textPrimary
                             : (parent.hovered ? Theme.textPrimary : Theme.textSecondary)
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 4
                        color: parent.checked ? Theme.surfaceRaised
                             : (parent.hovered ? Theme.surface : "transparent")
                        border.width: parent.checked ? 1 : 0
                        border.color: Theme.borderStrong
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }

                TabButton {
                    text: "Error vs iterations"
                    width: implicitWidth
                    implicitWidth: Math.max(150, tabText2.implicitWidth + 28)
                    implicitHeight: 28
                    contentItem: Text {
                        id: tabText2
                        text: parent.text
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.sizeSm
                        font.weight: parent.checked ? Font.DemiBold : Font.Medium
                        color: parent.checked ? Theme.textPrimary
                             : (parent.hovered ? Theme.textPrimary : Theme.textSecondary)
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 4
                        color: parent.checked ? Theme.surfaceRaised
                             : (parent.hovered ? Theme.surface : "transparent")
                        border.width: parent.checked ? 1 : 0
                        border.color: Theme.borderStrong
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }

            Item { Layout.fillWidth: true }

            AppButton {
                visible: tabs.currentIndex === 0
                compact: true
                variant: "ghost"
                text: simWin.copiedReport ? "Copied" : "Copy report"
                enabled: report.text.length > 0
                onClicked: simWin.copyReport()
            }

            Text {
                visible: tabs.currentIndex === 1 && plot.message.length === 0
                text: "Hover plot to inspect values per iteration"
                font.family: Theme.fontSans
                font.pixelSize: Theme.sizeXs
                color: Theme.textMuted
            }
        }

        // === TAB CONTENT ===
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: tabs.currentIndex

            // Tab 0: Iteration report
            Rectangle {
                radius: Theme.radiusMd
                color: Theme.terminalBg
                border.width: 1
                border.color: Theme.border
                clip: true

                ScrollView {
                    anchors.fill: parent
                    anchors.margins: 2

                    TextArea {
                        id: report
                        readOnly: true
                        wrapMode: TextArea.NoWrap
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        color: "#DCE7F5"
                        selectByMouse: true
                        selectionColor: Theme.accentBg
                        selectedTextColor: Theme.textPrimary
                        leftPadding: 12
                        rightPadding: 12
                        topPadding: 10
                        bottomPadding: 10
                        background: null
                        placeholderText: "Configure parameters above and click Run Simulation."
                        placeholderTextColor: Theme.textMuted
                    }
                }
            }

            // Tab 1: Error vs iterations plot
            Rectangle {
                radius: Theme.radiusMd
                color: Theme.terminalBg
                border.width: 1
                border.color: Theme.border
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Native QML legend header (crisp typography, never collides with axes)
                    Rectangle {
                        Layout.fillWidth: true
                        height: 36
                        visible: plot.message.length === 0
                        color: Theme.insetBg

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 18

                            Text {
                                text: "|error| (log₁₀)"
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.sizeSm
                                font.weight: Font.DemiBold
                                color: Theme.textSecondary
                            }

                            Item { Layout.fillWidth: true }

                            RowLayout {
                                spacing: 6
                                Rectangle { width: 12; height: 3; radius: 1.5; color: Theme.seriesFloat }
                                Text {
                                    text: "float (this " + simWin.inputVar(funcBox.currentText) + ")"
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.sizeXs
                                    color: Theme.textSecondary
                                }
                            }

                            RowLayout {
                                visible: plot.fixedPts.length > 0
                                spacing: 6
                                Rectangle { width: 12; height: 3; radius: 1.5; color: Theme.seriesFixed }
                                Text {
                                    text: "fixed (this " + simWin.inputVar(funcBox.currentText) + ")"
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.sizeXs
                                    color: Theme.textSecondary
                                }
                            }

                            RowLayout {
                                visible: plot.worstPts.length > 0
                                spacing: 6
                                Rectangle { width: 12; height: 3; radius: 1.5; color: Theme.seriesWorst }
                                Text {
                                    text: "worst case (all inputs)"
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.sizeXs
                                    color: Theme.textSecondary
                                }
                            }
                        }

                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Theme.borderSubtle
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Canvas {
                            id: plot
                            objectName: "errorPlot"
                            anchors.fill: parent
                            anchors.margins: 4

                            property var fixedPts: []   // [[n, |error|], ...] fixed-point run
                            property var idealPts: []   // same, ideal float arithmetic
                            property var worstPts: []   // worst case over all inputs (min n uses it)
                            property int nMax: 1
                            property real lsb: 0        // 2^-frac in fixed mode, 0 = no LSB line
                            property int fracBits: 0
                            property real tol: 0        // tolerance line, 0 = none
                            property int minN: 0        // marked min-iterations n, 0 = none
                            property string message: "Click Run Simulation to plot convergence."

                            property int hoveredN: -1
                            property var plotBox: ({ l: 64, t: 18, w: 100, h: 100 })

                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                            onHoveredNChanged: requestPaint()
                            onPaint: drawPlot(getContext("2d"), width, height)

                            // Returns the x pixel of iteration count n inside the plot box.
                            function xPix(n, left, pw) {
                                return left + (nMax > 1 ? (n - 1) / (nMax - 1) : 0.5) * pw
                            }

                            // Returns the y pixel of error e on a log10 axis from 10^eLo to 10^eHi.
                            // Errors at or below 10^eLo (including exact 0) sit on the bottom edge.
                            function yPix(e, eLo, eHi, top, ph) {
                                let le = e > 0 ? Math.max(Math.log10(e), eLo) : eLo
                                return top + (eHi - le) / (eHi - eLo) * ph
                            }

                            // Looks up the error value for iteration n inside a [[n, err], ...] series.
                            function valueAt(pts, n) {
                                for (let i = 0; i < pts.length; i++) {
                                    if (pts[i][0] === n)
                                        return pts[i][1]
                                }
                                return undefined
                            }

                            // Draws a dark pill behind an inline plot annotation so curves never obscure it.
                            function drawBadge(ctx, text, x, y, fgColor, borderColor) {
                                ctx.font = "11px Consolas"
                                let tw = ctx.measureText(text).width
                                let padX = 6
                                let bh = 18
                                let bw = tw + padX * 2
                                let bx = x
                                let by = y - bh / 2

                                ctx.fillStyle = "rgba(11, 15, 21, 0.92)"
                                ctx.strokeStyle = borderColor
                                ctx.lineWidth = 1
                                ctx.beginPath()
                                ctx.roundedRect(bx, by, bw, bh, 4, 4)
                                ctx.fill()
                                ctx.stroke()

                                ctx.fillStyle = fgColor
                                ctx.fillText(text, bx + padX, by + 13)
                            }

                            // Draws one series as an anti-aliased line with crisp point markers.
                            function drawSeries(ctx, pts, color, eLo, eHi, box) {
                                if (pts.length === 0)
                                    return
                                ctx.strokeStyle = color
                                ctx.fillStyle = color
                                ctx.lineWidth = 2
                                ctx.lineJoin = "round"
                                ctx.beginPath()
                                for (let i = 0; i < pts.length; i++) {
                                    let x = xPix(pts[i][0], box.l, box.w)
                                    let y = yPix(pts[i][1], eLo, eHi, box.t, box.h)
                                    if (i === 0)
                                        ctx.moveTo(x, y)
                                    else
                                        ctx.lineTo(x, y)
                                }
                                ctx.stroke()
                                for (let j = 0; j < pts.length; j++) {
                                    let px = xPix(pts[j][0], box.l, box.w)
                                    let py = yPix(pts[j][1], eLo, eHi, box.t, box.h)
                                    let isHot = pts[j][0] === hoveredN
                                    ctx.beginPath()
                                    ctx.arc(px, py, isHot ? 4.8 : 2.8, 0, 2 * Math.PI)
                                    ctx.fill()
                                    if (isHot) {
                                        ctx.strokeStyle = "#0B0F15"
                                        ctx.lineWidth = 1.5
                                        ctx.stroke()
                                        ctx.strokeStyle = color
                                        ctx.lineWidth = 2
                                    }
                                }
                            }

                            // Draws axes, log grid, reference bands, series and hover crosshair.
                            function drawPlot(ctx, w, h) {
                                ctx.reset()
                                if (w < 120 || h < 100)
                                    return
                                ctx.font = "11px Consolas"
                                if (message.length > 0) {
                                    ctx.fillStyle = "#7E91AA"
                                    ctx.font = "13px sans-serif"
                                    let mw = ctx.measureText(message).width
                                    ctx.fillText(message, Math.max(16, (w - mw) / 2), h / 2)
                                    return
                                }

                                let lo = Infinity, hi = 0
                                let all = idealPts.concat(fixedPts).concat(worstPts)
                                for (let i = 0; i < all.length; i++) {
                                    if (all[i][1] > 0) {
                                        lo = Math.min(lo, all[i][1])
                                        hi = Math.max(hi, all[i][1])
                                    }
                                }
                                if (lsb > 0) {
                                    lo = Math.min(lo, lsb)
                                    hi = Math.max(hi, lsb)
                                }
                                if (tol > 0) {
                                    lo = Math.min(lo, tol)
                                    hi = Math.max(hi, tol)
                                }
                                if (hi === 0) {     // every error exactly 0
                                    lo = 1e-16
                                    hi = 1
                                }
                                let eLo = Math.floor(Math.log10(lo))
                                let eHi = Math.ceil(Math.log10(hi))
                                if (eHi <= eLo)
                                    eHi = eLo + 1

                                let box = { l: 64, t: 18, w: w - 64 - 22, h: h - 18 - 44 }
                                plotBox = box

                                // Horizontal grid: one line per decade (thinned if many).
                                let eStep = Math.max(1, Math.ceil((eHi - eLo) / 10))
                                ctx.lineWidth = 1
                                ctx.font = "11px Consolas"
                                for (let e = eLo; e <= eHi; e += eStep) {
                                    let y = Math.round(yPix(Math.pow(10, e), eLo, eHi, box.t, box.h)) + 0.5
                                    ctx.strokeStyle = "#1B2432"
                                    ctx.beginPath()
                                    ctx.moveTo(box.l, y)
                                    ctx.lineTo(box.l + box.w, y)
                                    ctx.stroke()
                                    ctx.fillStyle = "#8B9EB7"
                                    let lbl = "1e" + e
                                    let lw = ctx.measureText(lbl).width
                                    ctx.fillText(lbl, box.l - lw - 10, y + 4)
                                }

                                // Vertical grid: iteration counts.
                                let nStep = Math.max(1, Math.ceil(nMax / 16))
                                for (let n = 1; n <= nMax; n += nStep) {
                                    let x = Math.round(xPix(n, box.l, box.w)) + 0.5
                                    ctx.strokeStyle = "#1B2432"
                                    ctx.beginPath()
                                    ctx.moveTo(x, box.t)
                                    ctx.lineTo(x, box.t + box.h)
                                    ctx.stroke()
                                    ctx.fillStyle = "#8B9EB7"
                                    let nl = "" + n
                                    let nlw = ctx.measureText(nl).width
                                    ctx.fillText(nl, x - nlw / 2, box.t + box.h + 17)
                                }

                                // Plot border and x-axis title
                                ctx.strokeStyle = "#314056"
                                ctx.lineWidth = 1
                                ctx.strokeRect(box.l, box.t, box.w, box.h)
                                ctx.fillStyle = "#9FB0C7"
                                ctx.font = "12px sans-serif"
                                let xTitle = "iterations (n)"
                                ctx.fillText(xTitle, box.l + (box.w - ctx.measureText(xTitle).width) / 2, h - 6)

                                // 1-LSB reference line
                                if (lsb > 0) {
                                    let yl = yPix(lsb, eLo, eHi, box.t, box.h)
                                    ctx.strokeStyle = "#FBBF24"
                                    ctx.lineWidth = 1.2
                                    ctx.setLineDash([6, 4])
                                    ctx.beginPath()
                                    ctx.moveTo(box.l, yl)
                                    ctx.lineTo(box.l + box.w, yl)
                                    ctx.stroke()
                                    ctx.setLineDash([])
                                }

                                // Tolerance reference line
                                if (tol > 0) {
                                    let yt = yPix(tol, eLo, eHi, box.t, box.h)
                                    ctx.strokeStyle = "#F87171"
                                    ctx.lineWidth = 1.2
                                    ctx.setLineDash([3, 4])
                                    ctx.beginPath()
                                    ctx.moveTo(box.l, yt)
                                    ctx.lineTo(box.l + box.w, yt)
                                    ctx.stroke()
                                    ctx.setLineDash([])
                                }

                                // Minimum-n vertical marker
                                if (minN > 0) {
                                    let xm = xPix(minN, box.l, box.w)
                                    ctx.strokeStyle = "rgba(248, 113, 113, 0.85)"
                                    ctx.lineWidth = 1.5
                                    ctx.beginPath()
                                    ctx.moveTo(xm, box.t)
                                    ctx.lineTo(xm, box.t + box.h)
                                    ctx.stroke()
                                }

                                // Interactive hover vertical guide
                                if (hoveredN >= 1 && hoveredN <= nMax) {
                                    let xh = xPix(hoveredN, box.l, box.w)
                                    ctx.strokeStyle = "rgba(159, 176, 199, 0.35)"
                                    ctx.lineWidth = 1
                                    ctx.setLineDash([3, 3])
                                    ctx.beginPath()
                                    ctx.moveTo(xh, box.t)
                                    ctx.lineTo(xh, box.t + box.h)
                                    ctx.stroke()
                                    ctx.setLineDash([])
                                }

                                // Plotted series
                                drawSeries(ctx, worstPts, "#C084FC", eLo, eHi, box)
                                drawSeries(ctx, idealPts, "#38BDF8", eLo, eHi, box)
                                drawSeries(ctx, fixedPts, "#34D399", eLo, eHi, box)

                                // Pill annotations drawn last so curves never obscure labels
                                if (lsb > 0) {
                                    let yl = yPix(lsb, eLo, eHi, box.t, box.h)
                                    let lsbText = "1 LSB = 2^-" + fracBits
                                    ctx.font = "11px Consolas"
                                    let bw = ctx.measureText(lsbText).width + 12
                                    let ly = yl + 14 <= box.t + box.h - 4 ? yl + 13 : yl - 13
                                    drawBadge(ctx, lsbText, box.l + box.w - bw - 8, ly, "#FBBF24", "#5E481A")
                                }
                                if (tol > 0) {
                                    let yt = yPix(tol, eLo, eHi, box.t, box.h)
                                    let tolText = "max |error| = " + tol
                                    let ty = yt - 14 >= box.t + 6 ? yt - 13 : yt + 13
                                    drawBadge(ctx, tolText, box.l + 8, ty, "#F87171", "#652A34")
                                }
                                if (minN > 0) {
                                    let xm = xPix(minN, box.l, box.w)
                                    let minTxt = "min n = " + minN
                                    ctx.font = "11px Consolas"
                                    let mbw = ctx.measureText(minTxt).width + 12
                                    let mx = xm + 8 + mbw <= box.l + box.w - 4 ? xm + 8 : xm - mbw - 8
                                    drawBadge(ctx, minTxt, mx, box.t + 16, "#F87171", "#652A34")
                                }
                            }
                        }

                        // Hover tracking for interactive iteration inspection
                        MouseArea {
                            id: plotMouse
                            anchors.fill: plot
                            hoverEnabled: true
                            onPositionChanged: function (mouse) {
                                if (plot.message.length > 0 || plot.nMax < 1) {
                                    plot.hoveredN = -1
                                    return
                                }
                                let b = plot.plotBox
                                if (mouse.x < b.l - 6 || mouse.x > b.l + b.w + 6
                                        || mouse.y < b.t || mouse.y > b.t + b.h) {
                                    plot.hoveredN = -1
                                    return
                                }
                                let frac = b.w > 0 ? (mouse.x - b.l) / b.w : 0
                                let n = plot.nMax > 1
                                        ? Math.round(1 + frac * (plot.nMax - 1))
                                        : 1
                                plot.hoveredN = Math.max(1, Math.min(plot.nMax, n))
                            }
                            onExited: plot.hoveredN = -1
                        }

                        // Floating hover readout card
                        Rectangle {
                            visible: plot.hoveredN >= 1 && plot.message.length === 0
                            width: tooltipCol.implicitWidth + 20
                            height: tooltipCol.implicitHeight + 16
                            radius: Theme.radiusSm
                            color: Theme.popupBg
                            border.width: 1
                            border.color: Theme.borderStrong
                            x: {
                                let px = plot.xPix(plot.hoveredN, plot.plotBox.l, plot.plotBox.w) + 14
                                if (px + width > parent.width - 14)
                                    px = plot.xPix(plot.hoveredN, plot.plotBox.l, plot.plotBox.w) - width - 10
                                return Math.max(10, px)
                            }
                            y: Math.max(12, Math.min(parent.height - height - 52, plot.plotBox.t + 36))

                            ColumnLayout {
                                id: tooltipCol
                                anchors.fill: parent
                                anchors.margins: 8
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 3

                                Text {
                                    text: "Iteration n = " + plot.hoveredN
                                    font.family: Theme.fontSans
                                    font.pixelSize: Theme.sizeXs
                                    font.weight: Font.DemiBold
                                    color: Theme.textPrimary
                                }

                                Text {
                                    visible: plot.fixedPts.length > 0
                                    text: "Fixed: " + simWin.fmtErr(plot.valueAt(plot.fixedPts, plot.hoveredN))
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.sizeXs
                                    color: Theme.seriesFixed
                                }

                                Text {
                                    visible: plot.idealPts.length > 0
                                    text: "Float: " + simWin.fmtErr(plot.valueAt(plot.idealPts, plot.hoveredN))
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.sizeXs
                                    color: Theme.seriesFloat
                                }

                                Text {
                                    visible: plot.worstPts.length > 0
                                    text: "Worst: " + simWin.fmtErr(plot.valueAt(plot.worstPts, plot.hoveredN))
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.sizeXs
                                    color: Theme.seriesWorst
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
