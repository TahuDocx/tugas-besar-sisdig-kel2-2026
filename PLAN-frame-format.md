# Plan: UART frame format (laptop <-> DE1)
Date: 2026-11-24. Status: done

Goal: binary request/reply frames between `cordic-interface/` and the DE1, encoded and decoded on
both sides, with resync by idle timeout (FPGA) and header scan + checksum (laptop).
Done when: `cordic-interface` unittests pass (`.venv/Scripts/python.exe -m unittest -v`), and
Questa `vsim -c` reports `PASS` with 0 errors for `frameRx_tb` and `frameTx_tb`.
Constraints:
- Request (8 bytes): header `0xA0` rotation / `0xA1` vectoring, X0, Y0, Z0 (Q2.14, two's
  complement, high byte first), checksum = XOR of bytes 0-6 (user, 2026-11-24).
- Reply (8 bytes): header `0xB0` ok / `0xBE` bad request checksum, Xn, Yn, Zn (zeros when bad),
  checksum (user, 2026-11-24).
- FPGA drops a partial request after `TIMEOUT_CLKS` idle clocks = 2 bytes =
  `2 * 10 * CLKS_PER_BIT` = 8680 at 115200 baud.
- VHDL-93, Questa FSE `C:\altera_lite\25.1std\questa_fse\win64\` (`vlib work` first).
  New frame entities follow `architecture/convention.md` (Indonesian comments, `PascalCase`
  ports, `v_` signals, tabs). `serial-comms/uart/` keeps its own naming (convention deviation).
- Python: `cordic-interface/CLAUDE.md` deviations (camelCase functions, docstring inside def).
- Keep `encodeT`/`decodeRx` (the GUI still sends `t` as ASCII for testing until gap 3).

Facts:
- `uart_rx` has no byte-ready output; bytes only go to a 256-entry log: verified
  `architecture/serial-comms/uart/uart_rx.vhd:101-113`.
- `uart_tx` takes `i_START` when idle; `o_BUSY` rises on that clock edge and falls mid stop bit;
  back-to-back bytes still get a full stop bit (prescaler not reset): verified
  `uart_tx.vhd:40-97` + Questa run 2026-11-24 (TX bit = 434 clocks).
- Vectors (Python, `floor(v * 2^14 + 0.5)`, 1/K for n = 16 = 19784 = 0x4D48): verified tool run
  - cosh 0.5 request: `A0 4D 48 00 00 20 00 85`
  - atanh -0.5 request: `A1 40 00 E0 00 00 00 01`
  - ln 0.5 request: `A1 60 00 E0 00 00 00 21`
  - reply ok Xn=4D48 Yn=FFFF Zn=8000: `B0 4D 48 FF FF 80 00 35`; reply bad: `BE 00*6 BE`
Decisions:
- Strobe added to `uart_rx` (`o_VALID` pulse + `o_BYTE`) over decoding `o_BUSY` + log memory:
  simpler and exact. Switch if the user wants `uart_rx` untouched.
- Frame entities in `architecture/serial-comms/frame/` (`frameConst.vhd`, `frameRx/`, `frameTx/`),
  names without width suffix like `cordicFsm` (protocol blocks, no data width).
- Laptop resync by header scan + checksum, no timeout: a stream parser needs no clock.
- Testbenches in the repo as `<entity>/<entity>_tb.vhd` (user OK'd this form for
  `architecture-generic`, 2026-11-19).
Left out:
- Top-level wiring frameRx -> FSM -> frameTx: gap 2 (FSM not written yet).
- Building start values from function + t and post-processing: gap 3.
- GUI changes: gap 3.

## Steps
- [x] 1. Python interface + tests (main). `cordic-interface/serial_codec.py` stubs,
  `cordic-interface/test_serial_codec.py` new cases. Check: new tests fail with
  NotImplementedError, old tests pass. Result: 24 errors NotImplementedError, 14 pass.
- [x] 2. Python implementation (main). Check: all `cordic-interface` tests pass.
  Result: 71 tests OK.
- [x] 3. VHDL interface (main): `architecture/serial-comms/frame/frameConst.vhd`, entity
  declarations of `frameRx`, `frameTx`. Check: `vcom -93` compiles. Result: 0 errors, 0 warnings.
- [x] 4. VHDL implementation + testbenches (sonnet agent): `uart_rx.vhd` strobe, `uart.vhd`
  component update, `frameRx`/`frameTx` architectures, `frameRx_tb.vhd`, `frameTx_tb.vhd`.
  Check: both tbs print `PASS`, `Errors: 0`; `uart.vhd` still compiles. Result: PASS both;
  red runs on the stubs: 30 / 25 FAILs; 3 mutants caught.
- [x] 5. Main verifies: reads every diff, reruns tbs, checks conventions with `expand -t4`;
  updates DRAFT.MD gap 1. Result: 10 files `Errors: 0, Warnings: 0`, both tbs PASS,
  `uart_baud_tb` regression PASS, no space-indented lines. Known: `o_BYTE` comment one tab
  right (its default value is too long for the column).

Stop and ask if: a testbench fails twice for the same cause; a verified fact turns out false;
a file changes underneath.
