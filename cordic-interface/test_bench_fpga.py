"""Tests for bench_fpga's pure parts: input grid and run statistics (no Qt, no board)."""

import unittest

from bench_fpga import inputGrid, summarize
from fpga_job import INPUT_NAMES, checkInput


class InputGridTest(unittest.TestCase):
    def test_count_valid_ascending_distinct(self):
        for func in INPUT_NAMES:
            grid = inputGrid(func, 10)
            self.assertEqual(len(grid), 10, func)
            self.assertEqual(grid, sorted(set(grid)), func)
            for t in grid:
                self.assertIsNone(checkInput(func, t), (func, t))

    def test_spans_the_range(self):
        cosh = inputGrid("cosh", 10)
        self.assertLess(cosh[0], -1.1)
        self.assertGreater(cosh[-1], 1.1)
        ln = inputGrid("ln", 10)
        self.assertLess(ln[0], 0.12)
        self.assertGreater(ln[-1], 0.98)
        sqrt = inputGrid("sqrt", 10)
        self.assertGreater(sqrt[-1], 1.7)

    def test_unknown_func(self):
        with self.assertRaises(ValueError):
            inputGrid("tan", 10)


class SummarizeTest(unittest.TestCase):
    def test_mean_min_max(self):
        self.assertEqual(summarize([1.0, 2.0, 3.0, 4.0, 5.0]), (3.0, 1.0, 5.0))

    def test_empty_gives_nan(self):
        mean, lo, hi = summarize([])
        self.assertNotEqual(mean, mean)
        self.assertNotEqual(lo, lo)
        self.assertNotEqual(hi, hi)


if __name__ == "__main__":
    unittest.main()
