"""Tests for serial_codec: t -> TX bytes, RX bytes -> console text, and the binary frames.

Frame vectors were computed with a tool (floor(v * 2^14 + 0.5), XOR checksum), see
PLAN-frame-format.md; the same bytes drive the VHDL frameRx_tb.
"""

import math
import unittest

from serial_codec import (LINE_ENDS, REPLY_BAD, REPLY_OK, REPLY_TIME, TIME_FRAME_LEN,
                          VALID_WIDTHS, Reply, ReplyParser, Timing, checksum, decodeReply,
                          decodeRx, decodeTiming, encodeRequest, encodeT, frameLen, toQ)

INV_K = 19784 / 2 ** 14          # 1/K for n = 16, exactly representable in Q2.14
REQ_COSH = bytes.fromhex("A04D480000200085")       # rotation 1/K, 0, 0.5
REQ_ATANH = bytes.fromhex("A14000E000000001")      # vectoring 1, -0.5, 0
REQ_LN = bytes.fromhex("A16000E000000021")         # vectoring 1.5, -0.5, 0
REPLY_GOOD = bytes.fromhex("B04D48FFFF800035")     # ok, Xn 0x4D48, Yn -1, Zn -32768
REPLY_REJECT = bytes.fromhex("BE000000000000BE")   # bad request checksum
TIME_GOOD = bytes.fromhex("B10000FD8400000011D9")  # timing: T1 = 64900, T2 = 17 clocks
TIME_MAX = bytes.fromhex("B1FFFFFFFF00000000B1")   # timing: T1 = 2^32 - 1, T2 = 0


class EncodeTTest(unittest.TestCase):
    def test_plain_number_gets_lf(self):
        self.assertEqual(encodeT("0.5", "LF"), b"0.5\n")

    def test_crlf(self):
        self.assertEqual(encodeT("1.25", "CR+LF"), b"1.25\r\n")

    def test_no_line_end(self):
        self.assertEqual(encodeT("-3", "None"), b"-3")

    def test_surrounding_whitespace_stripped(self):
        self.assertEqual(encodeT("  0.75 \t", "LF"), b"0.75\n")

    def test_empty_rejected(self):
        with self.assertRaises(ValueError):
            encodeT("   ", "LF")

    def test_non_ascii_rejected(self):
        with self.assertRaises(ValueError):
            encodeT("0,5°", "LF")

    def test_unknown_line_end_rejected(self):
        with self.assertRaises(ValueError):
            encodeT("1", "CR")

    def test_line_end_names_exported(self):
        self.assertEqual(list(LINE_ENDS), ["None", "LF", "CR+LF"])


class DecodeRxTest(unittest.TestCase):
    def test_printable_ascii_passes(self):
        self.assertEqual(decodeRx(b"cosh=1.1276"), "cosh=1.1276")

    def test_lf_and_tab_kept(self):
        self.assertEqual(decodeRx(b"a\tb\n"), "a\tb\n")

    def test_cr_dropped(self):
        self.assertEqual(decodeRx(b"ok\r\n"), "ok\n")

    def test_control_and_high_bytes_shown_as_hex(self):
        self.assertEqual(decodeRx(b"\x00A\x7f\xff"), "<00>A<7F><FF>")

    def test_empty(self):
        self.assertEqual(decodeRx(b""), "")


class ToQTest(unittest.TestCase):
    def test_exact_values(self):
        self.assertEqual(toQ(0.5), 8192)
        self.assertEqual(toQ(-0.5), -8192)
        self.assertEqual(toQ(INV_K), 19784)

    def test_range_ends(self):
        self.assertEqual(toQ(-2.0), -32768)
        self.assertEqual(toQ(2 - 2 ** -14), 32767)

    def test_rounds_half_up(self):
        self.assertEqual(toQ(2 ** -15), 1)       # +0.5 LSB -> up
        self.assertEqual(toQ(-(2 ** -15)), 0)    # -0.5 LSB -> up (toward +inf)

    def test_out_of_range_rejected(self):
        for v in (2.0, -2.0 - 2 ** -14, 10.0):
            with self.assertRaises(ValueError, msg=v):
                toQ(v)

    def test_non_finite_rejected(self):
        for v in (math.inf, -math.inf, math.nan):
            with self.assertRaises(ValueError, msg=v):
                toQ(v)


