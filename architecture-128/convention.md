# architecture: VHDL conventions

Derived from the 16-bit code in `../architecture/datapath/` (`register16bit`, `counter4bit`,
`fullAdder16bit`); in this folder their generic successors are `registerNbit`, `fullAdderNbit`.
Global rules in `~/.claude/CLAUDE.md` still apply except where "Convention deviations" says otherwise.

## Layout

- One entity per folder: `datapath/<entity>/<entity>.vhd`. Folder, file and entity name are identical.
  Exceptions here: `datapath/lutNbit/` holds `lutConstN`, `atanhLutNbit`, `shiftLut` (+ tbs);
  `datapath/cordicDatapathNbit/` also holds `regression16_tb.vhd`.
- Entity names: `camelCase` with the bit width as suffix (`counter4bit`); generic-width entities
  use `Nbit` (see deviations). `shiftLut` has no suffix: its output is always 5 bits.
- Target board: Terasic DE1 (Cyclone II). Pins: `docs/de1/`.
- Constant tables go in a package `<name>Const` (file `<name>Const.vhd`) in the folder of the
  entity that uses them, e.g. `lutNbit/lutConstN.vhd`. Constants `UPPERCASE`, types
  `PascalCase`. Compile the package before the entity.

## File structure (follow `registerNbit.vhd` / `counter4bit.vhd`)

1. `-- Library` banner, then `library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;`
   (drop `numeric_std` if unused).
2. `-- Define entity` banner, then the entity.
3. `-- Define architecture` banner, then the architecture.

## Style

- Keywords lowercase (`entity`, `port`, `signal`, `rising_edge`).
- Indent with tabs. Port block: `port<tab>(` then one port per line, indented 4 tabs and
  tab-aligned as `Name : dir type`, closing `);` indented 4 tabs too, one `--` comment per port.
- Architecture name `rtl` for clocked or register-style logic. `behavioral` for pure combinational
  logic. `structural` for a top level that only wires components (`cordicDatapathNbit`, as the
  original `cordicDatapath`). `sim` for testbenches.
- Port names `PascalCase`: `En` (enable), `Res` (reset, synchronous, active high), `Clk` (clock),
  `A`/`B` (data in), `Data`/`Count`/`S` (data out). Keep this order for control ports: `En, Res, Clk`.
- Internal signals: `v_` prefix + `snake_case` (`v_data`, `v_count`, `v_carry`). A typed copy of
  an output (`unsigned` for arithmetic) is cast on assignment to the port.
- Sequential process: sensitivity list `(Clk)` only, `if rising_edge(Clk)`, synchronous reset
  checked first (reset beats enable), then enable. Output is a concurrent assignment from the internal
  signal below the process.
- Zero values: `(others => '0')` or `x"0000"` (hex literal, valid in VHDL-93, length multiple of 4).
  Never `"x0000"`.
- Write `if (cond)` and `rising_edge(Clk)` with the same spacing everywhere.
- Prefer `for ... generate` over copy-pasted bit slices.
- Import `numeric_std` only if the file uses `unsigned`/`signed`.
- A comment above every process, `if` branch and concurrent assignment saying what it does.
- Testbenches: `<entity>/<entity>_tb.vhd`, entity `<entity>_tb`, generic `W` like the unit under
  test, end with `report "PASS"` or `report "FAIL ..." severity failure`. Run each with
  `vsim -c -gW=<W>` for W = 16, 24, 32 (user, 2026-11-19).

## Convention deviations

- Comments are in **Indonesian** (existing code), not English. Why: all existing `.vhd` comments are.
  Keep Indonesian for `.vhd` in this folder. Identifiers stay English.
- VHDL has no `.h`/C-style docstrings, so the global docstring rule is replaced by the per-port
  and per-block `--` comments above.
- Naming: ports `PascalCase`, entities `camelCase`, signals `snake_case`. This replaces the global
  "`PascalCase` types only" rule. Why: it matches existing code and the DE1/Quartus habit.
- `serial-comms/uart/` keeps its own naming: `i_`/`o_`/`r_`/`s_` prefixes, UPPERCASE names,
  English comments, architecture `behavior`. Layout rules (banners, tabs, port block) still apply.
  Why: adapted UART code, already working; renaming ~500 lines risks breaking it (user, 2026-11-19).
- **Generic word length** (this folder only; user, 2026-11-19). Datapath, FSM, framing, and
  top-level entities take `generic (W : positive := 16)` (or `W : positive := 5` for `counterNbit`)
  and are named `<name>Nbit` (`registerNbit`, `fullAdderNbit`, `muxNbit2to1`, `shifterNbit`,
  `counterNbit`, `atanhLutNbit`, `cordicDatapathNbit`, `cordicFsmNbit`, `frameRxNbit`,
  `frameTxNbit`, `cordicNbit`) instead of a fixed width.
  Format is Q2.(W-2), iterations n = W, W in {16, 24, 32}. Iteration index `K` and shift amount
  are 5 bits for every W (k <= 31, shift <= 30). `cordicFsmNbit` steps every 2nd clock during
  `ITER` (`T2 = 2*W + 1` clocks). Framing uses `3*(W/8) + 2` bytes (8 / 11 / 14) big-endian;
  `timeTx` remains 10 bytes (`B1`, 32-bit `T1`, 32-bit `T2`, XOR). LUT package is `lutConstN`
  (a Q2.30 master table rounded to W bits), so both trees compile into one library. Golden
  vectors come from `tools/gen_golden.py` (imports `../cordic-sim-py/cordic.py`). Why: one source
  for all widths. Guard: `atanhLutNbit`, `cordicDatapathNbit`, `cordicFsmNbit` assert `4 <= W <= 32`;
  `frameRxNbit`, `frameTxNbit`, `cordicNbit` assert `W in {16, 24, 32}`.
- Python in `tools/` follows `../cordic-sim-py` style: docstring inside the `def`, functions
  `camelCase`, banners `# === GROUP ===`, `unittest` test names `snake_case` (majority there).
- Untouched copies (still fixed width): `counter4bit`, `counter8bit`, `flipFlop`, `register4bit`,
  `serial-comms/uart/`, `serial-comms/frame/timeTx/`.
- None else. `fullAdderNbit.vhd` keeps the gate-level ripple-carry `generate` loop of
  `fullAdder16bit` (restyled 2026-11-16).
