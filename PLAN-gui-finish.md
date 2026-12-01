# Plan: finish the GUI (frames, limits, result vs real value, min-n rule)
Date: 2026-11-24. Status: done

Goal: the main window sends one request frame per click of Start and shows the FPGA result
next to the real value with the error; inputs outside the Q2.14 limits are refused; the
simulator picks min n by the sweep script's rule.
Done when: `.venv/Scripts/python.exe -m unittest -v` in `cordic-interface/` passes, and
`main.py` launched offscreen loads both windows with no QML errors; a fake-FPGA loopback test
(reply built from the model) shows value, real value and error in the result panel.
Constraints:
- Covers DRAFT.MD open gaps 2 (GUI frames + laptop post-processing), 3 (input limits),
  4 (min-n rule). FPGA files are off-limits (another session works on the FSM).
- FPGA format: n = 16, Q2.14 (frac 14, width 16), 115200 8N1. Frames: `serial_codec.py`.
- Conventions: `cordic-interface/CLAUDE.md` (camelCase functions, docstring inside def,
  `# === GROUP ===` banners, QML `//` comment above each JS function), 4-space indent.

Facts:
- Valid input = model `cordic.compute(func, t, 16, frac=14, width=16)` has `in_range` and no
  `overflow`: verified tool run (ln 0.99996 ok, 0.10685 out; sqrt 1.74998 overflows; cosh
  1.1182 out; atanh 0.807 out). Limits: thetaMax(16) = 1.11811, tanh = 0.80691,
  ln lo = e^(-2 thetaMax) = 0.10686, sqrt lo = 0.02672: verified tool run.
- `iterative_vs_error_simulation.py` imports only stdlib + cordic at top (matplotlib inside
  plot functions), so `sim_runner` can import `tGrid`/`cheapestN`: verified lines 15-24.
- `Main.qml` unchanged since commit of 2026-11-17: verified `git log`.
Decisions:
- New pure module `cordic-interface/fpga_job.py` (start values, input check, post-processing,
  result comparison) over putting it in `serial_codec.py`: codec stays bytes-only.
- Input check by running the bit-exact model over a hard-coded range table: it catches the
  rounding edge (ln 0.99998 rounds X0 to 2.0) exactly. Range text is for display only.
- FPGA check compares raw Xn, Yn, Zn with the model's last step (bit-exact); the shown value
  uses float post-processing (sqrt = Xn / K in double, more exact than the model's integer
  multiply).
- Frames replace the ASCII test path in the main window (`sendT`, line-end box removed); RX
  bytes outside frames still show in the console as text/hex. Switch back if the user wants
  the ASCII path kept.
- Simulator min n = `cheapestN` over the worst-case error across the valid t range (grid of
  101 points). Fixed-point grid = the FPGA input limits when width/frac = 16/14, else the
  sweep script's `tGrid`.
Left out:
- FPGA top level (DRAFT.MD gap 1) and the design-doc update (gap 5).

## Steps
- [x] 1. `fpga_job.py` + `test_fpga_job.py` (TDD). Check: tests red first, then green.
  Result: 21 + 7 NotImplementedError, then 30 OK.
- [x] 2. Simulator worst-case sweep in `sim_runner.py` + tests (TDD), `sim_backend.sweep`,
  `SimWindow.qml` label/plot. Check: tests green. Result: 11 red, then OK; ln worst at
  n = 16 = 1.13e-3, min n (tol 1e-3) = 13; sweep 0.1 s at n = 16, 1 s at n = 64.
- [x] 3. `serial_backend.py`: `startJob(func, t_text)`, reply parsing, 1 s reply timeout,
  `resultReady` signal; `Main.qml` function/input/Start row and result panel.
  Check: offscreen launch, fake-FPGA loopback script shows the result. Result: no QML errors;
  loopback: 6 functions match the model, corrupt reply flagged MISMATCH, rejected request,
  ln 1.0 refused, silent FPGA timed out. Renders checked on the Windows platform.
- [x] 4. Docs: `cordic-interface/CLAUDE.md`, DRAFT.MD gaps 2-4 to Done.

Stop and ask if: a test fails twice for the same cause; DRAFT.MD or a GUI file changes
underneath.
