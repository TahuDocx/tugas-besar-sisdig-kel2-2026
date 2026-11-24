# Draft: hyperbolic CORDIC on the DE1

Status 2026-11-24. Describes the target system; "Now" marks what runs today. Open work is
listed under Gaps.

## System

Laptop GUI (`cordic-interface/`) ↔ CH340 USB-TTL (3.3 V) ↔ DE1 GPIO header ↔ `uart` ↔ CORDIC core
(FSM + datapath). See `system_overview.svg`.

- **Laptop → FPGA:** `X0, Y0, Z0` (Q2.14), `Mode` (0 = rotation, 1 = vectoring) and `start`.
- **FPGA → laptop:** raw `Xn, Yn, Zn` (Q2.14) after `done`.
- **Link:** UART 115200 8N1 (`CLKS_PER_BIT = 434` at 50 MHz, 0.006 % fast). A 7-byte request
  takes 0.61 ms; the core itself takes 0.34 µs, so the UART sets the speed.
- **Now:** test protocol only. The GUI sends `t` as ASCII text; the FPGA shows each received byte
  on HEX (`asciiHex`). The final frame format is not fixed yet (`serial_codec.py`).

## Number format and iterations

- 16 bit Q2.14: 1 sign, 1 integer, 14 fraction bits. Range [-2, 2), LSB = 2^-14.
- 16 iterations, shifts s = 1 2 3 4 4 5 … 12 13 13 14 (4 and 13 repeated, needed to converge).
- 1/K = 19784 (0x4D48) in Q2.14.
- Latency: 1 load clock + 16 iteration clocks = 17 clocks (0.34 µs at 50 MHz).

## Datapath (`architecture/datapath/`)

- Register: X, Y, Z (`register16bit`), load mux in front of each (`mux16bit2to1`).
- Shifter: 2 arithmetic barrel shifters, x >>> s and y >>> s (`shifter16bit`).
- Adder: 3 add/sub (`fullAdder16bit`, B xor sub, carry-in = sub).
- ROM: shift s[k] and atanh(2^-s[k]) per k (`lut16bit4sel` + `lutConst`).
- Direction logic: d = Mode ? y[15] : not z[15].

![Iterative hyperbolic CORDIC datapath](cordic_datapath_iterative.svg)

## FSM (`architecture/fsm/`)

- States IDLE → ITER → DONE (`cordic_fsm_iterative.svg`), flip-flops + logic gates.
- Counter k = 0 … 15 (`counter4bit`), comparator k = 15 ends ITER.
- Outputs: `load`, `en`, `k_clr`, `k_inc`, `done`. The FSM ignores `Mode`; `Mode` is latched at
  start and wired to the datapath.

## Post-processing: on the laptop

The FPGA returns raw `Xn, Yn, Zn`; the laptop turns them into the function value.

| Function | Start values (X0, Y0, Z0), Mode | Laptop computes |
| --- | --- | --- |
| cosh t, sinh t, exp t | 1/K, 0, t, rotation | cosh = Xn, sinh = Yn, exp = Xn + Yn |
| atanh a | 1, a, 0, vectoring | Zn |
| ln w | w+1, w-1, 0, vectoring | 2 · Zn |
| sqrt w | w+1/4, w-1/4, 0, vectoring | Xn · (1/K) |

Comparison:

| | Post-processing on laptop (chosen) | Post-processing on FPGA |
| --- | --- | --- |
| exp = x + y | float add, no overflow | extra 17-bit adder; result reaches 3.06, overflows Q2.14 |
| ln = 2z | float multiply, free | 1-bit left shift, needs one more integer bit |
| sqrt = x / K | float multiply, free | 16 × 16 constant multiplier (or shift-add) |
| Results per run | one rotation run gives cosh, sinh and exp together | one function per run unless all outputs are sent |
| FPGA logic | core only, FSM stays mode-agnostic | extra adder, multiplier, output mux + function select |
| UART traffic | always 3 words (Xn, Yn, Zn) | 1 word |
| Accuracy | final step in double, no extra rounding | extra rounding in Q2.14 |
| Standalone FPGA | needs the laptop to show a result | could show the result on HEX alone |

## Input limits (Q2.14, 16 iterations)

The core has no range reduction, so the GUI must reject inputs outside these limits. The ln and
sqrt limits come from the `cordic.py` fixed-point model: overflow-free and in-range, swept in
steps of 0.0005.

| Function | Valid input | Limited by |
| --- | --- | --- |
| cosh, sinh, exp | \|t\| ≤ 1.118 | convergence (sum of atanh) |
| atanh | \|a\| ≤ 0.8069 | convergence (tanh of the cosh limit) |
| ln | 0.107 ≤ w < 1 | X0 = w+1 must stay < 2 (w = 1 wraps) |
| sqrt | 0.027 ≤ w < 1.75 | X0 = w+1/4 must stay < 2 |

