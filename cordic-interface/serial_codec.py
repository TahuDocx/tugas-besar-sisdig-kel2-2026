"""Pure byte codec between the GUI and the FPGA UART (no Qt, no I/O).

Two protocols:
- Test protocol (encodeT/decodeRx): t as ASCII text plus a line end; RX shown as text.
- Frame protocol (encodeRequest/decodeReply/ReplyParser): binary frames of 8/11/14/50 bytes
  for register widths 16/24/32/128 bits (default 16-bit Q2.14; 128-bit is Q2.126).
  Request: header (0xA0 rotation, 0xA1 vectoring), X0, Y0, Z0, checksum.
  Reply:   header (0xB0 ok, 0xBE bad request checksum), Xn, Yn, Zn, checksum.
  Values are Q2.(width-2) two's complement, high byte first; checksum = XOR of all preceding bytes.
"""

import math
from dataclasses import dataclass
from fractions import Fraction

# === FRAME CONSTANTS ===

FRAC_BITS = 14                                  # Q2.14: 14 fraction bits
WORD_BITS = 16                                  # default register width on the FPGA
VALID_WIDTHS = (16, 24, 32, 128)                # supported FPGA register widths
FRAME_LEN = 8                                   # header + 3 words + checksum (16-bit)
REQ_HEADERS = {"rotation": 0xA0, "vectoring": 0xA1}
REPLY_OK = 0xB0
REPLY_BAD = 0xBE
REPLY_TIME = 0xB1                               # timing frame, sent after an OK result frame
TIME_FRAME_LEN = 10                             # header + T1 (4 bytes) + T2 (4 bytes) + checksum
TIME_BYTES = 4                                  # each counter is a 32-bit unsigned count


@dataclass(frozen=True)
class Timing:
    """The two FPGA counters of one job, in 50 MHz clock cycles (unsigned 32-bit).
    t1 = first bit of the request to the last bit of Zn in the result frame; t2 = FSM Start to
    Done. Seconds = clocks / 50e6 (done in fpga_job)."""
    t1: int
    t2: int


@dataclass(frozen=True)
class Reply:
    """One decoded FPGA reply. ok is False for a REPLY_BAD frame (the FPGA rejected the request
    checksum; xn/yn/zn are then 0). xn/yn/zn are raw signed Q2.(width-2) register values:
    divide by 2**(width-2) for the real value."""
    ok: bool
    xn: int
    yn: int
    zn: int


# === WIDTH HELPERS ===

def _checkWidth(width: int) -> None:
    """Returns None if width is a supported register bit width (not a bool).
    Raises ValueError otherwise."""
    if isinstance(width, bool) or not isinstance(width, int) or width not in VALID_WIDTHS:
        raise ValueError(f"unsupported width {width!r}, expected one of {VALID_WIDTHS}")


