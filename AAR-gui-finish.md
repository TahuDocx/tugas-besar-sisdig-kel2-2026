# After-Action Review: finish the GUI

## 2026-11-24: GUI finished (PLAN-gui-finish.md)

**Event**: Main window sends frames and shows result vs real value; input limits; simulator
min-n rule (DRAFT.MD gaps 2-4).
**Date**: 2026-11-24
**Participants**: user (goal), main session (all design, code, tests, checks)

---

## 1. What Was Expected?

**Goals/Objectives**
- After the FPGA replies, show the answer, the real value and the error.

**Plan**
- Pure `fpga_job.py` (TDD), worst-case sweep in `sim_runner.py` (TDD), then Qt/QML wiring,
  checked by a fake-FPGA loopback.

**Success Criteria**
- All `cordic-interface` tests pass; GUI loads with no QML errors; loopback shows the result.

**Assumptions**
- The model decides validity exactly (in range + no overflow): held, edge cases probed first.

---

## 2. What Actually Happened?

**Timeline**

| Time | Event |
|------|-------|
| Step 1 | `fpga_job` stubs + 30 tests: red (NotImplementedError), then green |
| Step 2 | `worstSweep` + new `minIterations` rule: 11 red, then green; ln min n = 13 at 1e-3 |
| Step 3 | Backend + QML; offscreen launch clean; loopback: all 9 cases behave |
| Render | offscreen screenshot unreadable (no fonts); standalone SimWindow load empty; both redone via Windows platform + Main |
| Step 4 | Docs and DRAFT.MD updated; 106 tests OK |

**Outcomes**
- GUI complete for the frame protocol; works against a fake FPGA. Real board needs gap 1.

**Compared to Expected**

| Expected | Actual | Gap |
|----------|--------|-----|
| render check in one try | two scratch renders redone | - (time) |
| everything else | as planned | none |

---

## 3. Why the Difference?

**What Went Well** (sustain these)

| Success | Contributing Factors |
|---------|---------------------|
| Limits exact at the rounding edge (ln 0.99998) | model-based check instead of a hand table |
| Wiring worked first run | pure logic tested before Qt; loopback with the model as fake FPGA |

**What Didn't Go Well** (improve these)

| Problem | Root Cause |
|---------|-----------|
| Unreadable offscreen render | offscreen QPA has no fonts |
| Empty simulator render | loaded `SimWindow` alone instead of through `Main` |

**Surprises**
- At n = 16, Q2.14 the worst-case ln error over the whole range is 1.13e-3, just above 1e-3.

---

## 4. What Do We Do Next?

**Sustain** (keep doing these)

| Action | Owner | How to Protect It |
|--------|-------|-------------------|
| Model as fake FPGA for GUI checks | main | noted in `cordic-interface/CLAUDE.md` |

**Improve** (change these)

| Action | Owner | By When |
|--------|-------|---------|
| Render on the Windows platform through `Main` | main | now (Lesson added) |

---

**Key Takeaways**
1. Let the bit-exact model decide input validity: it matches the FPGA at every rounding edge.
2. A fake port that answers with the model tests the whole GUI path without hardware.
3. Offscreen Qt is fine for load checks, not for screenshots.

**Follow-up**
- First hardware run after gap 1: the Model check row must say "match" for every function.
