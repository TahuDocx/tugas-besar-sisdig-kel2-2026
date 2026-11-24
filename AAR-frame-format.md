# After-Action Review: UART frame format

## 2026-11-24: frame format implemented (PLAN-frame-format.md)

**Event**: Binary request/reply frames between `cordic-interface/` and the DE1, both sides.
**Date**: 2026-11-24
**Participants**: user (protocol choices), main session (design, Python, verification),
one sonnet agent (VHDL frameRx/frameTx, uart_rx strobe, testbenches)

---

## 1. What Was Expected?

**Goals/Objectives**
- Laptop encodes requests and decodes replies; FPGA receives requests and sends replies.

**Plan**
- Main writes interfaces and Python tests and code; a sonnet agent writes the VHDL logic and
  testbenches; main reruns everything.

**Success Criteria**
- All `cordic-interface` tests pass; `frameRx_tb` and `frameTx_tb` print PASS, 0 errors.

**Assumptions**
- `uart_rx` could feed a frame parser as is (false: it had no byte-ready output).

---

## 2. What Actually Happened?

**Timeline**

| Time | Event |
|------|-------|
| Step 1 | Python stubs + 24 new tests: red on NotImplementedError |
| Step 2 | Python implementation: 71 tests OK |
| Step 3 | `frameConst`, `frameRx`, `frameTx` entities: compile clean |
| Step 4 | Agent: `uart_rx` `o_VALID`/`o_BYTE`, both architectures, both testbenches; red on stubs (30 / 25 FAILs), PASS after |
| Step 5 | Main rerun: 10 files 0 errors, both tbs PASS, old `uart_baud_tb` PASS |

**Outcomes**
- Frame format works in simulation on both sides. Not yet on hardware (no top level).

**Compared to Expected**

| Expected | Actual | Gap |
|----------|--------|-----|
| `uart_rx` usable as is | needed a byte strobe | + 2 ports on `uart_rx` |
| all ports aligned | `o_BYTE` comment one tab right | cosmetic |
| everything else | as planned | none |

---

## 3. Why the Difference?

**What Went Well** (sustain these)

| Success | Contributing Factors |
|---------|---------------------|
| Python and VHDL agree on bytes | same tool-computed vectors in both test sets |
| Agent work passed first verification | fixed interfaces and an exact test list in the brief |

**What Didn't Go Well** (improve these)

| Problem | Root Cause |
|---------|-----------|
| `uart_rx` gap found only while planning | adapted lab code exposes a log memory, not a stream |

**Surprises**
- One agent mutant (inverted `TxBusy` wait) still passed: `uart_tx` timing makes it equivalent.

---

## 4. What Do We Do Next?

**Sustain** (keep doing these)

| Action | Owner | How to Protect It |
|--------|-------|-------------------|
| Shared tool-computed vectors across languages | main | vectors listed in the plan |
| Red run before green for every testbench | main + agents | in every brief |

**Improve** (change these)

| Action | Owner | By When |
|--------|-------|---------|
| Check each reused block's ports before planning around it | main | next plan (FSM + top level) |

---

**Key Takeaways**
1. One set of byte vectors drives both the Python and VHDL tests, so the two sides stay in step.
2. Fixed interfaces + an exact test list let an agent finish without rework.
3. Reused lab code needs its ports checked before a plan relies on it.

**Follow-up**
- At gap 1 (top level): run a request through `uart_rx` → `frameRx` → core → `frameTx` →
  `uart_tx` in one testbench, then on the DE1.
