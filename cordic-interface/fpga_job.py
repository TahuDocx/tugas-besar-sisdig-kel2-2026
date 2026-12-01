"""One FPGA job, pure glue (no Qt, no I/O): function + input -> request values, input limits,
and reply -> result compared with the real value and with the bit-exact model.

Supports Q2.(width-2) register widths in VALID_WIDTHS (16, 24, 32, 128 bits; n = width iterations).
The laptop builds the start values and does all post-processing (exp = Xn + Yn, ln = 2 Zn,
sqrt = Xn / K).

Widths up to 32 use the float model (cordic.py). Wider words (128) need more than float64's 53
bits, so they use `Decimal` inputs and the exact-integer model cordic_wide.py: t is a Decimal
(parseInput), values/errors in JobResult are Decimals, and the model registers are bit-exact
with the VHDL in ../architecture-128.
"""

import math
from dataclasses import dataclass
from decimal import Decimal, InvalidOperation, localcontext

from serial_codec import Reply, Timing
from sim_runner import cordic, formatDuration
import cordic_wide  # noqa: E402  (sim_runner put ../cordic-sim-py on sys.path)

# === FPGA FORMAT ===

FPGA_N = 16                 # default iterations of the FPGA core
FPGA_FRAC = 14              # default fraction bits (Q2.14)
FPGA_WIDTH = 16             # default register width
VALID_WIDTHS = (16, 24, 32, 128)
FLOAT_MAX_WIDTH = 32        # widths above this use the exact Decimal model (cordic_wide)
RESULT_DECIMALS = {16: 8, 24: 9, 32: 10, 128: 38}   # digits shown, about the width's precision
ARCH_MODES = ("standard", "generic")
SCALE = 1 << FPGA_FRAC      # raw register value per 1.0 (16-bit default)
CLOCK_HZ = 50_000_000       # DE1 CLOCK_50, the clock the FPGA counters count (uartConst.vhd)
GAIN_K = cordic.gain(cordic.schedule(FPGA_N))

# name of the input variable per function, for labels and messages
INPUT_NAMES = {"cosh": "t", "sinh": "t", "exp": "t", "atanh": "a", "ln": "w", "sqrt": "w"}


@dataclass(frozen=True)
class JobResult:
    """Outcome of one FPGA job. value = FPGA result after laptop post-processing, real = math
    library value, abs_err = |value - real|, rel_err = abs_err / |real| (nan when real is 0),
    bits = -log2(abs_err) (inf when abs_err is 0). model_match is True when the raw Xn, Yn, Zn
    equal the bit-exact model's registers (model_xn/yn/zn)."""
    value: float
    real: float
    abs_err: float
    rel_err: float
    bits: float
    model_match: bool
    xn: int
    yn: int
    zn: int
    model_xn: int
    model_yn: int
    model_zn: int


# === INPUT ===

def gainFor(width: int = FPGA_WIDTH) -> float:
    """Returns the hyperbolic CORDIC gain K for width iterations (n = width).
    Raises ValueError on an unsupported width. No side effects."""
    _checkWidth(width)
    return cordic.gain(cordic.schedule(width))


def inputRange(func: str, width: int = FPGA_WIDTH) -> str:
    """Returns the valid input range of func as display text, e.g. "|t| ≤ 1.1181" or
    "0.1069 ≤ w < 1", for n = width, Q2.(width-2). Bounds are rounded inward, so every shown
    value is valid. Raises ValueError on an unknown func or unsupported width. No side effects."""
    _checkFunc(func)
    _checkWidth(width)
    theta_max = cordic.thetaMax(width)
    if func in ("cosh", "sinh", "exp"):
        return f"|t| ≤ {_floor4(theta_max):g}"
    if func == "atanh":
        return f"|a| ≤ {_floor4(math.tanh(theta_max)):g}"
    # ln/sqrt: lower bound from convergence, w >= c * e^(-2 theta_max); upper bound from
    # Q2.(width-2): X0 = w + c must stay below 2
    c = 1.0 if func == "ln" else 0.25
    return f"{_ceil4(c * math.exp(-2 * theta_max)):g} ≤ w < {2 - c:g}"


