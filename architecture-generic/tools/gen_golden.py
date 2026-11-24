"""Writes golden vectors for the generic-width VHDL datapath from cordic-sim-py/cordic.py.

Output: ../datapath/golden/golden_W<W>.txt for W in WIDTHS, read by the VHDL testbenches with
std.textio + ieee.std_logic_textio.hread. Line formats (values hex, W bits two's complement):
    # comment
    L <k> <shift> <atanh>      one per iteration k = 0..W-1 (LUT contents)
    C <mode>                   case start, mode 0 = rotation, 1 = vectoring
    <k> <x> <y> <z>            W+1 lines after each C: k = 0 is the loaded input, k = j after j steps
Run: py -3.13 gen_golden.py   (from this folder or anywhere)
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "cordic-sim-py"))
import cordic  # noqa: E402

# === CONSTANTS ===

WIDTHS = (16, 24, 32)
MASTER_FRAC = 30          # master table format Q2.30
MASTER_SIZE = 32          # entries = max iterations (n = W <= 32)
# (func, t) pairs; cosh covers rotation mode (sinh/exp share the same run), the rest vectoring
CASES = (("cosh", -1.0), ("cosh", -0.5), ("cosh", 0.0), ("cosh", 0.3), ("cosh", 0.9),
         ("cosh", 1.1), ("atanh", -0.7), ("atanh", 0.0), ("atanh", 0.5), ("ln", 0.5),
         ("ln", 2.0), ("sqrt", 0.25), ("sqrt", 2.0))
OUT_DIR = Path(__file__).resolve().parents[1] / "datapath" / "golden"

# === LUT ===

def masterAtanh() -> list:
    """Returns the Q2.30 master table: jsRound(atanh(2^-i) * 2^30) for i in schedule(32).
    This is the integer table stored in lutConstN.vhd. No side effects."""
    return [cordic.jsRound(math.atanh(2.0 ** -i) * 2 ** MASTER_FRAC)
            for i in cordic.schedule(MASTER_SIZE)]


def lutEntry(master: int, width: int) -> int:
    """Returns master (Q2.30) rounded half up to Q2.(width-2): (m + 2^(sh-1)) >> sh with
    sh = 32 - width; sh = 0 returns m. Same rule as atanhLutNbit.vhd. No side effects."""
    sh = MASTER_FRAC + 2 - width
    return master if sh == 0 else (master + (1 << (sh - 1))) >> sh

# === ENCODING ===

def toHex(v: int, width: int) -> str:
    """Returns v as width/4 uppercase hex digits of its two's complement. Raises ValueError
    when v does not fit in width bits. No side effects."""
    if not -(1 << (width - 1)) <= v < (1 << (width - 1)):
        raise ValueError(f"{v} does not fit in {width} bits")
    return format(v & ((1 << width) - 1), f"0{width // 4}X")


def goldenLines(width: int) -> list:
    """Returns the golden file lines (no newlines) for word length `width`: header comment,
    one L line per iteration (shift and LUT taken from cordic.run, independent of lutEntry),
    a C block per entry of CASES run with n = width and Q2.(width-2), then the trailer
    `N <number of cases>` that testbenches check. No side effects."""
    fixed = cordic.FixedFormat(frac=width - 2, width=width)
    ref = cordic.run("rotation", 0, 0, 0, width, fixed)
    lines = [f"# golden W={width} Q2.{width - 2} n={width} from cordic.py; "
             "L k shift atanh | C mode | k x y z (hex) | N cases"]
    for k, (i, a) in enumerate(zip(ref.sched, ref.lut)):
        lines.append(f"L {k} {i} {toHex(a, width)}")
    for func, t in CASES:
        run = cordic.compute(func, t, n=width, frac=width - 2, width=width).run
        lines.append(f"C {0 if run.mode == 'rotation' else 1}")
        for s in run.steps:
            lines.append(f"{s.k} {toHex(s.x, width)} {toHex(s.y, width)} {toHex(s.z, width)}")
    lines.append(f"N {len(CASES)}")
    return lines

# === MAIN ===

def main() -> int:
    """Writes golden_W<W>.txt for every W in WIDTHS into OUT_DIR (created if missing) and
    prints each path. Takes no arguments. Returns 0. Side effects: file writes, stdout."""
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for w in WIDTHS:
        path = OUT_DIR / f"golden_W{w}.txt"
        path.write_text("\n".join(goldenLines(w)) + "\n", encoding="ascii", newline="\n")
        print(path)
    return 0


if __name__ == "__main__":
    sys.exit(main())