Measured worst error inside these limits: ln 1.3e-3, sqrt 9.3e-4.

## Minimum iterations

Pick n with the sweep script's rule (`cordic-sim-py/iterative_vs_error_simulation.py`): error is
the worst case over a t grid across the whole domain, not one t, and n is the smallest n with
worst error ≤ tolerance (`cheapestN`). The script also reports argmin n·E (`bestByProduct`) and
"no later gain ≥ 1 LSB" (`bestByDelta`).

## Gaps

In working order: each gap needs only the ones above it. Done gaps are listed last.

### Open

1. **Top level not connected.** `architecture/cordic16bit.vhd` and
   `architecture/fsm/cordicFsm/cordicFsm.vhd` are empty. Needed: the FSM, then a top level:
   `uart_rx` (`o_VALID`, `o_BYTE`) → `frameRx` → `X0, Y0, Z0, Mode, Start` → core →
   `done` → `frameTx` (`Send`, `Ok`) → `uart_tx`. On `frameRx.Bad`, send `frameTx` with
   `Ok = 0`.
2. **GUI uses the frames + post-processing on the laptop.** Build start values from function + t
   (table above), send `encodeRequest`, decode with `ReplyParser`, post-process, show the
   result. Remove the "Post-processing" box from `cordic_datapath_iterative.svg` (move it to
   the laptop side of `system_overview.svg`).
3. **GUI input limits.** Reject ln and sqrt `w` outside the limits above (and t, a for the other
   functions) before sending or simulating. Before the first hardware test, so no input
   overflows Q2.14.
4. **GUI min-n rule.** `sim_runner.minIterations` uses one t and "stays ≤ tol for every later n".
   Switch to the sweep script's rule (worst case over the t grid, `cheapestN`). Simulator only.
5. **Design doc is for 18 iterations.** `CORDIC_Hyperbolic_FPGA.md` recommends Q2.16 / 18
   iterations and its ASM chart uses k < 17. Project choice is Q2.14 / 16 iterations: update the
   recommendation and the ASM chart (k < 15); `sim_runner.py` cites that chart. Docs only; best
   after 1, so the chart matches the real FSM.

### Done

- **Frame format. Done 2026-11-24** (`PLAN-frame-format.md`). 8-byte request `A0`/`A1` +
  X0, Y0, Z0 + XOR checksum; 8-byte reply `B0`/`BE` + Xn, Yn, Zn + checksum; Q2.14, high byte
  first. Laptop: `serial_codec.py` (`encodeRequest`, `decodeReply`, `ReplyParser`; resync by
  header scan + checksum). FPGA: `serial-comms/frame/` (`frameConst`, `frameRx` with 8680-clock
  idle timeout, `frameTx`), `uart_rx` byte strobe `o_VALID`/`o_BYTE`. Checked: 71 Python tests,
  `frameRx_tb` and `frameTx_tb` PASS in Questa.
- **Naming. Done 2026-11-24.** Datapath moved to `datapath/cordicDatapath16bit/` (entity
  `cordicDatapath16bit`), FSM placeholder to `fsm/cordicFsm/cordicFsm.vhd` (entity `cordicFsm`,
  no width suffix: no data width). `structural` and the FSM exception recorded in
  `convention.md`. Compiles and elaborates in Questa (`vcom -93`).
- **Port-block layout. Done 2026-11-24.** `mux16bit2to1`, `lut16bit4sel` and the component
  blocks in `cordicDatapath16bit` now follow `convention.md` (ports and `);` at 4 tabs, 5 in
  component blocks; columns checked with `expand -t4`). Mux comments say `Sel`, not `S`.
- **UART prescaler. Done 2026-11-24.** RX and TX both use `CLKS_PER_BIT` and `HALF_BIT` from
  `serial-comms/uart/uartConst.vhd` (compile it first); now 434 / 217 for 115200 baud. Was: RX
  counter out of range (simulation stopped), RX 5208 vs TX 5206 clocks per bit at 9600. Checked
  in Questa: TX bit = 434 clocks, RX receives a byte from an ideal 115200-baud sender.
  `uart_rx` now passes `i_RX` through a two-flip-flop synchronizer (`r_RX_META`, `r_RX_SYNC`)
  before use; checked in Questa: start detected on the 3rd clock edge, byte still correct.
- **LUT in LEs, not M4K. Done 2026-11-24.** `lut16bit4sel` reads without a clock, so Quartus
  builds it from LEs. `estimateLEs` now counts both ROMs (18 LEs at 16 bit / 16 iterations):
  642 LEs, 3.4 % of the DE1 (was 624).
