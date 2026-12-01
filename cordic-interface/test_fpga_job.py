"""Tests for fpga_job: start values, input limits, post-processing, result vs real value.

The bit-exact model (cordic-sim-py/cordic.py) is the reference; limit edge values were probed
with a tool run (PLAN-gui-finish.md).
"""

import math
import unittest
from decimal import Decimal

from fpga_job import (ARCH_MODES, CLOCK_HZ, FPGA_FRAC, FPGA_N, FPGA_WIDTH, GAIN_K, INPUT_NAMES,
                      VALID_WIDTHS, checkInput, evaluate, formatResult, formatTiming, gainFor,
                      inputError, inputRange, modelRegisters, parseInput, postProcess, realValue,
                      startValues)
from serial_codec import Reply, Timing, toQ
from sim_runner import cordic
import cordic_wide                    # sim_runner put cordic-sim-py on sys.path

FUNCS = ("cosh", "sinh", "exp", "atanh", "ln", "sqrt")
SAMPLE_T = {"cosh": 0.5, "sinh": -0.7, "exp": 1.0, "atanh": -0.5, "ln": 0.5, "sqrt": 1.2}


class FormatTest(unittest.TestCase):
    def test_fpga_format(self):
        self.assertEqual((FPGA_N, FPGA_FRAC, FPGA_WIDTH), (16, 14, 16))
        self.assertEqual(GAIN_K, cordic.gain(cordic.schedule(16)))

    def test_input_names(self):
        self.assertEqual(INPUT_NAMES["ln"], "w")
        self.assertEqual(INPUT_NAMES["atanh"], "a")
        self.assertEqual(set(INPUT_NAMES), set(FUNCS))


class StartValuesTest(unittest.TestCase):
    def test_modes(self):
        for func in ("cosh", "sinh", "exp"):
            self.assertEqual(startValues(func, 0.5)[0], "rotation")
        for func in ("atanh", "ln", "sqrt"):
            self.assertEqual(startValues(func, 0.5)[0], "vectoring")

    def test_quantized_values_equal_model_load(self):
        # what the laptop sends must be exactly the model's loaded registers (step 0)
        for func in FUNCS:
            t = SAMPLE_T[func]
            mode, x0, y0, z0 = startValues(func, t)
            step0 = cordic.compute(func, t, 16, frac=14, width=16).run.steps[0]
            self.assertEqual((toQ(x0), toQ(y0), toQ(z0)), (step0.x, step0.y, step0.z), func)

    def test_unknown_func(self):
        with self.assertRaises(ValueError):
            startValues("tan", 0.5)


class InputCheckTest(unittest.TestCase):
    def test_valid_inputs_pass(self):
        for func, t in (("cosh", 1.1181), ("cosh", -1.1), ("atanh", 0.8069), ("atanh", -0.8),
                        ("ln", 0.10687), ("ln", 0.99996), ("ln", 0.5), ("sqrt", 1.7499),
                        ("sqrt", 0.03)):
            self.assertIsNone(checkInput(func, t), (func, t))

    def test_out_of_range_rejected(self):
        for func, t in (("cosh", 1.1182), ("exp", -2.0), ("atanh", 0.807), ("ln", 0.10685),
                        ("ln", 0.0), ("ln", -1.0), ("sqrt", 0.0), ("sqrt", 0.02)):
            with self.assertRaises(ValueError, msg=(func, t)):
                checkInput(func, t)

    def test_overflow_rejected(self):
        # in the convergence range, but X0 = w + 1 or w + 1/4 rounds to 2.0 in Q2.14
        for func, t in (("ln", 1.0), ("ln", 0.99998), ("ln", 3.0), ("sqrt", 1.74998)):
            with self.assertRaises(ValueError, msg=(func, t)):
                checkInput(func, t)

    def test_message_names_range(self):
        with self.assertRaises(ValueError) as ctx:
            checkInput("ln", 2.0)
        self.assertIn(inputRange("ln"), str(ctx.exception))

    def test_bad_args(self):
        for func, t in (("tan", 0.5), ("cosh", math.nan), ("cosh", math.inf)):
            with self.assertRaises(ValueError, msg=(func, t)):
                checkInput(func, t)