def checkInput(func: str, t: float, width: int = FPGA_WIDTH) -> None:
    """Returns None if the FPGA can compute func(t): the model at n = width, Q2.(width-2) has t
    in its convergence range and no register overflow (this also catches start values that round
    to 2.0). Raises ValueError naming the valid range otherwise, or on an unknown func,
    unsupported width, or a non-finite t. No side effects."""
    _checkFunc(func)
    _checkWidth(width)
    if not Decimal(t).is_finite():
        raise ValueError(f"{INPUT_NAMES[func]} must be a finite number")
    if _isWide(width):
        res = cordic_wide.computeWide(func, t, width)
        in_range = _wideInRange(func, float(t), width)
    else:
        res = cordic.compute(func, t, width, frac=width - 2, width=width)
        in_range = res.in_range
    if not in_range or res.run.overflow:
        raise ValueError(f"{INPUT_NAMES[func]} = {t:g} is outside the FPGA range "
                         f"{inputRange(func, width)}")


def startValues(func: str, t: float, width: int = FPGA_WIDTH) -> tuple:
    """Returns (mode, x0, y0, z0) for func(t), the same start values cordic.compute uses:
    rotation (1/K, 0, t) for cosh/sinh/exp; vectoring (1, t, 0) for atanh, (t+1, t-1, 0) for
    ln, (t+1/4, t-1/4, 0) for sqrt. Uses gainFor(width) for K.
    Raises ValueError on an unknown func or unsupported width. No side effects."""
    _checkFunc(func)
    _checkWidth(width)
    if _isWide(width):
        return cordic_wide.startValuesWide(func, t, width)
    if func in ("cosh", "sinh", "exp"):
        return ("rotation", 1 / gainFor(width), 0.0, t)
    if func == "atanh":
        return ("vectoring", 1.0, t, 0.0)
    if func == "ln":
        return ("vectoring", t + 1, t - 1, 0.0)
    return ("vectoring", t + 0.25, t - 0.25, 0.0)


# === RESULT ===

def postProcess(func: str, xn: int, yn: int, zn: int, width: int = FPGA_WIDTH) -> float:
    """Returns func's value from the raw signed Q2.(width-2) registers, in double precision:
    cosh = Xn, sinh = Yn, exp = Xn + Yn, atanh = Zn, ln = 2 Zn, sqrt = Xn / K (all / 2^(width-2)).
    Raises ValueError on an unknown func or unsupported width. No side effects."""
    _checkFunc(func)
    _checkWidth(width)
    if _isWide(width):
        with localcontext() as ctx:
            ctx.prec = cordic_wide.PREC
            scale = Decimal(1 << (width - 2))
            x, y, z = Decimal(xn) / scale, Decimal(yn) / scale, Decimal(zn) / scale
            return {"cosh": x, "sinh": y, "exp": x + y, "atanh": z, "ln": 2 * z,
                    "sqrt": x / cordic_wide.gainWide(width)}[func]
    scale = 1 << (width - 2)
    x, y, z = xn / scale, yn / scale, zn / scale
    return {"cosh": x, "sinh": y, "exp": x + y, "atanh": z, "ln": 2 * z,
            "sqrt": x / gainFor(width)}[func]


def realValue(func: str, t: float, width: int = FPGA_WIDTH) -> float:
    """Returns func(t) from the math library (nan where undefined).
    Raises ValueError on an unknown func or unsupported width. No side effects."""
    _checkFunc(func)
    _checkWidth(width)
    if _isWide(width):
        return cordic_wide.computeWide(func, t, width).expected
    return cordic.compute(func, t, width).expected


