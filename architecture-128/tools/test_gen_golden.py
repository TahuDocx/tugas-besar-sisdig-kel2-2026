"""Tests for gen_golden (architecture-128): Q2.126 master LUT, hex encoding, golden lines, lutConstN.vhd text."""

import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "cordic-sim-py"))
import cordic_wide as cw  # noqa: E402
from gen_golden import CASES, WIDTHS, goldenLines, lutConstText, masterAtanh, toHex


class MasterTableTest(unittest.TestCase):
    def test_has_128_positive_entries_below_2_pow_127(self):
        m = masterAtanh()
        self.assertEqual(len(m), 128)
        self.assertTrue(all(0 < v < 2 ** 127 for v in m))

    def test_first_entry_is_atanh_half_in_q2_126(self):
        # atanh(1/2) = 0.5493061443340548...; times 2^126 stays within 1 of the Decimal model
        self.assertEqual(masterAtanh()[0], cw.atanhMaster()[0])
        self.assertAlmostEqual(masterAtanh()[0] / 2 ** 126, 0.5493061443340548, places=15)


class ToHexTest(unittest.TestCase):
    def test_twos_complement_digits(self):
        self.assertEqual(toHex(-1, 16), "FFFF")
        self.assertEqual(toHex(1, 128), "0" * 31 + "1")
        self.assertEqual(toHex(-2 ** 127, 128), "8" + "0" * 31)

    def test_rejects_out_of_range(self):
        with self.assertRaises(ValueError):
            toHex(2 ** 127, 128)


class GoldenLinesTest(unittest.TestCase):
    def test_lut_lines_one_per_iteration(self):
        for w in WIDTHS:
            lines = [ln.split() for ln in goldenLines(w) if ln.startswith("L ")]
            self.assertEqual(len(lines), w)
            self.assertEqual([int(p[2]) for p in lines], cw.schedule(w))
            self.assertEqual([int(p[1]) for p in lines], list(range(w)))
            self.assertTrue(all(len(p[3]) == w // 4 for p in lines))
            m = masterAtanh()
            self.assertEqual([int(p[3], 16) for p in lines], [cw.lutEntry(v, w) for v in m[:w]])

    def test_each_case_has_w_plus_1_steps(self):
        for w in WIDTHS:
            lines = goldenLines(w)
            heads = [i for i, ln in enumerate(lines) if ln.startswith("C ")]
            self.assertEqual(len(heads), len(CASES))
            for h in heads:
                self.assertEqual(lines[h + w + 1].split()[0], str(w))
            self.assertEqual(lines[-1], f"N {len(CASES)}")

    def test_step_zero_ks(self):
        lines = goldenLines(128)
        i = next(j for j, ln in enumerate(lines) if ln.startswith("C "))
        self.assertTrue(lines[i + 1].startswith("0 "))


class LutConstTextTest(unittest.TestCase):
    def test_contains_128_master_words_and_schedule(self):
        txt = lutConstText()
        words = re.findall(r'x"([0-9A-F]{32})"', txt)
        self.assertEqual([int(w, 16) for w in words], masterAtanh())
        sched = re.search(r"SHIFT_SCHED\s*:\s*IntArray\s*:=\s*\(([^)]*)\)", txt).group(1)
        self.assertEqual([int(v) for v in sched.split(",")], cw.schedule(128))


if __name__ == "__main__":
    unittest.main()