class InputRangeTest(unittest.TestCase):
    def test_texts(self):
        self.assertEqual(inputRange("cosh"), "|t| ≤ 1.1181")
        self.assertEqual(inputRange("exp"), "|t| ≤ 1.1181")
        self.assertEqual(inputRange("atanh"), "|a| ≤ 0.8069")
        self.assertEqual(inputRange("ln"), "0.1069 ≤ w < 1")
        self.assertEqual(inputRange("sqrt"), "0.0268 ≤ w < 1.75")

    def test_unknown_func(self):
        with self.assertRaises(ValueError):
            inputRange("tan")


class PostProcessTest(unittest.TestCase):
    def test_each_function(self):
        self.assertEqual(postProcess("cosh", 8192, 4096, 2048), 0.5)
        self.assertEqual(postProcess("sinh", 8192, 4096, 2048), 0.25)
        self.assertEqual(postProcess("exp", 8192, 4096, 2048), 0.75)
        self.assertEqual(postProcess("atanh", 8192, 4096, -2048), -0.125)
        self.assertEqual(postProcess("ln", 8192, 4096, -2048), -0.25)
        self.assertAlmostEqual(postProcess("sqrt", 16384, 0, 0), 1 / GAIN_K, places=15)

    def test_exp_does_not_wrap(self):
        # Xn + Yn above Q2.14's range (exp(1.1) = 3.0) must not overflow on the laptop
        self.assertEqual(postProcess("exp", 32767, 32767, 0), 65534 / 16384)

    def test_unknown_func(self):
        with self.assertRaises(ValueError):
            postProcess("tan", 0, 0, 0)


class RealValueTest(unittest.TestCase):
    def test_values(self):
        self.assertEqual(realValue("cosh", 0.5), math.cosh(0.5))
        self.assertEqual(realValue("ln", 0.5), math.log(0.5))
        self.assertEqual(realValue("sqrt", 1.2), math.sqrt(1.2))
        self.assertEqual(realValue("atanh", -0.5), math.atanh(-0.5))

    def test_unknown_func(self):
        with self.assertRaises(ValueError):
            realValue("tan", 0.5)


class ModelRegistersTest(unittest.TestCase):
    def test_last_step_of_model(self):
        for func in FUNCS:
            t = SAMPLE_T[func]
            last = cordic.compute(func, t, 16, frac=14, width=16).run.steps[-1]
            self.assertEqual(modelRegisters(func, t), (last.x, last.y, last.z), func)


class EvaluateTest(unittest.TestCase):
    def _reply(self, func, t, dx=0):
        xn, yn, zn = modelRegisters(func, t)
        return Reply(ok=True, xn=xn + dx, yn=yn, zn=zn)

    def test_model_reply_matches_and_is_accurate(self):
        for func in FUNCS:
            t = SAMPLE_T[func]
            res = evaluate(func, t, self._reply(func, t))
            self.assertTrue(res.model_match, func)
            self.assertEqual(res.real, realValue(func, t))
            self.assertEqual(res.abs_err, abs(res.value - res.real))
            self.assertLess(res.abs_err, 2e-3, func)    # Q2.14, n = 16 worst case ~1.3e-3
            self.assertEqual(res.rel_err, res.abs_err / abs(res.real))
            self.assertAlmostEqual(res.bits, -math.log2(res.abs_err))

    def test_value_is_post_processed_registers(self):
        res = evaluate("exp", 1.0, self._reply("exp", 1.0))
        self.assertEqual(res.value, (res.xn + res.yn) / 16384)

    def test_mismatch_detected(self):
        res = evaluate("cosh", 0.5, self._reply("cosh", 0.5, dx=1))
        self.assertFalse(res.model_match)
        self.assertEqual(res.xn, res.model_xn + 1)

    def test_zero_real_value(self):
        # atanh(0) = 0: relative error undefined
        res = evaluate("atanh", 0.0, Reply(ok=True, xn=0, yn=0, zn=0))
        self.assertTrue(math.isnan(res.rel_err))
        self.assertEqual(res.bits, math.inf)

    def test_rejected_request_raises(self):
        with self.assertRaises(ValueError):
            evaluate("cosh", 0.5, Reply(ok=False, xn=0, yn=0, zn=0))


class InputErrorTest(unittest.TestCase):
    def test_valid_text_gives_empty(self):
        self.assertEqual(inputError("ln", " 0.5 "), "")

    def test_empty_text(self):
        self.assertEqual(inputError("ln", "  "), "enter w")

    def test_not_a_number(self):
        self.assertEqual(inputError("cosh", "abc"), "t is not a number")

    def test_out_of_range_names_range(self):
        self.assertIn("0.1069 ≤ w < 1", inputError("ln", "1"))


