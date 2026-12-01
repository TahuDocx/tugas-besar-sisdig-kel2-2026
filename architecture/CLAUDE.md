# architecture

VHDL for the CORDIC core (Terasic DE1). Code lives in `datapath/<entity>/<entity>.vhd` and
`fsm/<entity>/<entity>.vhd`; datapath top is `datapath/cordicDatapath16bit/`, controller
`fsm/cordicFsm/` (2-bit binary FSM, design in `docs/fsm/` and `cordic_fsm_schematic.svg`). UART in `serial-comms/uart/`.
Top level `cordic16bit.vhd` (+ `_tb`), Quartus project in `quartus/` (`quartus_sh --flow compile
cordic16bit` inside it), timing counters T1/T2 and `timeTx` in `serial-comms/frame/timeTx/`.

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
  Repeated 2026-11-19: `lut16bit4sel` generic in cordic_datapath sat one tab left of the ports.
- 2026-11-19: Give every concurrent assignment its own comment line, even in a group of similar
  ones. Why: cordic_datapath shared one comment across 2-3 assignments; review flagged it.
- 2026-11-19: Synthesize for the DE1 with Quartus II 13.0sp1 (`quartus_map`); 25.1std has no
  Cyclone II support. Why: review found 25.1std cannot target EP2C20F484C7.
- 2026-11-26: Before defining a time point on `uart_tx`/`uart_rx`, read their VHDL: `uart_tx`
  drops `o_BUSY` at the start of the stop bit (not its end), keeps its prescaler between bytes
  (each later byte of a frame takes ~216 clocks longer than the first), and `uart_rx.o_BUSY` is
  `'U'` until the first reception, so detect its rising edge with `/= '1'`, not `= '0'`. Check a
  derived time (T1) against a measurement in the testbench, never a formula. Why: expected ZDone
  after 7 received bytes (it is 6), a T1 formula 1500 clocks off, and T1 = 0 on the first job.
- 2026-12-01: Re-style VHDL with a script that parses the old text, and check it by diff: it left
  a duplicate `end rtl;`. Why: the tail block already held `end rtl;`; vcom caught it.
- 2026-12-01: `sed -i` here drops CRLF (files are CRLF): re-add with `sed -i 's/$/\r/'` and check
  `file`. Why: cordic16bit.vhd went LF after two `sed -i` edits.
- 2026-12-01: Before judging a vsim run, delete the work library and recompile everything; vsim
  reuses a stale `_opt`. Why: a failed compile left `_opt`, and a fresh run still showed old results.
- 2026-12-01: Take the VHDL compile order from `quartus/*.qsf` (`VHDL_FILE` lines), never from memory.
  Why: skipped `fsm/register4bit`, so `cordicFsm` had an unbound component, `Done` stayed `U`, and
  `cordic16bit_tb` showed 59 false FAILs.
- 2026-11-24: In testbenches, wait a few ns after changing inputs before the rising clock edge.
  Why: `e <= '1'; clk <= '1'` in one delta made the register sample old logic; 10 false FAILs.
