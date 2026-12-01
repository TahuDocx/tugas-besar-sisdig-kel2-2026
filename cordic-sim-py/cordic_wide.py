"""Exact-integer hyperbolic CORDIC model for word lengths beyond float64 (W up to 128).

Bit-accurate mirror of the VHDL datapath in ../architecture-128: registers are Python ints
wrapped to W bits, the atanh table is the Q2.126 master table rounded half up to Q2.(W-2).
cordic.py (float based) stops being exact above ~50 bits; this module uses decimal for every
real-valued step (table, gain, input quantization, expected values).
"""

from dataclasses import dataclass
from decimal import Decimal, ROUND_FLOOR, localcontext
from functools import lru_cache
from typing import Optional

from cordic import FUNCS, MODES, schedule, wrap

# === CONSTANTS ===

MASTER_FRAC = 126      # master table format Q2.126 (128-bit word)
MASTER_WIDTH = 128
MASTER_SIZE = 128      # entries = max iterations (n = W <= 128)
PREC = 200             # decimal digits for real-valued steps (126 bits is ~38 digits)


# === TYPES ===

@dataclass(frozen=True)
class WideStep:
    """Register state after iteration k (k = 0 is the loaded input). Raw two's-complement ints."""
    k: int
    x: int
    y: int
    z: int


@dataclass(frozen=True)
class WideRun:
    """One full run: mode, width, every step (n + 1 entries) and the overflow flag."""
    mode: str
    width: int
    steps: list
    overflow: bool


@dataclass(frozen=True)
class WideResult:
    """Function result as Decimal: CORDIC value, exact expected value, and the run."""
    value: Decimal
    expected: Decimal
    run: WideRun


# === TABLE ===

def atanhMaster(size: int = MASTER_SIZE) -> list:
    """Returns the Q2.126 master table: round-half-up(atanh(2^-i) * 2^126) for i in
    schedule(size). This is the table stored in lutConstN.vhd of architecture-128.
    No side effects."""
    out = []
    with localcontext() as ctx:
        ctx.prec = PREC
        half = Decimal(1) / 2
        for i in schedule(size):
            x = Decimal(2) ** -i
            a = ((1 + x) / (1 - x)).ln() / 2
            out.append(int((a * 2 ** MASTER_FRAC + half).to_integral_value(ROUND_FLOOR)))
    return out


def lutEntry(master: int, width: int) -> int:
    """Returns master (Q2.126) rounded half up to Q2.(width-2): (m + 2^(sh-1)) >> sh with
    sh = 128 - width; sh = 0 returns m. Same rule as atanhLutNbit.vhd. No side effects."""
    sh = MASTER_WIDTH - width
    return master if sh == 0 else (master + (1 << (sh - 1))) >> sh


@lru_cache(maxsize=None)
def gainWide(n: int) -> Decimal:
    """Returns K = prod sqrt(1 - 2^-2i) over schedule(n) as Decimal (PREC digits).
    Cached per n. No side effects."""
    with localcontext() as ctx:
        ctx.prec = PREC
        k = Decimal(1)
        for i in schedule(n):
            k *= (1 - Decimal(2) ** (-2 * i)).sqrt()
        return k


@lru_cache(maxsize=None)
def _lutFor(n: int, width: int) -> tuple:
    """Returns the n-entry atanh LUT rounded to Q2.(width-2) as a tuple. Cached per
    (n, width): the Decimal table build is the slow part of a run. No side effects."""
    return tuple(lutEntry(m, width) for m in atanhMaster(n))


# === CORE ===

