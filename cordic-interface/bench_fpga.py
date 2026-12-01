"""Benchmark: FPGA (through SerialBackend, as the GUI uses it) vs the Python bit-exact model.

For every function, `--points` inputs spread over the valid range; every input is run `--runs`
times on the FPGA and on the model. Reports the mean times and the accuracy against the real
(math library) value. Writes bench_results.csv and bench_summary.md next to this file.

Run: .venv/Scripts/python.exe bench_fpga.py --port COM8
"""

import argparse
import csv
import math
import re
import statistics
import sys
import time
from decimal import Decimal
from pathlib import Path

from PySide6.QtCore import QCoreApplication, QEventLoop, QTimer

import fpga_job
from fpga_job import INPUT_NAMES
from serial_backend import SerialBackend
from sim_runner import cordic
import cordic_wide  # noqa: E402  (sim_runner put ../cordic-sim-py on sys.path)

HERE = Path(__file__).resolve().parent
JOB_TIMEOUT_MS = 2000       # a whole job takes ~1.5 ms on the wire; this only catches a dead board
CLOCKS_RE = re.compile(r"\((\d+) clocks\)")


# === PURE ===

def inputGrid(func: str, count: int, width: int = fpga_job.FPGA_WIDTH) -> list:
    """Returns `count` ascending distinct inputs for func, evenly spread over its whole valid
    range (n = width, Q2.(width-2)), rounded to 4 decimals and pulled inward until every one
    passes fpga_job.checkInput. Raises ValueError on an unknown func or count < 2."""
    if func not in INPUT_NAMES:
        raise ValueError(f"unknown function {func!r}")
    if count < 2:
        raise ValueError("count must be at least 2")
    theta = cordic.thetaMax(width)
    if func in ("cosh", "sinh", "exp"):
        lo, hi = -theta, theta
    elif func == "atanh":
        lo, hi = -math.tanh(theta), math.tanh(theta)
    else:
        c = 1.0 if func == "ln" else 0.25
        lo, hi = c * math.exp(-2 * theta), 2 - c
    grid = []
    for i in range(count):
        t = round(lo + (hi - lo) * i / (count - 1), 4)
        centre = (lo + hi) / 2
        while True:
            try:
                fpga_job.checkInput(func, fpga_job.parseInput(repr(t), width), width)
                break
            except ValueError:
                t = round(t + (1e-4 if t < centre else -1e-4), 4)
        grid.append(t)
    return grid


def summarize(values: list) -> tuple:
    """Returns (mean, min, max) of values, all nan when values is empty. No side effects."""
    if not values:
        return (math.nan, math.nan, math.nan)
    return (statistics.fmean(values), min(values), max(values))


# === FPGA ===

class Runner:
    """Drives one SerialBackend job at a time and waits for it with a local event loop."""

    def __init__(self, backend: SerialBackend):
        self.backend = backend
        self.loop = QEventLoop()
        self.result = None
        self.timing = None
        self.error = None
        backend.resultReady.connect(lambda r: setattr(self, "result", dict(r)))
        backend.timingReady.connect(self._onTiming)
        backend.jobFailed.connect(self._onFailed)

    def _onTiming(self, timing):
        """Stores the timing texts plus the exact laptop round trip, ends the wait."""
        self.timing = dict(timing)
        self.timing["laptop_s"] = self.backend._laptop_s  # exact value, texts have 3 digits
        self.loop.quit()

    def _onFailed(self, reason):
        """Stores the failure reason, ends the wait."""
        self.error = reason
        self.loop.quit()

    def job(self, func: str, t: float):
        """Runs one FPGA job; returns (result texts, timing texts) or raises RuntimeError."""
        self.result = self.timing = self.error = None
        guard = QTimer()
        guard.setSingleShot(True)
        guard.timeout.connect(self.loop.quit)
        guard.start(JOB_TIMEOUT_MS)
        self.backend.startJob(func, repr(t))
        if self.error is None:
            self.loop.exec()
        guard.stop()
        if self.error is not None:
            raise RuntimeError(self.error)
        if self.result is None or self.timing is None:
            raise RuntimeError("job did not finish (no result or timing frame)")
        return self.result, self.timing


def floatModel(func: str, t: float, width: int = fpga_job.FPGA_WIDTH) -> tuple:
    """Returns (abs error vs the math library, seconds) of one double-precision model run
    (cordic.compute, n = width, no fixed-point format)."""
    start = time.perf_counter()
    res = cordic.compute(func, t, width)
    seconds = time.perf_counter() - start
    return abs(res.value - res.expected), seconds


def modelTime(func: str, t: float, width: int = fpga_job.FPGA_WIDTH) -> float:
    """Returns the wall-clock seconds of one bit-exact model run (cordic.compute, n = width)."""
    start = time.perf_counter()
    if width > fpga_job.FLOAT_MAX_WIDTH:
        cordic_wide.computeWide(func, Decimal(repr(t)), width)
        return time.perf_counter() - start
    cordic.compute(func, t, width, frac=width - 2, width=width)
    return time.perf_counter() - start


# === MAIN ===