class ChecksumTest(unittest.TestCase):
    def test_xor_of_bytes(self):
        self.assertEqual(checksum(REQ_COSH[:7]), 0x85)
        self.assertEqual(checksum(bytes([0xFF, 0x0F])), 0xF0)

    def test_empty_is_zero(self):
        self.assertEqual(checksum(b""), 0)


class EncodeRequestTest(unittest.TestCase):
    def test_rotation_cosh(self):
        self.assertEqual(encodeRequest("rotation", INV_K, 0, 0.5), REQ_COSH)

    def test_vectoring_negative_word(self):
        self.assertEqual(encodeRequest("vectoring", 1, -0.5, 0), REQ_ATANH)
        self.assertEqual(encodeRequest("vectoring", 1.5, -0.5, 0), REQ_LN)

    def test_length_and_checksum(self):
        frame = encodeRequest("rotation", 0.1, -0.2, 1.1)
        self.assertEqual(len(frame), 8)
        self.assertEqual(checksum(frame[:7]), frame[7])

    def test_unknown_mode_rejected(self):
        with self.assertRaises(ValueError):
            encodeRequest("circular", 1, 0, 0)

    def test_out_of_range_value_rejected(self):
        with self.assertRaises(ValueError):
            encodeRequest("vectoring", 2.0, 0, 0)   # ln w = 1: X0 = w + 1 overflows Q2.14


class DecodeReplyTest(unittest.TestCase):
    def test_ok_frame_signed_words(self):
        self.assertEqual(decodeReply(REPLY_GOOD), Reply(ok=True, xn=19784, yn=-1, zn=-32768))

    def test_bad_frame(self):
        self.assertEqual(decodeReply(REPLY_REJECT), Reply(ok=False, xn=0, yn=0, zn=0))

    def test_wrong_length_rejected(self):
        for frame in (REPLY_GOOD[:7], REPLY_GOOD + b"\x00"):
            with self.assertRaises(ValueError):
                decodeReply(frame)

    def test_unknown_header_rejected(self):
        frame = bytes([0xA0]) + REPLY_GOOD[1:7]
        with self.assertRaises(ValueError):
            decodeReply(frame + bytes([checksum(frame)]))

    def test_bad_checksum_rejected(self):
        with self.assertRaises(ValueError):
            decodeReply(REPLY_GOOD[:7] + bytes([REPLY_GOOD[7] ^ 1]))

    def test_header_constants(self):
        self.assertEqual((REPLY_OK, REPLY_BAD), (0xB0, 0xBE))


class DecodeTimingTest(unittest.TestCase):
    def test_good_frame(self):
        self.assertEqual(decodeTiming(TIME_GOOD), Timing(t1=64900, t2=17))

    def test_unsigned_32_bit(self):
        self.assertEqual(decodeTiming(TIME_MAX), Timing(t1=2 ** 32 - 1, t2=0))

    def test_wrong_length_rejected(self):
        for frame in (TIME_GOOD[:9], TIME_GOOD + b"\x00"):
            with self.assertRaises(ValueError):
                decodeTiming(frame)

    def test_wrong_header_rejected(self):
        frame = bytes([REPLY_OK]) + TIME_GOOD[1:9]
        with self.assertRaises(ValueError):
            decodeTiming(frame + bytes([checksum(frame)]))

    def test_bad_checksum_rejected(self):
        with self.assertRaises(ValueError):
            decodeTiming(TIME_GOOD[:9] + bytes([TIME_GOOD[9] ^ 1]))

    def test_constants(self):
        self.assertEqual((REPLY_TIME, TIME_FRAME_LEN), (0xB1, 10))


