# architecture-generic

Generic word-length copy of `../architecture/` (completed with FSM, framing, top-level, and
Quartus project): datapath, FSM, framing, and top-level `cordicNbit` take `generic (W : positive := 16)`,
W in {16, 24, 32}. Plan: `../PLAN-generic-width.md`.
Never edit `../architecture/` from here. Code lives in `datapath/<entity>/<entity>.vhd`,
`fsm/<entity>/<entity>.vhd`, `serial-comms/frame/<entity>/<entity>.vhd`, and `cordicNbit.vhd`.

- Tests: `bash tools/run_tests.sh <empty scratch dir> [../architecture]` compiles everything
  (datapath, `counterNbit`, `cordicFsmNbit`, UART, `frameRxNbit`, `frameTxNbit`, `timeTx`,
  `cordicNbit`) and runs every tb at W = 16, 24, 32 (plus `counterNbit` W = 5 and `timeTx_tb`,
  must end `ALL PASS`); the 2nd argument adds the cycle-by-cycle W = 16 regression against
  the original `cordicDatapath16bit`. After changing `tools/gen_golden.py`, run
  `py -3.13 -m unittest` in `tools/` and `py -3.13 gen_golden.py`.
- Synthesis (Quartus II 13.0sp1 `C:\altera\13.0sp1\quartus\bin64`, EP2C20F484C7, slow model):
  - Datapath alone (2026-11-19): W = 16 -> 260 LEs, 79.2 MHz; W = 32 -> 571 LEs, 46.5 MHz.
  - Full top-level `cordicNbit` at W = 32 (`quartus/`): 1,401 / 18,752 LEs (7 %), 675 registers,
    0 memory bits, Slow Model Fmax 53.15 MHz (setup slack +1.186 ns, hold slack +0.445 ns at 50 MHz).
- Timing closure (`cordicFsmNbit` + `quartus/cordicNbit.sdc`): `cordicFsmNbit` pulses `En` and
  `KInc` every 2nd `CLOCK_50` cycle during `ITER` (`T2 = 2*W + 1` clocks: 33 / 49 / 65 for W = 16 / 24 / 32),
  paired with `set_multicycle_path -setup -end 2` / `-hold -end 1` on `u_datapath/u_reg_*` and `u_counter`.

- **Read `convention.md` (same folder) before writing or editing any `.vhd` here.** It holds the
  layout, file structure, style rules and the recorded convention deviations (Indonesian comments,
  naming). Treat it as part of this file.

## Lessons

- 2026-11-16: `register16bit.vhd` used `"x0000"` for a 16-bit zero (invalid literal). Use
  `(others => '0')` or `x"0000"`. Why: the `x` must be outside the quotes.
- 2026-11-16: Don't claim `x"0000"` needs VHDL-2008. Why: hex bit-string literals are valid in
  VHDL-93 when the length is a multiple of 4; I told the user otherwise.
- 2026-11-16: Compile-check VHDL before reporting it fixed, with Questa FSE
  `C:\altera_lite\25.1std\questa_fse\win64\vcom -93` (`vlib work` first; `vsim -c` for testbenches).
  Why: 2026-11-18 found this simulator installed; an earlier entry wrongly said none existed.
- 2026-11-19: Lay out port blocks from `convention.md` itself (closing `);` at 4 tabs, `:` and
  comment columns aligned at tab width 4), not by copying an existing file. Why: copied
  register16bit's old 3-tab `);` and ragged columns into mux16bit2to1/shifter16bit; review caught it.
  Generic blocks too: check with `expand -t4` that the type column matches the port lines.
  Repeated 2026-11-19: `lut16bit4sel` generic in cordic_datapath sat one tab left of the ports;
  again in cordicDatapathNbit (generic `positive` in the direction column) and in 7 agent-made
  files, one agent reporting "already aligned". Before reporting, sweep every `.vhd` with
  `expand -t4` and compare the `:`/comment columns (entity 25/77, component 29/81).
- 2026-11-19: Guard a generic inside any elaboration-time function too (assert + skip the work),
  not only with a concurrent assert. Why: `constant TABLE := buildTable` runs first, so W = 33
  crashed with vsim-3421 before the concurrent assert could report.
- 2026-11-19: In vsim result greps match `\*\* Warning`/`\*\* Error`, never bare `Warning`.
  Why: run_tests.sh read the `Errors: 0, Warnings: 0` summary as a warning and failed a clean run.
- 2026-11-19: Give every concurrent assignment its own comment line, even in a group of similar
  ones. Why: cordic_datapath shared one comment across 2-3 assignments; review flagged it.
- 2026-11-19: Synthesize for the DE1 with Quartus II 13.0sp1 (`quartus_map`); 25.1std has no
  Cyclone II support. Why: review found 25.1std cannot target EP2C20F484C7.
