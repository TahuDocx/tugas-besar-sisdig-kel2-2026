"""Qt bridge between Main.qml and the FPGA UART (QSerialPort).

Byte format lives in serial_codec, job logic (start values, limits, result) in fpga_job.
"""

import time

from PySide6.QtCore import Property, QObject, QTimer, Signal, Slot
from PySide6.QtSerialPort import QSerialPort, QSerialPortInfo

import fpga_job
from serial_codec import Reply, ReplyParser, Timing, encodeRequest

DEFAULT_BAUD = 115200     # uartConst.vhd CLKS_PER_BIT = 434 at 50 MHz
REPLY_TIMEOUT_MS = 1000   # a reply takes 1.4 ms on the wire (8-byte frame) up to 43 ms (128-bit, 50 bytes)
TIMING_TIMEOUT_MS = 100   # the timing frame follows the result frame by ~0.9 ms on the wire


class SerialBackend(QObject):
    """Owns one QSerialPort and at most one pending FPGA job. QML calls the slots; results
    arrive through `resultReady`, failures through `jobFailed`, log lines through `logged`."""

    portsChanged = Signal()
    connectedChanged = Signal()
    waitingChanged = Signal()
    archModeChanged = Signal()
    wordWidthChanged = Signal()
    logged = Signal(str)              # status/error line for the console
    resultReady = Signal("QVariantMap")  # fpga_job.formatResult texts
    timingReady = Signal("QVariantMap")  # fpga_job.formatTiming texts (FPGA T1, T2, laptop time)
    jobFailed = Signal(str)           # why the last job gave no result

    # === CONSTRUCTOR ===

    def __init__(self, parent=None):
        """Creates the backend with a closed port, no pending job, and fills the port list.
        No I/O on the port."""
        super().__init__(parent)
        self._port = QSerialPort(self)
        self._port.readyRead.connect(self._onReadyRead)
        self._port.errorOccurred.connect(self._onError)
        self._ports = []
        self._arch_mode = "standard"
        self._generic_width = 16
        self._parser = ReplyParser(width=self._getWordWidth())
        self._pending = None          # (func, t, width) of the request waiting for a reply
        self._awaiting_timing = False  # result frame received, timing frame still to come
        self._sent_at = 0.0           # perf_counter when the request was written
        self._laptop_s = None         # laptop round trip of the current job, seconds
        self._timer = QTimer(self)
        self._timer.setSingleShot(True)
        self._timer.timeout.connect(self._onTimeout)
        self.refreshPorts()

    # === SELECTOR ===

    def _getPorts(self):
        """Returns the port names found by the last refreshPorts() call."""
        return self._ports

    def _getConnected(self):
        """Returns True while the serial port is open."""
        return self._port.isOpen()

    def _getDefaultBaud(self):
        """Returns the baud rate the FPGA UART runs at."""
        return DEFAULT_BAUD

    def _getFuncs(self):
        """Returns the functions the FPGA job supports, in display order."""
        return list(fpga_job.INPUT_NAMES)

    def _getWaiting(self):
        """Returns True while a request waits for its reply."""
        return self._pending is not None

    def _getArchMode(self):
        """Returns the active FPGA architecture mode ("standard" or "generic")."""
        return self._arch_mode

    def _getWordWidth(self):
        """Returns the active register width in bits (16 in standard, 16/24/32/128 in generic)."""
        return 16 if self._arch_mode == "standard" else self._generic_width

    def _getValidWidths(self):
        """Returns the supported word widths in bits for the generic architecture."""
        return list(fpga_job.VALID_WIDTHS)

    def _getHwSummary(self):
        """Returns a concise hardware format summary for the header badge and exports."""
        if self._arch_mode == "standard":
            return "DE1 · Q2.14 · n = 16"
        w = self._getWordWidth()
        return f"DE1 Generic · Q2.{w - 2} · n = {w}"

    def _getFrameBytes(self):
        """Returns the UART request/reply frame length in bytes for the active word width."""
        return 3 * (self._getWordWidth() // 8) + 2

    ports = Property("QVariantList", _getPorts, notify=portsChanged)
    connected = Property(bool, _getConnected, notify=connectedChanged)
    defaultBaud = Property(int, _getDefaultBaud, constant=True)
    funcs = Property("QVariantList", _getFuncs, constant=True)
    waiting = Property(bool, _getWaiting, notify=waitingChanged)
    archMode = Property(str, _getArchMode, notify=archModeChanged)
    wordWidth = Property(int, _getWordWidth, notify=wordWidthChanged)
    validWidths = Property("QVariantList", _getValidWidths, constant=True)
    hwSummary = Property(str, _getHwSummary, notify=wordWidthChanged)
    frameBytes = Property(int, _getFrameBytes, notify=wordWidthChanged)

    @Slot(str, result=str)
    def inputName(self, func):
        """Returns the input variable name of func ("t", "a" or "w"), "" if unknown."""
        return fpga_job.INPUT_NAMES.get(func, "")

    @Slot(str, result=str)
    def inputRange(self, func):
        """Returns func's valid FPGA input range as text, "" if func is unknown."""
        try:
            return fpga_job.inputRange(func, width=self._getWordWidth())
        except ValueError:
            return ""

    @Slot(str, str, result=str)
    def inputError(self, func, text):
        """Returns "" if text is a valid FPGA input for func, else the reason."""
        try:
            return fpga_job.inputError(func, text, width=self._getWordWidth())
        except ValueError as err:
            return str(err)

    # === MUTATOR ===

    @Slot(str)
    def setArchMode(self, mode):
        """Switches between "standard" (fixed 16-bit) and "generic" (N-bit) FPGA architectures.
        Ignored while waiting for a reply or on an unknown mode."""
        if self._pending is not None:
            self.logged.emit("Cannot switch architecture while waiting for a reply.")
            return
        if mode not in ("standard", "generic") or mode == self._arch_mode:
            return
        self._arch_mode = mode
        self._parser = ReplyParser(width=self._getWordWidth())
        self.archModeChanged.emit()
        self.wordWidthChanged.emit()
        self.logged.emit(f"Architecture: {self._getHwSummary()} ({self._getFrameBytes()}-byte frames).")

    @Slot(int)
    def setWordWidth(self, width):
        """Sets the generic-mode word width (16, 24, 32 or 128 bits). Ignored while waiting for a
        reply or on an unsupported width."""
        if self._pending is not None:
            self.logged.emit("Cannot switch word width while waiting for a reply.")
            return
        if width not in fpga_job.VALID_WIDTHS or width == self._generic_width:
            return
        self._generic_width = width
        if self._arch_mode == "generic":
            self._parser = ReplyParser(width=width)
            self.wordWidthChanged.emit()
            self.logged.emit(f"Architecture: {self._getHwSummary()} ({self._getFrameBytes()}-byte frames).")

    @Slot()
    def refreshPorts(self):
        """Rescans the system serial ports and emits portsChanged."""
        self._ports = [info.portName() for info in QSerialPortInfo.availablePorts()]
        self.portsChanged.emit()

    @Slot(str, int)
    def openPort(self, name, baud):
        """Opens `name` at `baud`, 8N1, no flow control. Logs the result; emits connectedChanged.

        Closes any port already open first.
        """
        if self._port.isOpen():
            self.closePort()
        if not name:
            self.logged.emit("No port selected.")
            return
        self._port.setPortName(name)
        self._port.setBaudRate(baud)
        self._port.setDataBits(QSerialPort.DataBits.Data8)
        self._port.setParity(QSerialPort.Parity.NoParity)
        self._port.setStopBits(QSerialPort.StopBits.OneStop)
        self._port.setFlowControl(QSerialPort.FlowControl.NoFlowControl)
        if self._port.open(QSerialPort.OpenModeFlag.ReadWrite):
            self._parser = ReplyParser(width=self._getWordWidth())
            self.logged.emit(f"Opened {name} @ {baud} 8N1.")
        else:
            self.logged.emit(f"Cannot open {name}: {self._port.errorString()}")
        self.connectedChanged.emit()

    @Slot()
    def closePort(self):
        """Closes the port if open, drops any pending job. Logs it, emits connectedChanged."""
        if self._port.isOpen():
            name = self._port.portName()
            self._port.close()
            self.logged.emit(f"Closed {name}.")
        self._finishJob()
        self.connectedChanged.emit()

    @Slot(str, str)
    def startJob(self, func, t_text):
        """Checks the input, sends one request frame for func(t) and waits for the reply.

        Refused (jobFailed + log, nothing sent) when the port is closed or the input is not a
        valid FPGA input. A new job replaces a pending one. The reply, or a timeout after
        REPLY_TIMEOUT_MS, ends the job.
        """
        if not self._port.isOpen():
            self._fail("Not connected.")
            return
        reason = self.inputError(func, t_text)
        if reason:
            self._fail(f"Not sent: {reason}.")
            return
        width = self._getWordWidth()
        t = fpga_job.parseInput(t_text, width)
        frame = encodeRequest(*fpga_job.startValues(func, t, width=width), width=width)
        self._sent_at = time.perf_counter()
        self._port.write(frame)
        self._pending = (func, t, width)
        self._awaiting_timing = False
        self._laptop_s = None
        self.waitingChanged.emit()
        self._timer.start(REPLY_TIMEOUT_MS)
        self.logged.emit(f"TX {func}({fpga_job.INPUT_NAMES[func]} = {t:g}): {frame.hex(' ').upper()}")

    # === EVENT HANDLER ===

    def _onReadyRead(self):
        """Reads every pending byte, logs it as hex and handles each complete frame: a result
        frame emits resultReady (or jobFailed when the FPGA rejected the request) and then waits
        up to TIMING_TIMEOUT_MS for the timing frame; the timing frame emits timingReady and
        ends the job. The laptop round trip is stamped when the result frame is read."""
        arrived = time.perf_counter()
        data = bytes(self._port.readAll().data())
        if not data:
            return
        self.logged.emit(f"RX {data.hex(' ').upper()}")
        for frame in self._parser.feed(data):
            if isinstance(frame, Timing):
                self._onTiming(frame)
            else:
                self._onResult(frame, arrived)

    def _onResult(self, reply: Reply, arrived: float):
        """Handles one result frame read at perf_counter time `arrived`: evaluates it, emits
        resultReady, and keeps the job open for the timing frame. A rejected request or a
        failed evaluation ends the job (no timing frame follows a bad request)."""
        if self._pending is None or self._awaiting_timing:
            self.logged.emit("Reply without a request: ignored.")
            return
        func, t, width = self._pending
        self._laptop_s = arrived - self._sent_at
        try:
            res = fpga_job.evaluate(func, t, reply, width=width)
        except ValueError as err:
            self._finishJob()
            self._fail(f"{err}.")
            return
        self.resultReady.emit(fpga_job.formatResult(func, t, res, width=width))
        self._awaiting_timing = True
        self._timer.start(TIMING_TIMEOUT_MS)

    def _onTiming(self, timing: Timing):
        """Handles one timing frame: emits timingReady with the FPGA counters and the laptop
        round trip, and ends the job. Ignored (logged) when no result frame came before it."""
        if not self._awaiting_timing:
            self.logged.emit("Timing frame without a result: ignored.")
            return
        self.timingReady.emit(fpga_job.formatTiming(timing, self._laptop_s))
        self._finishJob()

    def _onTimeout(self):
        """Ends the pending job on timeout: before the result frame it fails with "No reply";
        after it, the timing frame is missing, so timingReady carries the laptop time only."""
        if self._pending is None:
            return
        if self._awaiting_timing:
            self.timingReady.emit(fpga_job.formatTiming(None, self._laptop_s))
            self._finishJob()
            self.logged.emit(f"No timing frame within {TIMING_TIMEOUT_MS} ms.")
            return
        self._finishJob()
        self._fail(f"No reply from the FPGA within {REPLY_TIMEOUT_MS} ms.")

    def _onError(self, error):
        """Logs a serial error. On resource errors (cable pulled) closes the port."""
        if error == QSerialPort.SerialPortError.NoError:
            return
        self.logged.emit(f"Serial error: {self._port.errorString()}")
        if error == QSerialPort.SerialPortError.ResourceError:
            self.closePort()

    # === HELPERS ===

    def _finishJob(self):
        """Clears the pending job and stops the reply timer; emits waitingChanged if a job
        was pending."""
        self._timer.stop()
        self._awaiting_timing = False
        if self._pending is not None:
            self._pending = None
            self.waitingChanged.emit()

    def _fail(self, reason):
        """Logs reason and emits jobFailed(reason)."""
        self.logged.emit(reason)
        self.jobFailed.emit(reason)