def frameLen(width: int = WORD_BITS) -> int:
    """Returns the request/reply frame byte length for width (8, 11, 14, or 50).
    Raises ValueError on an unsupported width. No side effects."""
    _checkWidth(width)
    return 3 * (width // 8) + 2


# === LINE ENDS ===

LINE_ENDS = {"None": b"", "LF": b"\n", "CR+LF": b"\r\n"}


# === ENCODER ===

def encodeT(text: str, line_end: str) -> bytes:
    """Returns the TX bytes for input t: stripped ASCII text + the named line end.

    Raises ValueError if text is empty after stripping, is not pure ASCII, or line_end is
    not a key of LINE_ENDS. No side effects.
    """
    if line_end not in LINE_ENDS:
        raise ValueError(f"unknown line end: {line_end!r}")
    value = text.strip()
    if not value:
        raise ValueError("t is empty")
    if not value.isascii():
        raise ValueError("t must be ASCII")
    return value.encode("ascii") + LINE_ENDS[line_end]


# === DECODER ===

def decodeRx(data: bytes) -> str:
    """Returns console text for received bytes: printable ASCII, LF and TAB as-is, CR dropped,
    every other byte as <HH> uppercase hex. Stateless, so chunk splits do not matter.
    """
    out = []
    for byte in data:
        if 0x20 <= byte <= 0x7E or byte in (0x09, 0x0A):
            out.append(chr(byte))
        elif byte != 0x0D:
            out.append(f"<{byte:02X}>")
    return "".join(out)


# === FRAME ENCODER ===

def toQ(value, width: int = WORD_BITS) -> int:
    """Returns value as a raw signed Q2.(width-2) int, rounded half up (floor(v * 2^(width-2) + 0.5),
    the same rounding as cordic.jsRound, so FPGA results stay bit-exact with cordic-sim-py).
    value is a float, int, Decimal or numeric str; the arithmetic is exact (Fraction), so a
    128-bit word keeps every digit of a Decimal/str (a float only carries its 53 bits).
    Raises ValueError if width is unsupported, value is not a finite number, or the rounded
    result is outside [-2^(width-1), 2^(width-1) - 1]. No side effects."""
    _checkWidth(width)
    try:
        exact = Fraction(value)                  # exact for float, int, Decimal, str
    except (ValueError, OverflowError, TypeError, ZeroDivisionError):
        raise ValueError(f"value must be a finite number: {value!r}") from None
    frac = width - 2
    raw = math.floor(exact * (1 << frac) + Fraction(1, 2))
    lo, hi = -(1 << (width - 1)), (1 << (width - 1)) - 1
    if not lo <= raw <= hi:
        raise ValueError(f"{value!r} is outside Q2.{frac} (-2 .. 2 - 2^-{frac})")
    return raw


def checksum(data: bytes) -> int:
    """Returns the XOR of all bytes in data (0 for empty data). No side effects."""
    out = 0
    for byte in data:
        out ^= byte
    return out


def encodeRequest(mode: str, x0, y0, z0, width: int = WORD_BITS) -> bytes:
    """Returns the request frame for width: REQ_HEADERS[mode], toQ(x0), toQ(y0), toQ(z0) as
    width-bit two's complement high byte first, then checksum of all preceding bytes.
    Raises ValueError on an unsupported width, unknown mode, or a value toQ rejects.
    No side effects."""
    _checkWidth(width)
    if mode not in REQ_HEADERS:
        raise ValueError(f"unknown mode {mode!r}, expected one of {tuple(REQ_HEADERS)}")
    w_bytes = width // 8
    body = bytes([REQ_HEADERS[mode]])
    for value in (x0, y0, z0):
        body += toQ(value, width=width).to_bytes(w_bytes, "big", signed=True)
    return body + bytes([checksum(body)])


# === FRAME DECODER ===

def decodeReply(frame: bytes, width: int = WORD_BITS) -> Reply:
    """Returns the Reply for one complete reply frame of the given register width.
    Raises ValueError if width is unsupported, frame is not frameLen(width) bytes, its header
    is not REPLY_OK or REPLY_BAD, or its checksum does not match. No side effects."""
    _checkWidth(width)
    expected_len = frameLen(width)
    if len(frame) != expected_len:
        raise ValueError(f"reply must be {expected_len} bytes, got {len(frame)}")
    if frame[0] not in (REPLY_OK, REPLY_BAD):
        raise ValueError(f"unknown reply header 0x{frame[0]:02X}")
    if checksum(frame[:-1]) != frame[-1]:
        raise ValueError("reply checksum mismatch")
    w_bytes = width // 8
    words = [
        int.from_bytes(frame[1 + k * w_bytes:1 + (k + 1) * w_bytes], "big", signed=True)
        for k in range(3)
    ]
    return Reply(frame[0] == REPLY_OK, *words)


def decodeTiming(frame: bytes) -> Timing:
    """Returns the Timing for one complete timing frame: header REPLY_TIME, T1 and T2 as
    4-byte unsigned big endian, checksum of bytes 0..8.
    Raises ValueError if frame is not TIME_FRAME_LEN bytes, its header is not REPLY_TIME, or its
    checksum does not match. No side effects."""
    if len(frame) != TIME_FRAME_LEN:
        raise ValueError(f"timing frame must be {TIME_FRAME_LEN} bytes, got {len(frame)}")
    if frame[0] != REPLY_TIME:
        raise ValueError(f"unknown timing header 0x{frame[0]:02X}")
    if checksum(frame[:-1]) != frame[-1]:
        raise ValueError("timing checksum mismatch")
    t1 = int.from_bytes(frame[1:1 + TIME_BYTES], "big")
    t2 = int.from_bytes(frame[1 + TIME_BYTES:1 + 2 * TIME_BYTES], "big")
    return Timing(t1, t2)


class ReplyParser:
    """Stream parser for reply frames: feed it RX chunks of any size, get whole Replies (result
    frames) and Timings (timing frames) back, in arrival order.

    Resyncs by itself: bytes before a reply header are skipped, and a frame with a bad
    checksum drops only its header byte, so a real frame that starts inside it is still found.
    """

    # === CONSTRUCTOR ===

    def __init__(self, width: int = WORD_BITS):
        """Creates a parser with an empty buffer for frames of register width.
        Raises ValueError on an unsupported width. No I/O."""
        _checkWidth(width)
        self._width = width
        rlen = frameLen(width)
        self._lengths = {REPLY_OK: rlen, REPLY_BAD: rlen, REPLY_TIME: TIME_FRAME_LEN}
        self._buf = bytearray()

    # === MUTATOR ===

    def feed(self, data: bytes) -> list:
        """Appends data to the buffer and returns every valid Reply or Timing completed by it,
        in order. Bytes that cannot start or belong to a valid frame are dropped; an incomplete
        frame stays in the buffer for the next call."""
        self._buf += data
        out = []
        while True:
            start = next((k for k, b in enumerate(self._buf) if b in self._lengths), None)
            if start is None:                    # no header anywhere: all junk
                self._buf.clear()
                return out
            del self._buf[:start]
            length = self._lengths[self._buf[0]]
            if len(self._buf) < length:         # header found, frame not complete yet
                return out
            try:
                if self._buf[0] == REPLY_TIME:
                    out.append(decodeTiming(bytes(self._buf[:length])))
                else:
                    out.append(decodeReply(bytes(self._buf[:length]), width=self._width))
                del self._buf[:length]
            except ValueError:                   # false header: drop it, rescan after it
                del self._buf[:1]


# frame length by header byte for the default 16-bit width
_FRAME_LENGTHS = {REPLY_OK: FRAME_LEN, REPLY_BAD: FRAME_LEN, REPLY_TIME: TIME_FRAME_LEN}
