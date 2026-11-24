"""Tests for gen_golden: Q2.30 master LUT, rounding to W bits, hex encoding, golden lines."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "cordic-sim-py"))
import cordic  # noqa: E402
from gen_golden import CASES, WIDTHS, goldenLines, lutEntry, masterAtanh, toHex

# ATANH_LUT of architecture/datapath/lut16bit4sel/lutConst.vhd (Q2.14, 16 entries)
LUT16_VHDL = [9000, 4185, 2059, 1025, 1025, 512, 256, 128, 64, 32, 16, 8, 4, 2, 2, 1]


class MasterTableTest(unittest.TestCase):
    def test_has_32_entries_that_fit_vhdl_integer(self):
        m = masterAtanh()
        self.assertEqual(len(m), 32)
        self.assertTrue(all(0 < v < 2 ** 31 - 1 for v in m))

    def test_w16_matches_existing_vhdl_lut(self):
        m = masterAtanh()
        self.assertEqual([lutEntry(v, 16) for v in m[:16]], LUT16_VHDL)

    def test_every_width_matches_cordic_run_lut(self):
        m = masterAtanh()
        for w in WIDTHS:
            ref = cordic.run("rotation", 0, 0, 0, w, cordic.FixedFormat(frac=w - 2, width=w)).lut
            self.assertEqual([lutEntry(v, w) for v in m[:w]], ref, w)

    def test_w32_is_master_unchanged(self):
        self.assertEqual(lutEntry(589812981, 32), 589812981)


class ToHexTest(unittest.TestCase):
    def test_twos_complement_digits(self):
        self.assertEqual(toHex(-1, 16), "FFFF")
        self.assertEqual(toHex(1, 24), "000001")
        self.assertEqual(toHex(-2 ** 31, 32), "80000000")
        self.assertEqual(toHex(2 ** 31 - 1, 32), "7FFFFFFF")

    def test_rejects_out_of_range(self):
        with self.assertRaises(ValueError):
            toHex(2 ** 15, 16)


class GoldenLinesTest(unittest.TestCase):
    def test_lut_lines_one_per_iteration(self):
        for w in WIDTHS:
            lines = [ln.split() for ln in goldenLines(w) if ln.startswith("L ")]
            self.assertEqual(len(lines), w)
            self.assertEqual([int(p[2]) for p in lines], cordic.schedule(w))
            self.assertEqual([int(p[1]) for p in lines], list(range(w)))
            self.assertTrue(all(len(p[3]) == w // 4 for p in lines))

    def test_each_case_has_w_plus_1_steps(self):
        for w in WIDTHS:
            lines = goldenLines(w)
            heads = [i for i, ln in enumerate(lines) if ln.startswith("C ")]
            self.assertEqual(len(heads), len(CASES))
            for h in heads:
                steps = lines[h + 1:h + 2 + w]
                self.assertEqual([int(s.split()[0]) for s in steps], list(range(w + 1)))
                self.assertTrue(all(len(x) == w // 4 for s in steps for x in s.split()[1:]))

    def test_first_case_matches_cordic_compute(self):
        w = 24
        func, t = CASES[0]
        run = cordic.compute(func, t, n=w, frac=w - 2, width=w).run
        lines = goldenLines(w)
        h = next(i for i, ln in enumerate(lines) if ln.startswith("C "))
        self.assertEqual(lines[h], f"C {0 if run.mode == 'rotation' else 1}")
        last = run.steps[-1]
        want = f"{w} {toHex(last.x, w)} {toHex(last.y, w)} {toHex(last.z, w)}"
        self.assertEqual(lines[h + 1 + w], want)

    def test_lut_lines_are_cordic_run_lut(self):
        for w in WIDTHS:
            ref = cordic.run("rotation", 0, 0, 0, w, cordic.FixedFormat(frac=w - 2, width=w)).lut
            got = [ln.split()[3] for ln in goldenLines(w) if ln.startswith("L ")]
            self.assertEqual(got, [toHex(v, w) for v in ref], w)

    def test_ends_with_case_count_trailer(self):
        for w in WIDTHS:
            lines = goldenLines(w)
            self.assertEqual(lines[-1], f"N {len(CASES)}")
            self.assertEqual(sum(ln.startswith("N ") for ln in lines), 1)

    def test_cases_cover_both_modes(self):
        modes = {cordic.compute(f, t, n=16, frac=14, width=16).run.mode for f, t in CASES}
        self.assertEqual(modes, {"rotation", "vectoring"})


if __name__ == "__main__":
    unittest.main()
