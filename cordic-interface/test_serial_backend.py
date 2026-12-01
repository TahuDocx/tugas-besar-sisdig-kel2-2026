"""Tests for serial_backend with a fake FPGA instead of a QSerialPort (no board needed).

The fake port records what the backend writes and hands back bytes the test queues. Reply frames
are built here from fpga_job.modelRegisters and serial_codec.checksum, so the test does not use
the code under test to make its input.
"""

import time
from decimal import Decimal
import unittest

from PySide6.QtCore import QCoreApplication

import fpga_job
from serial_backend import TIMING_TIMEOUT_MS, SerialBackend
from serial_codec import REPLY_BAD, REPLY_OK, REPLY_TIME, checksum, toQ

APP = QCoreApplication.instance() or QCoreApplication([])


class FakePort:
    """Stands in for QSerialPort: open, records writes, returns queued bytes from readAll()."""

    def __init__(self):
        self.written = []
        self.incoming = b""

    def isOpen(self):
        return True

    def write(self, data):
        self.written.append(bytes(data))

    def readAll(self):
        out, self.incoming = self.incoming, b""
        return _Bytes(out)

    def portName(self):
        return "FAKE"

    def errorString(self):
        return ""


class _Bytes:
    """Mimics the QByteArray .data() the backend calls."""

    def __init__(self, raw):
        self._raw = raw

    def data(self):
        return self._raw


def _frame(header, words, width=16):
    """Returns a reply frame: header, three signed `width`-bit words, XOR checksum."""
    nbytes = width // 8
    mask = (1 << width) - 1
    body = bytes([header])
    for w in words:
        body += (w & mask).to_bytes(nbytes, "big")
    return body + bytes([checksum(body)])


def _timing(t1, t2):
    """Returns a 10-byte timing frame for T1 and T2 clocks."""
    body = bytes([REPLY_TIME]) + t1.to_bytes(4, "big") + t2.to_bytes(4, "big")
    return body + bytes([checksum(body)])


def _pump(ms):
    """Runs the Qt event loop for ms milliseconds so QTimer timeouts fire."""
    end = time.perf_counter() + ms / 1000
    while time.perf_counter() < end:
        APP.processEvents()
        time.sleep(0.002)


class BackendTimingTest(unittest.TestCase):
    def setUp(self):
        self.be = SerialBackend()
        self.port = FakePort()
        self.be._port = self.port
        self.results, self.timings, self.failures = [], [], []
        self.be.resultReady.connect(self.results.append)
        self.be.timingReady.connect(self.timings.append)
        self.be.jobFailed.connect(self.failures.append)
        regs = fpga_job.modelRegisters("cosh", 0.5)
        self.ok_frame = _frame(REPLY_OK, regs)

    def _feed(self, data):
        self.port.incoming = data
        self.be._onReadyRead()

    def test_result_then_timing_ends_the_job(self):
        self.be.startJob("cosh", "0.5")
        self.assertTrue(self.be.waiting)
        self._feed(self.ok_frame)
        self.assertEqual(len(self.results), 1)
        self.assertEqual(self.timings, [])
        self.assertTrue(self.be.waiting)               # job stays open for the timing frame
        self._feed(_timing(64924, 17))
        self.assertEqual(len(self.timings), 1)
        self.assertEqual(self.timings[0]["t1"], "1.3 ms (64924 clocks)")
        self.assertEqual(self.timings[0]["t2"], "340 ns (17 clocks)")
        self.assertNotEqual(self.timings[0]["laptop"], "n/a")
        self.assertFalse(self.be.waiting)

    def test_result_and_timing_in_one_chunk(self):
        self.be.startJob("cosh", "0.5")
        self._feed(self.ok_frame + _timing(64924, 17))
        self.assertEqual((len(self.results), len(self.timings)), (1, 1))
        self.assertFalse(self.be.waiting)

    def test_missing_timing_frame_times_out_with_laptop_time_only(self):
        self.be.startJob("cosh", "0.5")
        self._feed(self.ok_frame)
        _pump(TIMING_TIMEOUT_MS + 80)
        self.assertEqual(len(self.timings), 1)
        self.assertEqual((self.timings[0]["t1"], self.timings[0]["t2"]), ("n/a", "n/a"))
        self.assertNotEqual(self.timings[0]["laptop"], "n/a")
        self.assertFalse(self.be.waiting)

    def test_rejected_request_gets_no_timing_wait(self):
        self.be.startJob("cosh", "0.5")
        self._feed(_frame(REPLY_BAD, (0, 0, 0)))
        self.assertEqual(len(self.failures), 1)
        self.assertEqual((self.results, self.timings), ([], []))
        self.assertFalse(self.be.waiting)

    def test_timing_without_a_result_is_ignored(self):
        self.be.startJob("cosh", "0.5")
        self._feed(_timing(1, 2))
        self.assertEqual(self.timings, [])
        self.assertTrue(self.be.waiting)

    def test_new_job_clears_the_timing_state(self):
        self.be.startJob("cosh", "0.5")
        self._feed(self.ok_frame)
        self.be.startJob("cosh", "0.5")                # replaces the job waiting for timing
        self._feed(_timing(64924, 17))                 # stale timing of the first job
        self.assertEqual(self.timings, [])
        self.assertTrue(self.be.waiting)