def runWide(mode: str, x0: int, y0: int, z0: int, n: int, width: int) -> WideRun:
    """Runs n iterations on raw `width`-bit registers and returns every step.

    mode 'rotation' drives z -> 0 (d = +1 when z >= 0), 'vectoring' drives y -> 0 (d = +1
    when y < 0). Every register write wraps to `width` bits; overflow is set if a wrap
    changed a value. Raises ValueError on unknown mode. No other side effects.
    """
    if mode not in MODES:
        raise ValueError(f"unknown mode {mode!r}, expected one of {MODES}")
    sched = schedule(n)
    lut = _lutFor(n, width)
    overflow = False

    def q(v):
        nonlocal overflow
        w = wrap(v, width)
        if w != v:
            overflow = True
        return w

    x, y, z = q(x0), q(y0), q(z0)
    steps = [WideStep(0, x, y, z)]
    for k, i in enumerate(sched):
        d = (1 if z >= 0 else -1) if mode == "rotation" else (1 if y < 0 else -1)
        xs, ys = x >> i, y >> i
        x, y, z = q(x + d * ys), q(y + d * xs), q(z - d * lut[k])
        steps.append(WideStep(k + 1, x, y, z))
    return WideRun(mode=mode, width=width, steps=steps, overflow=overflow)


def toRaw(v, frac: int) -> int:
    """Returns round-half-up(v * 2^frac) for a Decimal/str/int v. No side effects."""
    with localcontext() as ctx:
        ctx.prec = PREC
        d = Decimal(v) * Decimal(2) ** frac + Decimal(1) / 2
        return int(d.to_integral_value(ROUND_FLOOR))


def startValuesWide(func: str, t, n: int) -> tuple:
    """Returns (mode, x0, y0, z0) as Decimals for func(t) with n iterations, the start values
    computeWide loads and the GUI sends: rotation (1/K, 0, t) for cosh/sinh/exp; vectoring
    (1, t, 0) for atanh, (t+1, t-1, 0) for ln, (t+1/4, t-1/4, 0) for sqrt. t is a Decimal, str,
    int or float (a float keeps its exact binary value). Raises ValueError on an unknown func.
    No side effects."""
    if func not in FUNCS:
        raise ValueError(f"unknown func {func!r}, expected one of {FUNCS}")
    with localcontext() as ctx:
        ctx.prec = PREC
        t = Decimal(t)
        zero = Decimal(0)
        if func in ("cosh", "sinh", "exp"):
            return ("rotation", 1 / gainWide(n), zero, t)
        if func == "atanh":
            return ("vectoring", Decimal(1), t, zero)
        if func == "ln":
            return ("vectoring", t + 1, t - 1, zero)
        return ("vectoring", t + Decimal("0.25"), t - Decimal("0.25"), zero)


def computeWide(func: str, t, width: int = 128, n: Optional[int] = None) -> WideResult:
    """Computes func(t) on the `width`-bit Q2.(width-2) datapath with n (default width)
    iterations. t is a Decimal, str or int (never float, to keep all digits).

    Mirrors cordic.compute inputs: cosh/sinh/exp rotation with x0 = 1/K, z0 = t; atanh
    vectoring (1, t); ln vectoring (t+1, t-1) times 2; sqrt vectoring (t+1/4, t-1/4) times
    1/K. Inputs must keep x0 inside [-2, 2) or the run wraps (overflow flag set).
    Raises ValueError on unknown func. No side effects.
    """
    if func not in FUNCS:
        raise ValueError(f"unknown func {func!r}, expected one of {FUNCS}")
    n = width if n is None else n
    frac = width - 2
    with localcontext() as ctx:
        ctx.prec = PREC
        t = Decimal(t)
        kg = gainWide(n)
        scale = Decimal(2) ** frac
        mode, x0, y0, z0 = startValuesWide(func, t, n)
        r = runWide(mode, toRaw(x0, frac), toRaw(y0, frac), toRaw(z0, frac), n, width)
        if func in ("cosh", "sinh", "exp"):
            last = r.steps[-1]
            raw = {"cosh": last.x, "sinh": last.y, "exp": last.x + last.y}[func]
            value = Decimal(raw) / scale
            e = t.exp()
            expected = {"cosh": (e + 1 / e) / 2, "sinh": (e - 1 / e) / 2, "exp": e}[func]
        elif func == "atanh":
            value = Decimal(r.steps[-1].z) / scale
            expected = ((1 + t) / (1 - t)).ln() / 2
        elif func == "ln":
            value = 2 * Decimal(r.steps[-1].z) / scale
            expected = t.ln()
        else:  # sqrt
            value = Decimal(r.steps[-1].x) / scale / kg
            expected = t.sqrt()
    return WideResult(value=value, expected=expected, run=r)
