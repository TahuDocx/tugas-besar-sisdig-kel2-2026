"""Writes golden vectors and the LUT package for the 128-bit VHDL datapath from cordic_wide.py.

Outputs:
  ../datapath/golden/golden_W<W>.txt for W in WIDTHS, read by the VHDL testbenches with
  std.textio + ieee.std_logic_textio.hread. Line formats (values hex, W bits two's complement):
      # comment
      L <k> <shift> <atanh>      one per iteration k = 0..W-1 (LUT contents)
      C <mode>                   case start, mode 0 = rotation, 1 = vectoring
      <k> <x> <y> <z>            W+1 lines after each C: k = 0 is the loaded input, k = j after j steps
      N <cases>                  trailer
  ../datapath/lutNbit/lutConstN.vhd  (Q2.126 master table + shift schedule, 128 entries).
Run: py -3.13 gen_golden.py   (from this folder or anywhere)
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "cordic-sim-py"))
import cordic_wide as cw  # noqa: E402

# === CONSTANTS ===

WIDTHS = (16, 32, 64, 128)
# (func, t) pairs; t as str to keep exact decimal digits. cosh covers rotation mode
# (sinh/exp share the same run), the rest vectoring. ln 2.0 and sqrt 2.0 overflow Q2.(W-2)
# on purpose: the VHDL must wrap exactly like cordic_wide.runWide.
CASES = (("cosh", "-1.0"), ("cosh", "-0.5"), ("cosh", "0.0"), ("cosh", "0.3"), ("cosh", "0.9"),
         ("cosh", "1.1"), ("atanh", "-0.7"), ("atanh", "0.0"), ("atanh", "0.5"), ("ln", "0.5"),
         ("ln", "2.0"), ("sqrt", "0.25"), ("sqrt", "2.0"))
GOLDEN_DIR = Path(__file__).resolve().parents[1] / "datapath" / "golden"
LUT_PATH = Path(__file__).resolve().parents[1] / "datapath" / "lutNbit" / "lutConstN.vhd"

# === LUT ===

def masterAtanh() -> list:
    """Returns the Q2.126 master table (128 ints), the table stored in lutConstN.vhd.
    No side effects."""
    return cw.atanhMaster()

# === ENCODING ===

def toHex(v: int, width: int) -> str:
    """Returns v as width/4 uppercase hex digits of its two's complement. Raises ValueError
    when v does not fit in width bits. No side effects."""
    if not -(1 << (width - 1)) <= v < (1 << (width - 1)):
        raise ValueError(f"{v} does not fit in {width} bits")
    return format(v & ((1 << width) - 1), f"0{width // 4}X")


def goldenLines(width: int) -> list:
    """Returns the golden file lines (no newlines) for word length `width`: header comment,
    one L line per iteration (LUT = master rounded to Q2.(width-2)), a C block per entry of
    CASES run with n = width, then the trailer `N <number of cases>` that testbenches check.
    No side effects."""
    sched = cw.schedule(width)
    master = masterAtanh()
    lines = [f"# golden W={width} Q2.{width - 2} n={width} from cordic_wide.py; "
             "L k shift atanh | C mode | k x y z (hex) | N cases"]
    for k, i in enumerate(sched):
        lines.append(f"L {k} {i} {toHex(cw.lutEntry(master[k], width), width)}")
    for func, t in CASES:
        run = cw.computeWide(func, t, width=width).run
        lines.append(f"C {0 if run.mode == 'rotation' else 1}")
        for s in run.steps:
            lines.append(f"{s.k} {toHex(s.x, width)} {toHex(s.y, width)} {toHex(s.z, width)}")
    lines.append(f"N {len(CASES)}")
    return lines


def lutConstText() -> str:
    """Returns the full text of lutConstN.vhd: Q2.126 master table as 128 hex words, the
    128-entry shift schedule, and the rounding function atanhRound. No side effects."""
    master = masterAtanh()
    sched = cw.schedule(128)
    words = ", ".join(f'x"{toHex(m, 128)}"' for m in master)
    shifts = ", ".join(str(i) for i in sched)
    t = "\t"
    return (
        "-- Library\n"
        "library ieee;\n"
        "use ieee.std_logic_1164.all;\n"
        "use ieee.numeric_std.all;\n"
        "\n"
        "-- Define package\n"
        "-- konstanta tabel CORDIC hiperbolik generik lebar W (sampai 128), indeks langkah k = 0-127.\n"
        "-- tabel induk ATANH_MASTER dalam Q2.126, dibulatkan ke Q2.(W-2) oleh atanhRound.\n"
        "-- DIBANGKITKAN oleh tools/gen_golden.py dari cordic-sim-py/cordic_wide.py; jangan diubah manual.\n"
        "package lutConstN is\n"
        f"{t}-- tipe tabel jadwal geser 128 entri bilangan bulat.\n"
        f"{t}type IntArray is array (0 to 127) of integer;\n"
        f"{t}-- tipe tabel induk 128 entri kata 128 bit.\n"
        f"{t}type MasterArray is array (0 to 127) of std_logic_vector (127 downto 0);\n"
        "\n"
        f"{t}-- lebar kata tabel induk (Q2.126 berarti 128 bit).\n"
        f"{t}constant MASTER_WIDTH{t}:{t}integer := 128;\n"
        "\n"
        f"{t}-- atanh(2^-i) per langkah k dalam Q2.126 (round(atanh(2^-i) * 2^126), setengah ke atas),\n"
        f"{t}-- i mengikuti SHIFT_SCHED pada indeks yang sama.\n"
        f"{t}constant ATANH_MASTER{t}:{t}MasterArray := ({words});\n"
        "\n"
        f"{t}-- jadwal geser i per langkah k: 1,2,3,4,4,5,...,13,13,...,40,40,...,121,121,... "
        "(i = 4, 13, 40, 121 diulang\n"
        f"{t}-- agar CORDIC hiperbolik konvergen).\n"
        f"{t}constant SHIFT_SCHED{t}:{t}IntArray := ({shifts});\n"
        "\n"
        f"{t}-- membulatkan m (Q2.126, m >= 0) ke Q2.(W-2) dengan pembulatan setengah ke atas.\n"
        f"{t}-- mengembalikan 128 bit; bit W-1 sampai 0 adalah hasil, bit di atasnya nol.\n"
        f"{t}function atanhRound (m : std_logic_vector (127 downto 0); W : positive) return std_logic_vector;\n"
        "end lutConstN;\n"
        "\n"
        "-- Define package body\n"
        "package body lutConstN is\n"
        f"{t}-- membulatkan m (Q2.126, m >= 0) ke Q2.(W-2) dengan pembulatan setengah ke atas.\n"
        f"{t}function atanhRound (m : std_logic_vector (127 downto 0); W : positive) return std_logic_vector is\n"
        f"{t}{t}-- jumlah bit pecahan yang dibuang\n"
        f"{t}{t}constant SH{t}:{t}integer := MASTER_WIDTH - W;\n"
        f"{t}{t}-- setengah satuan terakhir yang dipertahankan: bit SH-1 bernilai 1\n"
        f"{t}{t}variable v_half{t}:{t}unsigned (127 downto 0) := (others => '0');\n"
        f"{t}begin\n"
        f"{t}{t}-- W = 128: tidak perlu dibulatkan.\n"
        f"{t}{t}if (SH <= 0) then\n"
        f"{t}{t}{t}return m;\n"
        f"{t}{t}end if;\n"
        f"{t}{t}-- m < 2**127, jadi penjumlahan tidak meluap; geser kanan SH bit membuang pecahan.\n"
        f"{t}{t}v_half(SH - 1) := '1';\n"
        f"{t}{t}return std_logic_vector(shift_right(unsigned(m) + v_half, SH));\n"
        f"{t}end atanhRound;\n"
        "end lutConstN;\n"
    )

# === MAIN ===

def main() -> int:
    """Writes lutConstN.vhd and golden_W<W>.txt for every W in WIDTHS (directory created if
    missing) and prints each path. Takes no arguments. Returns 0. Side effects: file writes,
    stdout."""
    GOLDEN_DIR.mkdir(parents=True, exist_ok=True)
    LUT_PATH.write_text(lutConstText(), encoding="ascii", newline="\n")
    print(LUT_PATH)
    for w in WIDTHS:
        path = GOLDEN_DIR / f"golden_W{w}.txt"
        path.write_text("\n".join(goldenLines(w)) + "\n", encoding="ascii", newline="\n")
        print(path)
    return 0


if __name__ == "__main__":
    sys.exit(main())