class BackendArchitectureTest(unittest.TestCase):
    def setUp(self):
        self.be = SerialBackend()
        self.port = FakePort()
        self.be._port = self.port
        self.results, self.timings, self.failures = [], [], []
        self.be.resultReady.connect(self.results.append)
        self.be.timingReady.connect(self.timings.append)
        self.be.jobFailed.connect(self.failures.append)

    def _feed(self, data):
        self.port.incoming = data
        self.be._onReadyRead()

    def test_default_is_standard_16bit(self):
        self.assertEqual(self.be.archMode, "standard")
        self.assertEqual(self.be.wordWidth, 16)
        self.assertEqual(self.be.hwSummary, "DE1 · Q2.14 · n = 16")
        self.assertEqual(self.be.frameBytes, 8)
        self.assertEqual(self.be.validWidths, [16, 24, 32, 128])

    def test_generic_widths_16_24_32_frames_and_results(self):
        self.be.setArchMode("generic")
        self.assertEqual(self.be.archMode, "generic")

        expected = [
            (16, "DE1 Generic · Q2.14 · n = 16", 8, 33),
            (24, "DE1 Generic · Q2.22 · n = 24", 11, 49),
            (32, "DE1 Generic · Q2.30 · n = 32", 14, 65),
        ]
        for width, summary, nbytes, t2_clocks in expected:
            with self.subTest(width=width):
                self.results.clear()
                self.timings.clear()
                self.port.written.clear()

                self.be.setWordWidth(width)
                self.assertEqual(self.be.wordWidth, width)
                self.assertEqual(self.be.hwSummary, summary)
                self.assertEqual(self.be.frameBytes, nbytes)

                self.be.startJob("cosh", "0.5")
                self.assertEqual(len(self.port.written[-1]), nbytes)

                regs = fpga_job.modelRegisters("cosh", 0.5, width=width)
                self._feed(_frame(REPLY_OK, regs, width=width) + _timing(64924, t2_clocks))
                self.assertEqual(len(self.results), 1)
                self.assertTrue(self.results[0]["modelMatch"])

                digits = width // 4
                mask = (1 << width) - 1
                expected_regs = (
                    f"Xn {regs[0] & mask:0{digits}X}   "
                    f"Yn {regs[1] & mask:0{digits}X}   "
                    f"Zn {regs[2] & mask:0{digits}X}"
                )
                self.assertEqual(self.results[0]["registers"], expected_regs)
                self.assertEqual(len(self.timings), 1)
                self.assertIn(f"({t2_clocks} clocks)", self.timings[0]["t2"])
                self.assertFalse(self.be.waiting)

    def test_width_128_frames_exact_input_and_result(self):
        self.be.setArchMode("generic")
        self.be.setWordWidth(128)
        self.assertEqual(self.be.wordWidth, 128)
        self.assertEqual(self.be.hwSummary, "DE1 Generic · Q2.126 · n = 128")
        self.assertEqual(self.be.frameBytes, 50)

        # the typed decimal 0.1 (not the float 0.1) reaches the z0 word of the request frame
        self.be.startJob("sinh", "0.1")
        frame = self.port.written[-1]
        self.assertEqual(len(frame), 50)
        self.assertEqual(frame[33:49], toQ(Decimal("0.1"), width=128).to_bytes(16, "big", signed=True))
        self.assertNotEqual(frame[33:49], toQ(0.1, width=128).to_bytes(16, "big", signed=True))
        self.be._finishJob()

        self.be.startJob("cosh", "0.5")
        regs = fpga_job.modelRegisters("cosh", Decimal("0.5"), width=128)
        self._feed(_frame(REPLY_OK, regs, width=128) + _timing(2_400_000, 8 * 128 + 1))
        self.assertEqual(len(self.results), 1)
        self.assertTrue(self.results[0]["modelMatch"])
        self.assertEqual(len(self.results[0]["registers"]), 111)
        self.assertIn("(1025 clocks)", self.timings[0]["t2"])
        self.assertFalse(self.be.waiting)

    def test_width_128_input_errors_and_range(self):
        self.be.setArchMode("generic")
        self.be.setWordWidth(128)
        self.assertEqual(self.be.inputError("cosh", "0.5"), "")
        self.assertEqual(self.be.inputError("cosh", "abc"), "t is not a number")
        self.assertIn("outside the FPGA range", self.be.inputError("cosh", "1.2"))
        self.assertEqual(self.be.inputRange("cosh"), "|t| ≤ 1.1181")
        self.be.startJob("cosh", "1.2")
        self.assertEqual(self.port.written, [])
        self.assertEqual(len(self.failures), 1)

    def test_refuses_arch_or_width_change_while_waiting(self):
        self.be.setArchMode("generic")
        self.be.setWordWidth(24)
        self.be.startJob("cosh", "0.5")
        self.assertTrue(self.be.waiting)

        self.be.setArchMode("standard")
        self.be.setWordWidth(32)
        self.assertEqual(self.be.archMode, "generic")
        self.assertEqual(self.be.wordWidth, 24)
        self.assertEqual(self.be.frameBytes, 11)

    def test_switch_back_to_standard_restores_16bit(self):
        self.be.setArchMode("generic")
        self.be.setWordWidth(32)
        self.assertEqual((self.be.wordWidth, self.be.frameBytes), (32, 14))

        self.be.setArchMode("standard")
        self.assertEqual(self.be.archMode, "standard")
        self.assertEqual(self.be.wordWidth, 16)
        self.assertEqual(self.be.frameBytes, 8)
        self.assertEqual(self.be.hwSummary, "DE1 · Q2.14 · n = 16")


if __name__ == "__main__":
    unittest.main()
