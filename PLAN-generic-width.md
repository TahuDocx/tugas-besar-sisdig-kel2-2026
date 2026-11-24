# Plan: generic word-length CORDIC datapath
Date: 2026-11-19. Status: done

Goal: a copy of `architecture/` in `architecture-generic/` whose datapath takes the word length
as a generic `W` (16, 24, 32), bit-exact with `cordic-sim-py/cordic.py` at every width.
Done when: for each W in {16, 24, 32}, `vsim -c -gW=<W> cordicDatapathNbit_tb` reports
`PASS` for every golden case (all steps k = 0..W), every leaf testbench reports `PASS`, and
the W = 16 regression testbench shows `architecture/` and `architecture-generic/` give the
same X, Y, Z on every cycle.
Constraints:
- Original `architecture/` is off-limits (another session edits it). Only read from it.
- Format Q2.(W-2): 1 sign + 1 integer + (W-2) fraction bits; iterations n = W.
- Shift schedule = `cordic.schedule(n)`; iteration index port `K` and shift amount are 5 bits
  for every W (n <= 32 -> k <= 31, shift <= 30).
- VHDL-93 (`vcom -93`), Questa FSE `C:\altera_lite\25.1std\questa_fse\win64\` (`vlib work`
  first). Style: `architecture-generic/convention.md` (tabs, port block at 4 tabs, Indonesian comments,
  `v_` signals, `PascalCase` ports), plus the deviations added in step 2.
- Entity names: `<name>Nbit` with `generic (W : positive := 16)` (user, 2026-11-19).
- Testbenches in the repo: `<entity>/<entity>_tb.vhd`, entity `<entity>_tb` (user, 2026-11-19).

Facts:
- User choices: generic W over fixed 24/32 copies; LUT from a Q2.30 master table: user, 2026-11-19.
- `schedule(16)` and `schedule(24)` are prefixes of `schedule(32)`: verified (cordic.py run).
- `schedule(32)` = 1,2,3,4,4,5,...,13,13,14,...,30: verified (cordic.py run).
- Master Q2.30 atanh table = jsRound(atanh(2^-i) * 2^30) over schedule(32):
  589812981, 274247419, 134923406, 67196451, 67196451, 33565361, 16778582, 8388779,
  4194325, 2097155, 1048576, 524288, 262144, 131072, 131072, 65536, 32768, 16384, 8192,
  4096, 2048, 1024, 512, 256, 128, 64, 32, 16, 8, 4, 2, 1: verified (cordic.py run).
- Entry for W: `(M + 2^(sh-1)) / 2^sh` with `sh = 32 - W` (sh = 0 -> M) equals cordic.py's
  `jsRound(atanh(2^-i) * 2^(W-2))` for every k < W at W = 16, 24, 32 (0 mismatches): verified.
- Max master entry 589812981 < 2^31 - 1, so VHDL `integer` holds it: verified.
- cordic.py datapath: `run()` loads inputs with jsRound + wrap, d from z sign (rotation) or
  y sign (vectoring), `x,y,z = wrap(x + d*ys), wrap(y + d*xs), wrap(z - d*lut[k])`, ashr shift:
  verified `cordic-sim-py/cordic.py:135-175`.
- 16-bit entities to generalize: register16bit, mux16bit2to1, fullAdder16bit, shifter16bit
  (hand-written 16-case select), lut16bit4sel + lutConst, cordic_datapath.vhd (top
  `cordicDatapath`, K 4 bits): verified `architecture/datapath/`.
- `architecture/fsm/cordic_FSM.vhd` is empty (0 lines): verified 2026-11-19 14:27.
- Questa FSE vcom 2025.2 runs: verified. Accuracy per width (cosh, worst case): 16 -> 5.6e-4,
  24 -> 3.0e-6, 32 -> 1.8e-8; est. LEs 624 / 784 / 912 (3.3 / 4.2 / 4.9 % of DE1): verified
  (`iterative_vs_error_simulation.py --widths 16 24 32`).
- `architecture/datapath/cordic_datapath.vhd` changed at 14:31 by live session `9ed18882`:
  verified. It is not stable yet.
Decisions:
- 5-bit K/shift ports for all W over a clog2(W) width: one port shape, no width function.
  Switch if W > 32 is ever needed.
- Log shifter (5 `generate` stages of 1, 2, 4, 8, 16, sign fill) over a W-case select: scales
  with W. A stage with 2^j >= W fills all bits with the sign (if-generate, no null slices).
- LUT table built in the LUT entity's architecture by a function over the package's master
  integer table (constrained `array (0 to 31) of std_logic_vector(W-1 downto 0)`); VHDL-93 has
  no package generics. Switch if Quartus rejects the elaboration-time function.
- Package renamed `lutConstN` (not `lutConst`) so both trees compile into one library for the
  regression test.
- Golden vectors as hex text files read with `std.textio` + `ieee.std_logic_textio.hread` over
  a generated VHDL constant package: one tb serves all W. Hex avoids VHDL integer's missing -2^31.
Left out:
- FSM and iteration counter: the original FSM is empty; do it after the 16-bit FSM exists.
- `counter4bit`/`counter8bit`, `flipFlop`, `register4bit`, `serial-comms/uart`: copied as is.
- Quartus synthesis, timing, pin assignment: needs Quartus 13.0sp1 (Cyclone II), not checked here.
- Seven-segment/UART output of 24/32-bit results.
Ask me: none open.

## Steps
- [x] 1. Snapshot (14:39, other session finished; diff -r empty) `architecture/` into `architecture-generic/`
  - Files: `c:\Kuliah ITB\Semester 3\Sistem Digital\Tugas Besar\architecture-generic\` (new).
    Model: main. Depends on: none.
  - Do: wait until `architecture/datapath/cordic_datapath.vhd` mtime is >= 10 min old and session
    `9ed18882` transcript is idle >= 10 min; then `cp -r architecture architecture-generic`.
  - Check: `diff -r architecture architecture-generic` prints nothing.
- [x] 2. Record (CLAUDE.md 28 lines, convention.md 68) deviations in `architecture-generic/CLAUDE.md` and `convention.md`
  - Files: those two. Model: main. Depends on: 1.
  - Do: entity names `<name>Nbit`, `generic (W : positive := 16)` as the first generic; K and
    shift ports 5 bits; package `lutConstN`; testbenches `<entity>_tb.vhd` allowed, run with
    `vsim -c -gW=<W>`; tools in `architecture-generic/tools/`. Keep each file < 200 lines.
  - Check: `wc -l` < 200 for both.
- [x] 3. Golden (10 tests OK; 251/363/475 lines; 0x2328 = 9000) generator + vectors
  - Files: `architecture-generic\tools\gen_golden.py`, `architecture-generic\tools\test_gen_golden.py`,
    `architecture-generic\datapath\golden\golden_W16.txt`, `..._W24.txt`, `..._W32.txt`.
    Model: sonnet. Depends on: 2.
  - Do: test first (W=16 LUT == the 16 `ATANH_LUT` values in `architecture/datapath/lut16bit4sel/lutConst.vhd`;
    every hex line has W/4 digits). Generator imports `cordic-sim-py/cordic.py`; per W, cases
    cosh/sinh at t in {-1.0, -0.5, 0.0, 0.3, 0.9, 1.1}, atanh at {-0.7, 0.0, 0.5}, ln at {0.5, 2.0},
    sqrt at {0.25, 2.0}, via `cordic.compute(func, t, n=W, frac=W-2, width=W).run`.
    Line format per case: `C <mode 0|1>` then W+1 lines `k x y z` (k decimal, x y z hex, W bits).
    Also one `L k shift atanh` line per k < W.
  - Check: `py -3.13 -m unittest -v` in `tools/` all OK.
- [x] 4a. `registerNbit`, `muxNbit2to1`, `fullAdderNbit` + testbenches  (parallel with 4b, 4c)
  — 9x PASS rerun by main; carry mutant 232 errors, register mutant 11.
  - Files: `architecture-generic\datapath\{registerNbit,muxNbit2to1,fullAdderNbit}\*.vhd`; delete
    the copied 16-bit folders of these three. Model: sonnet. Depends on: 2.
  - Do: same ports as the 16-bit versions with `W-1 downto 0`; tb per entity vs `numeric_std`
    reference (adder: 200 pseudo-random pairs + corners 0, -1, max, min, both Cin).
  - Check: tb written and run first (fails: entity missing), then `PASS` at W = 16, 24, 32.
- [x] 4b. `shifterNbit` + testbench  (parallel) — PASS W=16/24/32 rerun by main; zero-fill
  mutant gives 1519 errors. Todo at integration: type `t_stage` -> `StageArray` (convention).
  - Files: `architecture-generic\datapath\shifterNbit\*.vhd`; delete copied `shifter16bit\`.
    Model: sonnet. Depends on: 2.
  - Do: ports `A : W`, `S : 4 downto 0`, `Data : W`; result = `shift_right(signed(A), to_integer(S))`.
  - Check: tb exhaustive over S = 0..31 for 50 values incl. 0, -1, max, min: `PASS` at W = 16, 24, 32.
- [x] 4c. `lutConstN` + `atanhLutNbit` + `shiftLut` + testbenches  (parallel) — 6x PASS;
  Questa accepts the elaboration-time table; floor-rounding mutant 5 errors. t_stage renamed.
  - Files: `architecture-generic\datapath\lutNbit\{lutConstN,atanhLutNbit,shiftLut,*_tb}.vhd`;
    delete copied `lut16bit4sel\`. Model: sonnet. Depends on: 2, 3.
  - Do: package holds the 32 master integers and the 32 shift values from Facts;
    `atanhLutNbit (W)`: `Sel : 4 downto 0`, `Data : W`, rounding rule from Facts;
    `shiftLut`: `Sel : 4 downto 0`, `Data : 4 downto 0`.
  - Check: tb reads `golden_W<W>.txt` `L` lines: `PASS` at W = 16, 24, 32.
- [x] 5. Top `cordicDatapathNbit` + golden testbench — PASS 13 cases, 221/325/429 checks at
  W=16/24/32, 0 warnings (`bash tools/run_tests.sh <scratch>` = ALL PASS); Mode mutant 202 errors.
  - Files: `architecture-generic\datapath\cordicDatapathNbit\cordicDatapathNbit.vhd`, `..._tb.vhd`
    (own folder per convention; changed 2026-11-19);
    delete copied `cordic_datapath.vhd`. Model: main (integration). Depends on: 4a, 4b, 4c.
  - Do: port list of `architecture-generic/datapath/cordic_datapath.vhd` (snapshot) with W-bit
    data and 5-bit K. tb drives Load, then K = 0..W-1, compares X/Y/Z after every clock to the
    golden `k x y z` lines.
  - Check: `PASS` for every case at W = 16, 24, 32.
- [x] 6. W = 16 regression against the original — PASS 500 random cases, 9001 checks, 0 warn.
  (done by main; random inputs instead of golden-only; file in cordicDatapathNbit\ folder)
  - Files: `architecture-generic\datapath\cordicDatapathNbit\regression16_tb.vhd`. Depends on: 5.
  - Do: compile original `architecture/datapath/**` and the generic tree into one `work`;
    instantiate `cordicDatapath` and `cordicDatapathNbit` (W = 16, K(4) = '0') side by side
    on the golden W16 inputs; assert equal every cycle.
  - Check: `PASS`, 0 mismatches.
- [x] 7. Fresh-eyes review. Model: opus. Depends on: 6. Check: findings fixed or answered.
  — 0 bugs; risks fixed (N trailer, W guard, regression in run_tests.sh); convention/doc fixes
  done; Python test naming kept snake_case (cordic-sim-py majority). Quartus 13.0sp1: W=16
  260 LEs 79.2 MHz, W=32 571 LEs 46.5 MHz (< 50 MHz). User decision: FSM steps En every
  2nd clock + multicycle constraint; datapath unchanged. Final:
  `run_tests.sh <scratch> architecture` ALL PASS (22 runs), unittest 12 OK.

Stop and ask if: a check fails twice; the master-table rounding disagrees with golden;
Questa rejects the elaboration-time LUT function; `architecture/` keeps changing for > 1 h;
the original 16-bit datapath fails step 6 against cordic.py (bug in the original, not mine).
