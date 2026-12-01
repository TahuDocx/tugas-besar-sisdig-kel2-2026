"""Plots bench_results.csv: error and time per function (bench_error.png, bench_time.png).

Run with a Python that has matplotlib (python.org 3.13), not the project venv.
"""

import csv
import statistics
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

HERE = Path(__file__).resolve().parent
FUNCS = ["cosh", "sinh", "exp", "atanh", "ln", "sqrt"]


def load() -> list:
    """Returns the CSV rows with numeric fields as floats."""
    with open(HERE / "bench_results.csv", newline="") as f:
        rows = list(csv.DictReader(f))
    for r in rows:
        for k in r:
            if k not in ("func", "model_match"):
                r[k] = float(r[k])
    return rows


def perFunc(rows: list, key: str, stat=statistics.fmean) -> list:
    """Returns stat of column key for each function in FUNCS."""
    return [stat(r[key] for r in rows if r["func"] == f) for f in FUNCS]


def sci(v: float) -> str:
    """Returns v as a short bar label: 3 significant digits, no exponent padding."""
    if v < 0.01:
        return f"{v:.2e}"
    return f"{v:,.0f}" if v >= 100 else f"{v:.3g}"


def label(ax, bars, size: float = 6) -> None:
    """Writes each bar's value above it (rotated 90 degrees to fit)."""
    ax.bar_label(bars, labels=[sci(b.get_height()) for b in bars], rotation=90, fontsize=size,
                 padding=2)


def plotError(rows: list) -> None:
    """Grouped bars (log y): mean and max abs error of the FPGA vs mean of the float model."""
    fig, ax = plt.subplots(figsize=(8, 4.6))
    w = 0.27
    xs = range(len(FUNCS))
    label(ax, ax.bar([x - w for x in xs], perFunc(rows, "abs_err"), w,
                     label="FPGA = fixed model (mean)"))
    label(ax, ax.bar(list(xs), perFunc(rows, "abs_err", max), w, label="FPGA = fixed model (max)"))
    label(ax, ax.bar([x + w for x in xs], perFunc(rows, "float_err"), w,
                     label="Python float (mean)"))
    ax.set_yscale("log")
    ax.set_xticks(list(xs), FUNCS)
    ax.set_ylabel("abs error vs math library")
    ax.set_title("Error per function (10 inputs each, n = 16, Q2.14)")
    ax.set_ylim(top=1e1)
    ax.legend(fontsize=8, ncol=3, loc="upper center")
    ax.grid(axis="y", alpha=0.3)
    fig.tight_layout()
    fig.savefig(HERE / "bench_error.png", dpi=150)


def plotTime(rows: list) -> None:
    """Grouped bars (log y): mean time per job of each implementation, in microseconds."""
    fig, ax = plt.subplots(figsize=(9, 4.8))
    series = [("FPGA core T2", "t2_us"), ("Python float", "pyfloat_us"),
              ("Python fixed", "py_us"), ("FPGA job T1 (UART)", "t1_us"),
              ("Laptop round trip", "laptop_us")]
    w = 0.16
    xs = range(len(FUNCS))
    for i, (label_, key) in enumerate(series):
        label(ax, ax.bar([x + (i - 2) * w for x in xs], perFunc(rows, key), w, label=label_))
    ax.set_yscale("log")
    ax.set_xticks(list(xs), FUNCS)
    ax.set_ylabel("mean time per job (µs)")
    ax.set_title("Time per function (mean of 10 inputs x 5 runs)")
    ax.set_ylim(top=1e6)
    ax.legend(fontsize=8, ncol=3, loc="upper center")
    ax.grid(axis="y", alpha=0.3)
    fig.tight_layout()
    fig.savefig(HERE / "bench_time.png", dpi=150)


def loadWidth(width: int) -> list:
    """Returns the rows of bench_results_w<width>.csv with numeric fields as floats."""
    with open(HERE / f"bench_results_w{width}.csv", newline="") as f:
        rows = list(csv.DictReader(f))
    for r in rows:
        for k in r:
            if k not in ("func", "model_match"):
                r[k] = float(r[k])
    return rows


def plotWidths() -> None:
    """Generic architecture at W = 16, 24, 32: per-function error (bars: FPGA mean, dots: Python
    float mean) and mean time per implementation, both log y."""
    widths = (16, 24, 32, 128)
    data = {w: loadWidth(w) for w in widths}
    fig, ax = plt.subplots(figsize=(10, 5.2))
    bw = 0.2
    xs = range(len(FUNCS))
    for i, w in enumerate(widths):
        xpos = [x + (i - 1.5) * bw for x in xs]
        label(ax, ax.bar(xpos, perFunc(data[w], "abs_err"), bw, label=f"FPGA W = {w}"), 5)
        floats = perFunc(data[w], "float_err")
        ax.plot(xpos, floats, "k_", ms=10, label="Python float (same n)" if i == 0 else None)
        for x, v in zip(xpos, floats):
            ax.annotate(sci(v), (x, v), rotation=90, fontsize=5, ha="center", va="top",
                        xytext=(0, -3), textcoords="offset points")
    ax.set_yscale("log")
    ax.set_xticks(list(xs), FUNCS)
    ax.set_ylabel("mean abs error vs real value")
    ax.set_title("Error per function, generic architecture (n = W)")
    ax.set_ylim(top=1e6)
    ax.legend(fontsize=8, ncol=3, loc="upper center")
    ax.grid(axis="y", alpha=0.3)
    fig.tight_layout()
    fig.savefig(HERE / "bench_error_widths.png", dpi=150)

    fig, ax = plt.subplots(figsize=(9, 4.8))
    series = [("FPGA core T2", "t2_us"), ("Python float", "pyfloat_us"),
              ("Python fixed", "py_us"), ("FPGA job T1 (UART)", "t1_us"),
              ("Laptop round trip", "laptop_us")]
    bw = 0.16
    for i, (label_, key) in enumerate(series):
        vals = [statistics.fmean(r[key] for r in data[w]) for w in widths]
        label(ax, ax.bar([j + (i - 2) * bw for j in range(len(widths))], vals, bw, label=label_))
    ax.set_yscale("log")
    ax.set_xticks(range(len(widths)), [f"W = {w}" for w in widths])
    ax.set_ylabel("mean time per job (µs)")
    ax.set_title("Time per job, generic architecture (mean of all 60 cases)")
    ax.set_ylim(top=1e6)
    ax.legend(fontsize=8, ncol=3, loc="upper center")
    ax.grid(axis="y", alpha=0.3)
    fig.tight_layout()
    fig.savefig(HERE / "bench_time_widths.png", dpi=150)


if __name__ == "__main__":
    data = load()
    plotError(data)
    plotTime(data)
    if all((HERE / f"bench_results_w{w}.csv").exists() for w in (16, 24, 32, 128)):
        plotWidths()
