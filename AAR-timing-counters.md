# After-Action Review: timing counters T1 and T2

## 2026-11-26: counters in the FPGA, timing frame, GUI row (PLAN-timing-counters.md)

**Event**: Two clock counters on the FPGA (T1 first request bit to last Zn bit, T2 FSM Start to
Done), sent in a new 10-byte timing frame, shown in the GUI in seconds beside the laptop's own
round trip.
**Date**: 2026-11-26
**Participants**: user (goal, chose "both side by side"), main session (design, VHDL, Python, QML)

---

## 1. What Was Expected?

**Goals/Objectives**
- Two counters sent over UART and shown as time in the GUI.

**Plan**
- Codec and job logic first (TDD), then VHDL blocks (`counter32bit`, `timeTx`, `ZDone` on
  `frameTx`, `Active` on `frameRx`), top level + testbench, Quartus, backend + QML, docs.

**Success Criteria**
- `cordic16bit_tb` PASS with T2 = 17 and T1 matching a formula; Quartus 0 errors, slack >= 0;
  all Python tests green; GUI shows three timing lines.

**Assumptions**
- Byte 6 of the reply is fully received when `uart_tx` drops `o_BUSY`: false.
- T1 follows a closed formula: false, `uart_tx` timing is not regular enough.

---

## 2. What Actually Happened?

**Timeline**
| Step | Event |
|------|-------|
| 1-2 | Codec (`Timing`, `decodeTiming`, parser) and `formatTiming`, red then green. |
| 3 | `counter32bit`, `timeTx` tests written first, red, then green. `ZDone` test failed at 6 bytes received, not 7. |
| 4 | Top level: first job T1 = 0 in simulation; fixed edge detect. T1 checked against the testbench's own measurement. |
| 5 | Quartus: 861 LEs, Fmax 56.18 MHz, slack 2.2 ns. |
| 6 | Backend states, QML row, fake-port tests, screenshot. |

**Outcomes**
- T2 = 17 clocks (340 ns). T1 = 64924 clocks (1.30 ms), 64708 for the first job after reset.
- The DUT's T1 is within 1 clock of the testbench measurement (64925). 128 Python tests green.

**Compared to Expected**
| Expected | Actual | Gap |
|----------|--------|-----|
| ZDone after 7 bytes received | after 6 | `uart_tx` drops BUSY at the start of the stop bit |
| T1 from a formula | 64924, my formula gave ~63430 | `uart_tx` keeps its prescaler between bytes (+216 clocks per later byte) |
| first job T1 = 64924 | 0 in simulation | `uart_rx.o_BUSY` starts `'U'`, so `prev = '0'` never held |

---

## 3. Why the Difference?

**What Went Well** (sustain these)
| Success | Contributing Factors |
|---------|---------------------|
| T1 verified without trusting my arithmetic | the testbench measures request start and the Tx start-bit edge itself |
| Codec, jobs and backend bugs caught early | tests first, fake port for the Qt part |

**What Didn't Go Well** (improve these)
| Problem | Root Cause |
|---------|-----------|
| Wrong expectation for ZDone and for T1 | assumed `uart_tx`/`uart_rx` timing from the ideal frame, did not read `uart_tx.vhd` first |
| Edits with tabs through a python heredoc (3 testbenches) | repeated the known lesson; the results were checked, not skipped |

**Surprises**
- The T1 difference between the first and later jobs (216 clocks) comes from the UART, not the new code.

---

## 4. What Do We Do Next?

**Sustain** (keep doing these)
| Action | Owner | How to Protect It |
|--------|-------|-------------------|
| Measure timing in the testbench, never hardcode a derived number | main session | `cordic16bit_tb` `T1_TOL` check |

**Improve** (change these)
| Action | Owner | By When |
|--------|-------|---------|
| Test on the board: real T1 vs the sim, laptop vs FPGA time | user | next lab session |
| Add the counters to `cordic16bit_top.svg` | main session | when the user asks |

---

**Key Takeaways**
1. Read the entity's real handshake (`uart_tx` BUSY, prescaler) before defining a time point on it.
2. An independent measurement in the testbench beats a derived formula.
3. `'U'` before the first reception breaks `prev = '0'` edge detects in simulation; use `/= '1'`.

**Follow-up**
After the first board run: compare the GUI's FPGA T1 with 1.30 ms.