def modelRegisters(func: str, t: float, width: int = FPGA_WIDTH) -> tuple:
    """Returns the bit-exact model's raw (Xn, Yn, Zn) after n = width iterations in Q2.(width-2):
    what the FPGA must send back. Raises ValueError on an unknown func or unsupported width.
    No side effects."""
    _checkFunc(func)
    _checkWidth(width)
    if _isWide(width):
        last = cordic_wide.computeWide(func, t, width).run.steps[-1]
    else:
        last = cordic.compute(func, t, width, frac=width - 2, width=width).run.steps[-1]
    return (last.x, last.y, last.z)


def evaluate(func: str, t: float, reply: Reply, width: int = FPGA_WIDTH) -> JobResult:
    """Returns the JobResult for an FPGA reply to func(t) at register width.
    Raises ValueError if reply.ok is False (the FPGA rejected the request checksum), func is
    unknown, or width is unsupported. No side effects."""
    _checkFunc(func)
    _checkWidth(width)
    if not reply.ok:
        raise ValueError("the FPGA rejected the request (bad checksum)")
    value = postProcess(func, reply.xn, reply.yn, reply.zn, width=width)
    real = realValue(func, t, width=width)
    with localcontext() as ctx:
        ctx.prec = cordic_wide.PREC          # only matters for Decimal values (wide widths)
        abs_err = abs(value - real)
        rel_err = abs_err / abs(real) if real != 0 else math.nan
        if abs_err == 0:
            bits = math.inf
        elif _isWide(width):
            bits = -float(abs_err.ln() / Decimal(2).ln())
        else:
            bits = -math.log2(abs_err)
    model = modelRegisters(func, t, width=width)
    return JobResult(value=value, real=real, abs_err=abs_err, rel_err=rel_err, bits=bits,
                     model_match=(reply.xn, reply.yn, reply.zn) == model,
                     xn=reply.xn, yn=reply.yn, zn=reply.zn,
                     model_xn=model[0], model_yn=model[1], model_zn=model[2])


# === DISPLAY ===

def inputError(func: str, text: str, width: int = FPGA_WIDTH) -> str:
    """Returns "" if text is a number checkInput accepts for func at width, else a short reason
    for the GUI ("enter w", "t is not a number", or checkInput's message).
    Raises ValueError on an unknown func or unsupported width. No side effects."""
    _checkFunc(func)
    _checkWidth(width)
    name = INPUT_NAMES[func]
    text = text.strip()
    if not text:
        return f"enter {name}"
    try:
        t = parseInput(text, width)
    except ValueError:
        return f"{name} is not a number"
    try:
        checkInput(func, t, width=width)
    except ValueError as err:
        return str(err)
    return ""


def formatResult(func: str, t: float, res: JobResult, width: int = FPGA_WIDTH) -> dict:
    """Returns the result panel texts for res: title "func(name = t)", value and real with
    8/9/10/38 decimals (for 16/24/32/128-bit width), absErr, relErr in % (3 significant digits,
    "n/a (real value is 0)" when real is 0), bits ("exact" when abs_err is 0), model
    ("match (bit-exact with cordic.py)" or "MISMATCH: model Xn .. Yn .. Zn .."), modelMatch
    (bool) and registers (raw Xn, Yn, Zn as (width/4)-digit two's-complement hex).
    Raises ValueError on an unsupported width. No side effects."""
    _checkWidth(width)
    digits = width // 4
    mask = (1 << width) - 1
    dec = RESULT_DECIMALS[width]

    def regs(x, y, z):
        return f"Xn {x & mask:0{digits}X}   Yn {y & mask:0{digits}X}   Zn {z & mask:0{digits}X}"

    if res.model_match:
        model = "match (bit-exact with cordic.py)"
    else:
        model = "MISMATCH: model " + regs(res.model_xn, res.model_yn, res.model_zn)
    return {
        "title": f"{func}({INPUT_NAMES[func]} = {t:g})",
        "value": f"{res.value:.{dec}f}",
        "real": f"{res.real:.{dec}f}",
        "absErr": f"{res.abs_err:.3e}",
        "relErr": ("n/a (real value is 0)" if math.isnan(res.rel_err)
                   else f"{res.rel_err * 100:.3e} %"),
        "bits": "exact" if math.isinf(res.bits) else f"{res.bits:.1f} bits",
        "model": model,
        "modelMatch": res.model_match,
        "registers": regs(res.xn, res.yn, res.zn),
    }


