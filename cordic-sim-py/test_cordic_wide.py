"""Tests for cordic_wide.py: exact-integer CORDIC model for word lengths beyond float64 (W up to 128)."""

import unittest
from decimal import Decimal, getcontext
from fractions import Fraction

import cordic
import cordic_wide as cw


def atanhExact(inv_pow: int, frac: int) -> int:
    """Returns round-half-up(atanh(2^-inv_pow) * 2^frac) from the exact Fraction series
    sum x^(2m+1)/(2m+1), independent of the Decimal code under test. No side effects."""
    x = Fraction(1, 2 ** inv_pow)
    total = Fraction(0)
    m = 0
    while True:
        term = x ** (2 * m + 1) / (2 * m + 1)
        total += term
        if term < Fraction(1, 2 ** (frac + 20)):
            break
        m += 1
    v = total * 2 ** frac + Fraction(1, 2)
    return v.numerator // v.denominator


class TestTable(unittest.TestCase):
    def testScheduleLength(self):
        s = cw.schedule(128)
        self.assertEqual(len(s), 128)
        self.assertEqual(s[:6], [1, 2, 3, 4, 4, 5])
        # repeats at 4, 13, 40, 121 (k -> 3k + 1)
        self.assertEqual(sorted(i for i in set(s) if s.count(i) == 2), [4, 13, 40, 121])

    def testMasterMatchesExactSeries(self):
        master = cw.atanhMaster()
        sched = cw.schedule(128)
        self.assertEqual(len(master), 128)
        for k in (0, 1, 3, 14, 50, 100, 127):
            self.assertEqual(master[k], atanhExact(sched[k], 126), f"k={k}")

    def testLutEntryFullWidthIsMaster(self):
        self.assertEqual(cw.lutEntry(123456789123456789, 128), 123456789123456789)

    def testLutEntryRoundsHalfUp(self):
        # width 126 drops 2 bits: 5 -> (5 + 2) >> 2 = 1, 6 -> 2, 2 -> 1 (tie rounds up), 1 -> 0
        self.assertEqual(cw.lutEntry(5, 126), 1)
        self.assertEqual(cw.lutEntry(6, 126), 2)
        self.assertEqual(cw.lutEntry(2, 126), 1)
        self.assertEqual(cw.lutEntry(1, 126), 0)


class TestRun(unittest.TestCase):
    def testMatchesFloatModelAtW32(self):
        # the float model (cordic.run) is exact enough at Q2.30; raw registers must agree
        fx = cordic.FixedFormat(frac=30, width=32)
        for mode, x0, y0, z0 in (("rotation", 1 / cordic.gain(cordic.schedule(32)), 0, 0.5),
                                 ("vectoring", 1.5, 0.5, 0)):
            ref = cordic.run(mode, x0, y0, z0, 32, fx)
            first = ref.steps[0]
            got = cw.runWide(mode, first.x, first.y, first.z, 32, 32)
            self.assertEqual(len(got.steps), 33)
            for a, b in zip(ref.steps, got.steps):
                self.assertEqual((a.k, a.x, a.y, a.z), (b.k, b.x, b.y, b.z))

    def testStepZeroIsInput(self):
        r = cw.runWide("rotation", 7, -3, 11, 128, 128)
        self.assertEqual((r.steps[0].x, r.steps[0].y, r.steps[0].z), (7, -3, 11))
        self.assertEqual(len(r.steps), 129)

    def testBadModeRaises(self):
        with self.assertRaises(ValueError):
            cw.runWide("spin", 0, 0, 0, 128, 128)

    def testWrapOnOverflow(self):
        # x near the top of the positive range wraps into negatives, flag is set
        big = (1 << 127) - 1
        r = cw.runWide("rotation", big, big, 0, 128, 128)
        self.assertTrue(r.overflow)


class TestStartValues(unittest.TestCase):
    def testModesAndValues(self):
        getcontext().prec = 60
        t = Decimal("0.5")
        mode, x0, y0, z0 = cw.startValuesWide("cosh", t, 128)
        self.assertEqual((mode, y0, z0), ("rotation", 0, t))
        self.assertLess(abs(x0 * cw.gainWide(128) - 1), Decimal(10) ** -100)
        self.assertEqual(cw.startValuesWide("atanh", t, 128), ("vectoring", 1, t, 0))
        self.assertEqual(cw.startValuesWide("ln", t, 128), ("vectoring", t + 1, t - 1, 0))
        self.assertEqual(cw.startValuesWide("sqrt", t, 128),
                         ("vectoring", t + Decimal("0.25"), t - Decimal("0.25"), 0))

    def testAcceptsFloatExactly(self):
        # a float keeps its exact binary value (0.1 is not 1/10)
        _, _, _, z0 = cw.startValuesWide("sinh", 0.1, 128)
        self.assertEqual(z0, Decimal(0.1))

    def testUnknownFuncRaises(self):
        with self.assertRaises(ValueError):
            cw.startValuesWide("tan", "0.5", 128)

    def testComputeUsesThem(self):
        res = cw.computeWide("ln", "0.5")
        mode, x0, y0, z0 = cw.startValuesWide("ln", "0.5", 128)
        first = res.run.steps[0]
        self.assertEqual((first.x, first.y, first.z),
                         (cw.toRaw(x0, 126), cw.toRaw(y0, 126), cw.toRaw(z0, 126)))


class TestCompute(unittest.TestCase):
    TOL = Decimal(2) ** -112

    def setUp(self):
        getcontext().prec = 120

    def testCosh(self):
        for t in ("0.5", "-0.9", "1.0"):
            res = cw.computeWide("cosh", t)
            self.assertLess(abs(res.value - res.expected), self.TOL, t)

    def testSinhAndExp(self):
        for func in ("sinh", "exp"):
            res = cw.computeWide(func, "0.75")
            self.assertLess(abs(res.value - res.expected), self.TOL, func)

    def testAtanh(self):
        res = cw.computeWide("atanh", "0.5")
        self.assertLess(abs(res.value - res.expected), self.TOL)

    def testLn(self):
        res = cw.computeWide("ln", "0.5")
        self.assertLess(abs(res.value - res.expected), self.TOL)

    def testSqrt(self):
        res = cw.computeWide("sqrt", "0.75")
        self.assertLess(abs(res.value - res.expected), self.TOL)

    def testBeatsDoublePrecision(self):
        # the point of 128 bits: error far below float64 epsilon (2^-52)
        res = cw.computeWide("cosh", "0.5")
        self.assertLess(abs(res.value - res.expected), Decimal(2) ** -100)

    def testUnknownFuncRaises(self):
        with self.assertRaises(ValueError):
            cw.computeWide("tan", "0.5")


if __name__ == "__main__":
    unittest.main()