class FormatResultTest(unittest.TestCase):
    def test_fields(self):
        xn, yn, zn = modelRegisters("cosh", 0.5)
        res = evaluate("cosh", 0.5, Reply(ok=True, xn=xn, yn=yn, zn=zn))
        out = formatResult("cosh", 0.5, res)
        self.assertEqual(out["title"], "cosh(t = 0.5)")
        self.assertEqual(out["value"], f"{res.value:.8f}")
        self.assertEqual(out["real"], f"{res.real:.8f}")
        self.assertEqual(out["absErr"], f"{res.abs_err:.3e}")
        self.assertEqual(out["relErr"], f"{res.rel_err * 100:.3e} %")
        self.assertEqual(out["bits"], f"{res.bits:.1f} bits")
        self.assertEqual(out["model"], "match (bit-exact with cordic.py)")
        self.assertTrue(out["modelMatch"])
        self.assertEqual(out["registers"], f"Xn {xn & 0xFFFF:04X}   Yn {yn & 0xFFFF:04X}   "
                                           f"Zn {zn & 0xFFFF:04X}")

    def test_negative_register_hex_and_mismatch(self):
        res = evaluate("atanh", -0.5, Reply(ok=True, xn=0, yn=-1, zn=-8192))
        out = formatResult("atanh", -0.5, res)
        self.assertIn("Yn FFFF", out["registers"])
        self.assertIn("Zn E000", out["registers"])
        self.assertFalse(out["modelMatch"])
        self.assertTrue(out["model"].startswith("MISMATCH: model Xn "))

    def test_zero_real_and_exact(self):
        res = evaluate("atanh", 0.0, Reply(ok=True, xn=0, yn=0, zn=0))
        out = formatResult("atanh", 0.0, res)
        self.assertEqual(out["relErr"], "n/a (real value is 0)")
        self.assertEqual(out["bits"], "exact")



class FormatTimingTest(unittest.TestCase):
    # expected texts computed with sim_runner.formatDuration (3 significant digits)

    def test_clock_is_50_mhz(self):
        self.assertEqual(CLOCK_HZ, 50_000_000)

    def test_texts(self):
        out = formatTiming(Timing(t1=64900, t2=17), 0.00452)
        self.assertEqual(out["t1"], "1.3 ms (64900 clocks)")
        self.assertEqual(out["t2"], "340 ns (17 clocks)")
        self.assertEqual(out["laptop"], "4.52 ms")

    def test_no_laptop_time(self):
        self.assertEqual(formatTiming(Timing(64900, 17), None)["laptop"], "n/a")

    def test_missing_timing_frame(self):
        out = formatTiming(None, 0.00452)
        self.assertEqual((out["t1"], out["t2"]), ("n/a", "n/a"))
        self.assertEqual(out["laptop"], "4.52 ms")

    def test_zero_and_max(self):
        self.assertEqual(formatTiming(Timing(0, 0), 0.0)["t2"], "0 ns (0 clocks)")
        self.assertEqual(formatTiming(Timing(2 ** 32 - 1, 0), 0.0)["t1"],
                         "85.9 s (4294967295 clocks)")