def main(argv=None) -> int:
    """Runs the benchmark, prints the summary table, writes the CSV and markdown files."""
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--port", default="COM8")
    ap.add_argument("--baud", type=int, default=115200)
    ap.add_argument("--points", type=int, default=10, help="inputs per function")
    ap.add_argument("--runs", type=int, default=5, help="repeats of each input")
    ap.add_argument("--out", default=str(HERE))
    ap.add_argument("--arch", choices=("standard", "generic"), default="standard")
    ap.add_argument("--width", type=int, default=16, choices=fpga_job.VALID_WIDTHS,
                    help="word width W of the generic architecture (n = W, Q2.(W-2))")
    args = ap.parse_args(argv)
    suffix = "" if args.arch == "standard" else f"_w{args.width}"

    app = QCoreApplication(sys.argv[:1])
    backend = SerialBackend()
    backend.setArchMode(args.arch)
    if args.arch == "generic":
        backend.setWordWidth(args.width)
    backend.openPort(args.port, args.baud)
    if not backend.connected:
        print(f"cannot open {args.port}; ports: {backend.ports}")
        return 1
    runner = Runner(backend)
    width = backend._getWordWidth()
    rows = []
    for func in INPUT_NAMES:
        for t in inputGrid(func, args.points, width):
            laptop, t1, t2, py, pyf = [], [], [], [], []
            for _ in range(args.runs):
                py.append(modelTime(func, t, width))
                float_err, float_s = floatModel(func, t, width)
                pyf.append(float_s)
                res, timing = runner.job(func, t)
                laptop.append(timing["laptop_s"])
                t1.append(int(CLOCKS_RE.search(timing["t1"]).group(1)) / fpga_job.CLOCK_HZ)
                t2.append(int(CLOCKS_RE.search(timing["t2"]).group(1)) / fpga_job.CLOCK_HZ)
            value = float(res["value"])
            real = float(res["real"])
            rows.append({
                "func": func, "input": t, "fpga_value": value, "real": real,
                "abs_err": float(res["absErr"]), "model_match": res["modelMatch"],
                "float_err": float_err, "py_us": statistics.fmean(py) * 1e6,
                "pyfloat_us": statistics.fmean(pyf) * 1e6, "laptop_us": statistics.fmean(laptop) * 1e6,
                "t1_us": statistics.fmean(t1) * 1e6, "t2_us": statistics.fmean(t2) * 1e6,
            })
            print(f"{func:5s} {t:8.4f} err {rows[-1]['abs_err']:.2e} match {res['modelMatch']} "
                  f"py {rows[-1]['py_us']:.1f}us laptop {rows[-1]['laptop_us']:.0f}us "
                  f"T2 {rows[-1]['t2_us']:.2f}us", flush=True)
    backend.closePort()
    out = Path(args.out)
    writeCsv(out / f"bench_results{suffix}.csv", rows)
    writeSummary(out / f"bench_summary{suffix}.md", rows, args, width)
    print(f"wrote {out / f'bench_results{suffix}.csv'} and {out / f'bench_summary{suffix}.md'}")
    return 0


def writeCsv(path: Path, rows: list) -> None:
    """Writes one CSV line per case (means over the runs, times in microseconds)."""
    with open(path, "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)


def writeSummary(path: Path, rows: list, args, width: int) -> None:
    """Writes the per-function markdown table and the overall line."""
    lines = [f"# FPGA vs Python benchmark ({len(rows)} cases, {args.runs} runs each, "
             f"{args.port} @ {args.baud}, {args.arch} W = {width})", "",
             f"Times are means over the runs. Python fixed = bit-exact `cordic.compute` "
             f"(n = {width}, Q2.{width - 2}); Python float = same CORDIC in double precision, "
             f"n = {width}; float err = its mean abs err vs math library. "
             "FPGA T2 = core only (Start to Done), T1 = whole job incl. UART, laptop = "
             "serial round trip as the PC sees it.", "",
             "| func | cases | model match | mean abs err | max abs err | float err | "
             "Python fixed (µs) | Python float (µs) | FPGA T2 (µs) | FPGA T1 (ms) | laptop (ms) |",
             "|---|---|---|---|---|---|---|---|---|---|---|"]
    for func in INPUT_NAMES:
        r = [x for x in rows if x["func"] == func]
        lines.append(
            f"| {func} | {len(r)} | {sum(x['model_match'] for x in r)}/{len(r)} | "
            f"{statistics.fmean(x['abs_err'] for x in r):.2e} | "
            f"{max(x['abs_err'] for x in r):.2e} | "
            f"{statistics.fmean(x['float_err'] for x in r):.2e} | "
            f"{statistics.fmean(x['py_us'] for x in r):.1f} | "
            f"{statistics.fmean(x['pyfloat_us'] for x in r):.1f} | "
            f"{statistics.fmean(x['t2_us'] for x in r):.2f} | "
            f"{statistics.fmean(x['t1_us'] for x in r) / 1e3:.3f} | "
            f"{statistics.fmean(x['laptop_us'] for x in r) / 1e3:.3f} |")
    lines += ["", f"All: mean abs err {statistics.fmean(x['abs_err'] for x in rows):.2e}, "
              f"max {max(x['abs_err'] for x in rows):.2e}; "
              f"model match {sum(x['model_match'] for x in rows)}/{len(rows)}.", ""]
    path.write_text("\n".join(lines), encoding="utf-8")


if __name__ == "__main__":
    sys.exit(main())
