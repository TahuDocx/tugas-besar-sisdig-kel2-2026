# cordic-interface

PySide6 + QML GUI that talks to the FPGA over UART (QtSerialPort, default 115200 8N1).

- Run: `.venv/Scripts/python.exe main.py`. Tests: `.venv/Scripts/python.exe -m unittest -v`.
- `serial_codec.py` = pure byte format (TDD, no Qt): `3*(width//8) + 2`-byte request/reply frames
  (8 / 11 / 14 / 50 bytes for `width` in {16, 24, 32, 128}; `PLAN-frame-format.md` for W = 16;
  `toQ` is exact via `Fraction`, so Decimal/str inputs keep all 126 fraction bits at W = 128);
  W = 128 end to end: `fpga_job.py` uses `../cordic-sim-py/cordic_wide.py` (Decimal t from
  `parseInput`, Decimal value/error, 38 result digits) for widths > 32 and the float model below;
  `Main.qml` width box has 128-bit and the result texts wrap; the Simulator window stays float
  (n, width <= 64), so Main passes no width to it at 128;
  `encodeT`/`decodeRx` (old ASCII test path) are no longer used by the GUI. `fpga_job.py` = pure
  job logic: start values, input limits (bit-exact model at n = W, Q2.(W-2): in range and no
  overflow), post-processing on the laptop, result vs real value and vs the model's raw registers.
  `serial_backend.py` = QSerialPort bridge (`serial`): supports `archMode` (`"standard"` fixed
  16-bit vs `"generic"` with `wordWidth` in {16, 24, 32}); `startJob` sends one frame per Start
  click, 1 s reply timeout, `resultReady`/`jobFailed`; after an OK result it keeps the job open
  up to 100 ms for the 10-byte timing frame (`B1`, T1, T2 in 50 MHz clocks) and emits `timingReady`
  (FPGA T1, T2 and the laptop round trip). `test_serial_backend.py` drives it with a fake port
  (no board). UI in `CordicUI/Main.qml` (module `CordicUI`).
- Simulator window (`CordicUI/SimWindow.qml`, button "Simulator") runs `../cordic-sim-py/cordic.py`
  via `sim_runner.py` (imports the sibling folder, never copies it) + `sim_backend.py` (`sim`).
  Tab "Error vs iterations": QML `Canvas` log plot of `errorSweep` at this t, plus `worstSweep`
  (worst case over 101 inputs of the sweep script's `tGrid`; fixed mode drops inputs that
  overflow). Min n = `minIterations` = the sweep script's `cheapestN` on the worst-case series.
- Fake-FPGA check (no board): a loopback script that swaps `SerialBackend._port` for a fake
  answering with the model's registers; offscreen Qt has no fonts, render on the default
  platform.

## Convention deviations

- Same as `../cordic-sim-py/CLAUDE.md`: Python docstrings inside the `def`; functions
  `camelCase`. Qt property getters are private `_getX` and exposed via `Property`.
- QML: `//` comment directly above each JS function (QML has no docstring form).

## Lessons

- 2026-11-17: Never `sys.path.insert(0, ...)` in an imported module (use `append`), and locate
  app files with `Path(__file__)`, never `sys.path[0]`. Smoke-test by launching `main.py` itself,
  not a copy of its setup. Why: sim_runner's insert made main.py look for QML in cordic-sim-py
  ("No module named Example"); the smoke test set the import path itself, so it missed this.
- 2026-11-17: In QML never blanket-sed `var` -> `let`; it also rewrites `property var`
  (invalid). Edit JS `var`s only. Why: sed turned `property var fixedPts` into `property let`.
- 2026-11-17: In render/smoke scripts find QML controls with `o.inherits("QQuickTextField")`,
  never `className()` (styled controls are `TextField_QMLTYPE_n`). Import `PySide6.QtQuick`
  so the root is a `QQuickWindow` (has `grabWindow`). Why: two scratch renders found nothing.
- 2026-11-24: Render QML screenshots on the default Windows platform, never
  `QT_QPA_PLATFORM=offscreen` (no fonts: every glyph is a box), and load `Main` like `main.py`
  does, then reach `SimWindow` through it. Why: an offscreen render was unreadable, and loading
  `SimWindow` alone left its function box empty.