class MultiWidthTest(unittest.TestCase):
    def test_constants_and_gain_for(self):
        self.assertEqual(VALID_WIDTHS, (16, 24, 32, 128))
        self.assertEqual(ARCH_MODES, ("standard", "generic"))
        for width in VALID_WIDTHS:
            self.assertEqual(gainFor(width), cordic.gain(cordic.schedule(width)))
        for bad in (8, 20, True, "24"):
            with self.assertRaises(ValueError, msg=bad):
                gainFor(bad)
            with self.assertRaises(ValueError, msg=bad):
                inputRange("cosh", width=bad)
            with self.assertRaises(ValueError, msg=bad):
                checkInput("cosh", 0.5, width=bad)
            with self.assertRaises(ValueError, msg=bad):
                startValues("cosh", 0.5, width=bad)
            with self.assertRaises(ValueError, msg=bad):
                postProcess("cosh", 0, 0, 0, width=bad)
            with self.assertRaises(ValueError, msg=bad):
                realValue("cosh", 0.5, width=bad)
            with self.assertRaises(ValueError, msg=bad):
                modelRegisters("cosh", 0.5, width=bad)
            with self.assertRaises(ValueError, msg=bad):
                evaluate("cosh", 0.5, Reply(True, 0, 0, 0), width=bad)
            with self.assertRaises(ValueError, msg=bad):
                inputError("cosh", "0.5", width=bad)

    def test_start_values_match_model_step0_across_widths(self):
        for width in (24, 32):
            for func in FUNCS:
                t = SAMPLE_T[func]
                _, x0, y0, z0 = startValues(func, t, width=width)
                step0 = cordic.compute(func, t, width, frac=width - 2, width=width).run.steps[0]
                self.assertEqual(
                    (toQ(x0, width=width), toQ(y0, width=width), toQ(z0, width=width)),
                    (step0.x, step0.y, step0.z),
                    (width, func),
                )

    def test_input_range_and_check_input_across_widths(self):
        for width in (24, 32):
            self.assertEqual(inputRange("cosh", width=width), "|t| ≤ 1.1181")
            self.assertEqual(inputRange("atanh", width=width), "|a| ≤ 0.8069")
            self.assertEqual(inputRange("ln", width=width), "0.1069 ≤ w < 1")
            self.assertEqual(inputRange("sqrt", width=width), "0.0268 ≤ w < 1.75")
            self.assertIsNone(checkInput("cosh", 1.11815, width=width))
            self.assertEqual(inputError("cosh", "1.11815", width=width), "")
        # 1.11815 is outside W=16 thetaMax
        with self.assertRaises(ValueError):
            checkInput("cosh", 1.11815, width=16)
        # near upper bound of ln: overflows Q2.14, valid in Q2.22 and Q2.30
        with self.assertRaises(ValueError):
            checkInput("ln", 1.0 - 2 ** -20, width=16)
        self.assertIsNone(checkInput("ln", 1.0 - 2 ** -20, width=24))
        self.assertIsNone(checkInput("ln", 1.0 - 2 ** -20, width=32))
        # overflows Q2.22, valid in Q2.30
        with self.assertRaises(ValueError):
            checkInput("ln", 1.0 - 2 ** -25, width=24)
        self.assertIsNone(checkInput("ln", 1.0 - 2 ** -25, width=32))

    def test_evaluate_and_format_result_across_widths(self):
        cases = ((24, 6, 9, 2e-5), (32, 8, 10, 2e-8))
        for width, digits, dec, err_lim in cases:
            for func in FUNCS:
                t = SAMPLE_T[func]
                xn, yn, zn = modelRegisters(func, t, width=width)
                res = evaluate(func, t, Reply(ok=True, xn=xn, yn=yn, zn=zn), width=width)
                self.assertTrue(res.model_match, (width, func))
                self.assertLess(res.abs_err, err_lim, (width, func))
                out = formatResult(func, t, res, width=width)
                self.assertEqual(out["value"], f"{res.value:.{dec}f}")
                self.assertEqual(out["real"], f"{res.real:.{dec}f}")
                mask = (1 << width) - 1
                self.assertEqual(
                    out["registers"],
                    f"Xn {xn & mask:0{digits}X}   Yn {yn & mask:0{digits}X}   Zn {zn & mask:0{digits}X}",
                )

    def test_format_result_negative_hex_and_mismatch_widths(self):
        for width, digits in ((24, 6), (32, 8)):
            scale = 1 << (width - 2)
            res = evaluate("atanh", -0.5, Reply(ok=True, xn=0, yn=-1, zn=-(scale // 2)), width=width)
            out = formatResult("atanh", -0.5, res, width=width)
            self.assertIn(f"Yn {'F' * digits}", out["registers"])
            self.assertFalse(out["modelMatch"])
            self.assertTrue(out["model"].startswith("MISMATCH: model Xn "))
            with self.assertRaises(ValueError):
                formatResult("atanh", -0.5, res, width=20)


class Width128JobTest(unittest.TestCase):
    """128-bit jobs: exact Decimal arithmetic from cordic_wide, not the float model."""

    W = 128
    T = {"cosh": "0.5", "sinh": "-0.7", "exp": "0.9", "atanh": "-0.5", "ln": "0.5", "sqrt": "0.75"}

    def test_parse_input(self):
        self.assertEqual(parseInput(" 0.5 ", 128), Decimal("0.5"))
        self.assertEqual(parseInput("0.1", 128), Decimal("0.1"))      # not the float 0.1
        self.assertEqual(parseInput(" 0.5 ", 32), 0.5)
        self.assertIsInstance(parseInput("0.5", 32), float)
        for bad in ("", "abc", "nan", "inf", "-Infinity"):
            with self.assertRaises(ValueError, msg=bad):
                parseInput(bad, 128)
            with self.assertRaises(ValueError, msg=bad):
                parseInput(bad, 32)

    def test_input_range_texts_match_32_bit(self):
        for func in FUNCS:
            self.assertEqual(inputRange(func, width=128), inputRange(func, width=32))

    def test_check_input_exact_limits(self):
        self.assertIsNone(checkInput("cosh", Decimal("0.5"), width=128))
        self.assertIsNone(checkInput("cosh", 0.5, width=128))
        with self.assertRaises(ValueError):
            checkInput("cosh", Decimal("1.2"), width=128)
        # 1 - 1e-36 is below the Q2.126 top (2 - 2^-126 = x0): valid; 1 - 1e-41 rounds x0 to 2.0
        self.assertIsNone(checkInput("ln", Decimal("0.999999999999999999999999999999999999"), width=128))
        with self.assertRaises(ValueError):
            checkInput("ln", Decimal("0.99999999999999999999999999999999999999999"), width=128)
        with self.assertRaises(ValueError):
            checkInput("cosh", Decimal("NaN"), width=128)

    def test_input_error_texts(self):
        self.assertEqual(inputError("cosh", "0.5", width=128), "")
        self.assertEqual(inputError("cosh", "", width=128), "enter t")
        self.assertEqual(inputError("cosh", "abc", width=128), "t is not a number")
        self.assertIn("outside the FPGA range", inputError("cosh", "1.2", width=128))

    def test_start_values_are_the_model_step0(self):
        for func in FUNCS:
            t = parseInput(self.T[func], 128)
            mode, x0, y0, z0 = startValues(func, t, width=128)
            first = cordic_wide.computeWide(func, t, 128).run.steps[0]
            self.assertEqual((toQ(x0, 128), toQ(y0, 128), toQ(z0, 128)),
                             (first.x, first.y, first.z), func)
            self.assertEqual(mode, "rotation" if func in ("cosh", "sinh", "exp") else "vectoring")

    def test_model_reply_matches_and_is_accurate_to_110_bits(self):
        for func in FUNCS:
            t = parseInput(self.T[func], 128)
            xn, yn, zn = modelRegisters(func, t, width=128)
            res = evaluate(func, t, Reply(True, xn, yn, zn), width=128)
            self.assertTrue(res.model_match, func)
            self.assertLess(res.abs_err, Decimal(2) ** -110, func)
            self.assertGreater(res.bits, 110, func)
            self.assertIsInstance(res.value, Decimal)

    def test_post_process_and_real_value(self):
        scale = 1 << 126
        self.assertEqual(postProcess("cosh", scale, 0, 0, width=128), Decimal(1))
        self.assertEqual(postProcess("atanh", 0, 0, scale // 2, width=128), Decimal("0.5"))
        self.assertEqual(postProcess("ln", 0, 0, scale // 2, width=128), Decimal(1))
        self.assertLess(abs(realValue("exp", Decimal(1), width=128) - Decimal(
            "2.71828182845904523536028747135266249775724709369995957496696762772407663")),
            Decimal(10) ** -60)

    def test_mismatch_and_rejected(self):
        res = evaluate("atanh", Decimal("-0.5"), Reply(True, 0, -1, -(1 << 125)), width=128)
        self.assertFalse(res.model_match)
        with self.assertRaises(ValueError):
            evaluate("cosh", Decimal("0.5"), Reply(False, 0, 0, 0), width=128)

    def test_format_result_128(self):
        t = Decimal("0.5")
        xn, yn, zn = modelRegisters("cosh", t, width=128)
        res = evaluate("cosh", t, Reply(True, xn, yn, zn), width=128)
        out = formatResult("cosh", t, res, width=128)
        self.assertEqual(out["title"], "cosh(t = 0.5)")
        self.assertEqual(out["value"], f"{res.value:.38f}")
        self.assertEqual(out["real"], f"{res.real:.38f}")
        mask = (1 << 128) - 1
        self.assertEqual(out["registers"],
                         f"Xn {xn & mask:032X}   Yn {yn & mask:032X}   Zn {zn & mask:032X}")
        self.assertTrue(out["modelMatch"])
        self.assertTrue(out["absErr"].endswith(tuple("0123456789")))
        self.assertRegex(out["bits"], r"^\d+\.\d bits$|^exact$")

    def test_format_result_zero_real_and_exact(self):
        res = evaluate("sinh", Decimal(0), Reply(True, 0, 0, 0), width=128)
        out = formatResult("sinh", Decimal(0), res, width=128)
        self.assertIn("n/a", out["relErr"])


if __name__ == "__main__":
    unittest.main()