class ReplyParserTimingTest(unittest.TestCase):
    def test_result_then_timing_in_order(self):
        out = ReplyParser().feed(REPLY_GOOD + TIME_GOOD)
        self.assertEqual(out, [decodeReply(REPLY_GOOD), decodeTiming(TIME_GOOD)])

    def test_timing_split_across_chunks(self):
        p = ReplyParser()
        self.assertEqual(p.feed(TIME_GOOD[:4]), [])
        self.assertEqual(p.feed(TIME_GOOD[4:9]), [])
        self.assertEqual(p.feed(TIME_GOOD[9:]), [Timing(64900, 17)])

    def test_result_split_then_timing_in_same_chunk(self):
        p = ReplyParser()
        self.assertEqual(p.feed(REPLY_GOOD[:5]), [])
        self.assertEqual(p.feed(REPLY_GOOD[5:] + TIME_GOOD),
                         [decodeReply(REPLY_GOOD), decodeTiming(TIME_GOOD)])

    def test_corrupt_timing_skipped_then_next_found(self):
        corrupt = TIME_GOOD[:9] + bytes([TIME_GOOD[9] ^ 1])
        self.assertEqual(ReplyParser().feed(corrupt + REPLY_REJECT), [decodeReply(REPLY_REJECT)])

    def test_timing_header_byte_inside_result_data(self):
        # a result frame whose data holds 0xB1: the real header comes first, so it is not
        # mistaken for a timing frame
        body = bytes([REPLY_OK, 0xB1, 0x00, 0x00, 0x00, 0x00, 0x00])
        frame = body + bytes([checksum(body)])
        self.assertEqual(ReplyParser().feed(frame), [decodeReply(frame)])


class ReplyParserTest(unittest.TestCase):
    def test_one_frame(self):
        self.assertEqual(ReplyParser().feed(REPLY_GOOD), [decodeReply(REPLY_GOOD)])

    def test_frame_split_across_chunks(self):
        p = ReplyParser()
        self.assertEqual(p.feed(REPLY_GOOD[:3]), [])
        self.assertEqual(p.feed(REPLY_GOOD[3:7]), [])
        self.assertEqual(p.feed(REPLY_GOOD[7:]), [decodeReply(REPLY_GOOD)])

    def test_two_frames_in_one_chunk(self):
        out = ReplyParser().feed(REPLY_GOOD + REPLY_REJECT)
        self.assertEqual(out, [decodeReply(REPLY_GOOD), decodeReply(REPLY_REJECT)])

    def test_junk_before_header_skipped(self):
        self.assertEqual(ReplyParser().feed(bytes.fromhex("0012FF") + REPLY_GOOD),
                         [decodeReply(REPLY_GOOD)])

    def test_corrupt_frame_skipped_then_next_found(self):
        corrupt = REPLY_GOOD[:7] + bytes([REPLY_GOOD[7] ^ 1])
        self.assertEqual(ReplyParser().feed(corrupt + REPLY_REJECT),
                         [decodeReply(REPLY_REJECT)])

    def test_real_frame_starting_inside_a_false_header(self):
        # a lost byte: 0xB0 then a real frame starting 2 bytes later; the false start
        # fails its checksum, so only its header byte is dropped and the real frame is found
        stream = bytes([REPLY_OK, 0x11]) + REPLY_REJECT
        self.assertEqual(ReplyParser().feed(stream), [decodeReply(REPLY_REJECT)])

    def test_incomplete_frame_kept(self):
        p = ReplyParser()
        self.assertEqual(p.feed(REPLY_GOOD[:7]), [])
        self.assertEqual(p.feed(b""), [])
        self.assertEqual(p.feed(REPLY_GOOD[7:]), [decodeReply(REPLY_GOOD)])