def formatTiming(timing: Timing | None, laptop_seconds: float | None) -> dict:
    """Returns the timing panel texts: "t1" and "t2" as "<duration> (<n> clocks)" from the FPGA
    counters (seconds = clocks / CLOCK_HZ, 3 significant digits), "laptop" = the laptop's own
    round trip as a duration. Each is "n/a" when its source is missing (timing is None or
    laptop_seconds is None). No side effects."""
    if timing is None:
        t1 = t2 = "n/a"
    else:
        t1 = f"{formatDuration(timing.t1 / CLOCK_HZ)} ({timing.t1} clocks)"
        t2 = f"{formatDuration(timing.t2 / CLOCK_HZ)} ({timing.t2} clocks)"
    laptop = "n/a" if laptop_seconds is None else formatDuration(laptop_seconds)
    return {"t1": t1, "t2": t2, "laptop": laptop}


# === HELPERS ===

def parseInput(text: str, width: int = FPGA_WIDTH):
    """Returns the input t for text: a float for widths up to FLOAT_MAX_WIDTH, a Decimal for wider
    ones (keeps every typed digit). Surrounding spaces are ignored.
    Raises ValueError if text is not a finite number or width is unsupported. No side effects."""
    _checkWidth(width)
    text = text.strip()
    try:
        value = Decimal(text) if _isWide(width) else float(text)
    except (ValueError, InvalidOperation):
        raise ValueError(f"not a number: {text!r}") from None
    finite = value.is_finite() if isinstance(value, Decimal) else math.isfinite(value)
    if not finite:
        raise ValueError(f"not a finite number: {text!r}")
    return value


def _isWide(width: int) -> bool:
    """Returns True if width needs the exact Decimal model (above FLOAT_MAX_WIDTH)."""
    return width > FLOAT_MAX_WIDTH


def _wideInRange(func: str, t: float, width: int) -> bool:
    """Returns True if t is inside the convergence range of func at n = width: |t| <= thetaMax
    (cosh/sinh/exp), |t| <= tanh(thetaMax) (atanh), t > 0 and the ln/sqrt ratio <= tanh(thetaMax).
    Same tests as cordic.compute's in_range, on floats (the edge need not be exact). No side
    effects."""
    theta_max = cordic.thetaMax(width)
    r_max = math.tanh(theta_max)
    if func in ("cosh", "sinh", "exp"):
        return abs(t) <= theta_max
    if func == "atanh":
        return abs(t) <= r_max
    if func == "ln":
        return t > 0 and abs((t - 1) / (t + 1)) <= r_max
    return t > 0 and abs((t - 0.25) / (t + 0.25)) <= r_max


def _checkFunc(func: str) -> None:
    """Returns None if func is one of INPUT_NAMES' keys. Raises ValueError otherwise."""
    if func not in INPUT_NAMES:
        raise ValueError(f"unknown function {func!r}, expected one of {tuple(INPUT_NAMES)}")


def _checkWidth(width: int) -> None:
    """Returns None if width is in VALID_WIDTHS (and not a bool). Raises ValueError otherwise."""
    if isinstance(width, bool) or not isinstance(width, int) or width not in VALID_WIDTHS:
        raise ValueError(f"unsupported width {width!r}, expected one of {VALID_WIDTHS}")


def _floor4(v: float) -> float:
    """Returns v rounded down to 4 decimals. No side effects."""
    return math.floor(v * 1e4) / 1e4


def _ceil4(v: float) -> float:
    """Returns v rounded up to 4 decimals. No side effects."""
    return math.ceil(v * 1e4) / 1e4