class WidthSupportTest(unittest.TestCase):
    def _buildReply(self, header, words, width):
        w_bytes = width // 8
        body = bytes([header]) + b"".join(w.to_bytes(w_bytes, "big", signed=True) for w in words)
        return body + bytes([checksum(body)])

    def test_valid_widths_and_frame_len(self):
        self.assertEqual(VALID_WIDTHS, (16, 24, 32, 128))
        self.assertEqual(frameLen(), 8)
        self.assertEqual(frameLen(16), 8)
        self.assertEqual(frameLen(24), 11)
        self.assertEqual(frameLen(32), 14)
        self.assertEqual(frameLen(128), 50)

    def test_invalid_width_rejected(self):
        for bad in (8, 20, 48, 0, -16, True, False, "16", 16.0):
            with self.assertRaises(ValueError, msg=bad):
                frameLen(bad)
            with self.assertRaises(ValueError, msg=bad):
                toQ(0.5, width=bad)
            with self.assertRaises(ValueError, msg=bad):
                encodeRequest("rotation", 0.5, 0.0, 0.0, width=bad)
            with self.assertRaises(ValueError, msg=bad):
                decodeReply(REPLY_GOOD, width=bad)
            with self.assertRaises(ValueError, msg=bad):
                ReplyParser(width=bad)

    def test_to_q_24_and_32(self):
        for width in (24, 32):
            frac = width - 2
            scale = 1 << frac
            self.assertEqual(toQ(0.5, width=width), scale // 2)
            self.assertEqual(toQ(-0.5, width=width), -(scale // 2))
            self.assertEqual(toQ(-2.0, width=width), -(1 << (width - 1)))
            self.assertEqual(toQ(2.0 - 2.0 ** -frac, width=width), (1 << (width - 1)) - 1)
            self.assertEqual(toQ(2.0 ** -(frac + 1), width=width), 1)
            self.assertEqual(toQ(-(2.0 ** -(frac + 1)), width=width), 0)
            for out_v in (2.0, -2.0 - 2.0 ** -frac):
                with self.assertRaises(ValueError, msg=(width, out_v)):
                    toQ(out_v, width=width)

    def test_encode_and_decode_round_trip_24_and_32(self):
        for width in (24, 32):
            vals = (1.207497067, -0.5, 0.125)
            req = encodeRequest("rotation", *vals, width=width)
            self.assertEqual(len(req), frameLen(width))
            self.assertEqual(req[0], 0xA0)
            self.assertEqual(checksum(req[:-1]), req[-1])
            qvals = [toQ(v, width=width) for v in vals]
            ok_frame = self._buildReply(REPLY_OK, qvals, width)
            self.assertEqual(decodeReply(ok_frame, width=width), Reply(True, *qvals))
            bad_frame = self._buildReply(REPLY_BAD, (0, 0, 0), width)
            self.assertEqual(decodeReply(bad_frame, width=width), Reply(False, 0, 0, 0))

    def test_decode_reply_errors_24_and_32(self):
        for width in (24, 32):
            frame = self._buildReply(REPLY_OK, (100000, -200000, 300000), width)
            with self.assertRaises(ValueError):
                decodeReply(frame[:-1], width=width)
            with self.assertRaises(ValueError):
                decodeReply(frame + b"\x00", width=width)
            with self.assertRaises(ValueError):
                decodeReply(frame[:-1] + bytes([frame[-1] ^ 1]), width=width)

    def test_reply_parser_chunking_resync_and_timing_interleave(self):
        for width in (24, 32):
            vals = (123456, -654321, -(1 << (width - 1)))
            ok_frame = self._buildReply(REPLY_OK, vals, width)
            bad_frame = self._buildReply(REPLY_BAD, (0, 0, 0), width)
            corrupt = ok_frame[:-1] + bytes([ok_frame[-1] ^ 1])
            p = ReplyParser(width=width)
            self.assertEqual(p.feed(b"\x00\x55" + ok_frame[:5]), [])
            self.assertEqual(p.feed(ok_frame[5:] + TIME_GOOD[:4]), [Reply(True, *vals)])
            self.assertEqual(
                p.feed(TIME_GOOD[4:] + corrupt + bad_frame),
                [decodeTiming(TIME_GOOD), Reply(False, 0, 0, 0)],
            )

    def test_reply_parser_false_header_inside_frame_24_and_32(self):
        for width in (24, 32):
            ok_frame = self._buildReply(REPLY_OK, (1, -2, 3), width)
            stream = bytes([REPLY_OK, 0x11, 0x22]) + ok_frame
            self.assertEqual(ReplyParser(width=width).feed(stream), [Reply(True, 1, -2, 3)])


class Width128Test(unittest.TestCase):
    """128-bit frames (Q2.126, 50 bytes): values beyond float64 stay exact."""

    def test_to_q_exact_beyond_float_precision(self):
        # 0.5 and -1 are exact binary fractions: raw = value * 2^126
        self.assertEqual(toQ(0.5, width=128), 1 << 125)
        self.assertEqual(toQ(-1.0, width=128), -(1 << 126))
        self.assertEqual(toQ(-2.0, width=128), -(1 << 127))
        # a Decimal/str keeps all digits: 0.1 * 2^126 rounded half up, computed with fractions
        from fractions import Fraction
        want = (Fraction(1, 10) * 2 ** 126 + Fraction(1, 2)).__floor__()
        self.assertEqual(toQ("0.1", width=128), want)
        # the float 0.1 is a different (binary) number: it must differ from the decimal 0.1
        self.assertNotEqual(toQ(0.1, width=128), want)
        self.assertEqual(toQ(0.1, width=128), (Fraction(0.1) * 2 ** 126 + Fraction(1, 2)).__floor__())

    def test_to_q_range_128(self):
        self.assertEqual(toQ("1.99999999999999999999999999999999999", width=128) < (1 << 127), True)
        with self.assertRaises(ValueError):
            toQ(2.0, width=128)
        with self.assertRaises(ValueError):
            toQ(-2.0000001, width=128)
        for bad in (math.nan, math.inf, -math.inf, "nan", "abc"):
            with self.assertRaises(ValueError, msg=bad):
                toQ(bad, width=128)

    def test_to_q_small_widths_unchanged(self):
        # same results as the old float formula for the existing widths
        for v in (0.5, -0.3, 1.2345, -1.9999, 0.0001):
            for w in (16, 24, 32):
                self.assertEqual(toQ(v, width=w), math.floor(v * (1 << (w - 2)) + 0.5))

    def test_encode_request_128_layout(self):
        frame = encodeRequest("rotation", 0.5, -1.0, 0.0, width=128)
        self.assertEqual(len(frame), 50)
        self.assertEqual(frame[0], 0xA0)
        self.assertEqual(frame[1:17], (1 << 125).to_bytes(16, "big"))
        self.assertEqual(frame[17:33], (-(1 << 126)).to_bytes(16, "big", signed=True))
        self.assertEqual(frame[33:49], bytes(16))
        self.assertEqual(frame[49], checksum(frame[:49]))
        self.assertEqual(encodeRequest("vectoring", 0, 0, 0, width=128)[0], 0xA1)

    def test_decode_reply_128_round_trip(self):
        words = (123456789 << 80 | 5, -(1 << 126) + 7, -1)
        body = bytes([REPLY_OK]) + b"".join(w.to_bytes(16, "big", signed=True) for w in words)
        frame = body + bytes([checksum(body)])
        self.assertEqual(len(frame), 50)
        self.assertEqual(decodeReply(frame, width=128), Reply(True, *words))
        with self.assertRaises(ValueError):
            decodeReply(frame[:-1], width=128)
        bad = frame[:-1] + bytes([frame[-1] ^ 1])
        with self.assertRaises(ValueError):
            decodeReply(bad, width=128)

    def test_parser_128_split_chunks_and_timing(self):
        words = (1 << 100, -3, 42)
        body = bytes([REPLY_OK]) + b"".join(w.to_bytes(16, "big", signed=True) for w in words)
        frame = body + bytes([checksum(body)])
        parser = ReplyParser(width=128)
        stream = b"\x00\x01" + frame + TIME_GOOD
        out = []
        for i in range(0, len(stream), 7):
            out += parser.feed(stream[i:i + 7])
        self.assertEqual(out, [Reply(True, *words), decodeTiming(TIME_GOOD)])

    def test_parser_128_false_header_inside_frame(self):
        body = bytes([REPLY_OK]) + (1).to_bytes(16, "big") * 3
        frame = body + bytes([checksum(body)])
        stream = bytes([REPLY_BAD, 0x00, 0x01]) + frame
        self.assertEqual(ReplyParser(width=128).feed(stream), [Reply(True, 1, 1, 1)])


if __name__ == "__main__":
    unittest.main()
