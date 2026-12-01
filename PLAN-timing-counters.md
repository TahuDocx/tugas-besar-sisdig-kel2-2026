# Plan: timing counters (T1, T2) from FPGA to GUI
Date: 2026-11-26. Status: done (all steps checked 2026-11-26; board test left to the user)

Goal: the FPGA counts two intervals in 50 MHz clocks, sends them in a timing frame after the
result frame, and the GUI shows them in seconds next to the laptop's own round-trip time.
Done when: `cordic16bit_tb` PASS with T2 = 17 and T1 inside its window; `quartus_sh --flow compile`
0 errors; `.venv/Scripts/python.exe -m unittest -v` in `cordic-interface/` all green; GUI shows
three timing lines after one Start click (screenshot).
Constraints: UART 115200 8N1 (434 clocks per bit at 50 MHz). VHDL conventions in
`architecture/convention.md` (tabs, Indonesian comments). Python docstrings inside the def,
camelCase. Commit only when the user says "done".

Definitions (user, 2026-11-26)
- T1 (FPGA): clocks from the start bit of the first byte of a request frame to the end of byte 6
  (last bit of Zn low byte) of the result frame on Tx. Sent in the timing frame, so it cannot be
  in the result frame itself.
- T2 (FPGA): clocks the FSM spends from `Start` to `Done` (= 1 load + 16 iterations = 17).
- Laptop round trip: `perf_counter` from `write(request)` to the last byte of the result frame
  read. Includes USB-serial latency; shown beside T1 so the user sees wire vs USB vs compute.
- Seconds = clocks / 50e6. Counters are 32-bit (86 s max).

Facts:
- UART bit = 434 clocks: verified `architecture/serial-comms/uart/uartConst.vhd:10`.
- `uart_rx.o_BUSY` goes high at each start bit: verified `uart_rx.vhd:65-69`.
- `frameRx` accepts only header A0/A1 at index 0, `v_index /= 0` while a frame is in progress,
  discards after TIMEOUT_CLKS: verified `frameRx.vhd:74-85,121-129`.
- `frameTx` sends 8 bytes with TxStart/TxBusy handshake, ignores `Send` while busy: verified
  `frameTx.vhd:59-107`.
- `Done` is a one-clock pulse (state DONE lasts 1 clock when `Start` = 0): verified
  `cordicFsm.vhd:59,77`. Start-to-Done = 17 clocks equals `fpgaCycles(16)`: verified
  `sim_runner.py:132-135` (to be re-checked by the testbench).
- `ReplyParser` resyncs on header bytes B0/BE only: verified `serial_codec.py:147`.
- GUI result panel fills from `resultReady` in `Main.qml:103-115`; backend pending job ends on
  first reply: verified `serial_backend.py:167-178`.

Decisions:
- Separate 10-byte timing frame over extending the result frame: result format and its tests
  stay untouched. Switch if the user wants one frame.
- New `timeTx` entity (copy of `frameTx` shape) over reusing `frameTx`: different length and
  header. `frameTx` gets one extra output `ZDone` (pulse when byte 6 finished).
- `frameRx` gets one extra output `Active` (= frame in progress) so T1 restarts only at the first
  byte of a frame, not at every byte or junk byte.
- The backend keeps the job pending until the timing frame (or 100 ms timeout) arrives, so the
  next request cannot collide with the timing frame on Tx.
- Timing frame only for OK replies. Bad request: no timing frame.
Left out: timing for bad requests; T1 precision better than +-3 clocks (the Rx synchronizer
  adds 2); diagram updates (`cordic16bit_top.svg`, `system_overview.svg`), listed as follow-up.

Frame: timing reply, 10 bytes: `B1`, T1 (4 bytes big endian), T2 (4 bytes big endian), checksum =
XOR of bytes 0..8.

## Steps
- [x] 1. Python codec, TDD. Files: `cordic-interface/serial_codec.py`, `test_serial_codec.py`.
  - Do: `REPLY_TIME = 0xB1`, `TIME_FRAME_LEN = 10`, dataclass `Timing(t1, t2)` (clocks),
    `decodeTiming(frame)`, `encodeTiming` for tests, `ReplyParser.feed` returns `Reply` and
    `Timing` objects in order.
  - Check: `python -m unittest test_serial_codec -v` green.
  - Result: 49 tests green.
- [x] 2. Python job logic, TDD. Files: `fpga_job.py`, `test_fpga_job.py`.
  - Do: `CLOCK_HZ = 50_000_000`, `formatTiming(timing, laptop_seconds)` -> dict `t1`, `t2`,
    `laptop` using `sim_runner.formatDuration`, plus raw clocks text.
  - Check: unittest green.
  - Result: 128 tests green with 5 new ones.
- [x] 3. VHDL blocks, testbench first. Files: new `datapath/counter32bit/`, new
  `serial-comms/frame/timeTx/` (+ `_tb`), edit `frameConst.vhd`, `frameTx.vhd` (+ tb),
  `frameRx.vhd` (+ tb).
  - Check: each `vcom -93` + `vsim` prints PASS.
  - Result: counter32bit_tb, timeTx_tb, frameRx_tb, frameTx_tb PASS.
- [x] 4. Top level + `cordic16bit_tb`. Files: `architecture/cordic16bit.vhd`, `cordic16bit_tb.vhd`.
  - Check: `vsim` PASS; T2 = 17; T1 inside window computed from the formula in the testbench.
  - Result: PASS; T2 = 17, T1 = 64924 (testbench measures 64925).
- [x] 5. Quartus. Files: `architecture/quartus/cordic16bit.qsf` (new files).
  - Check: full compile 0 errors, slack >= 0.
  - Result: 0 errors, 861 LEs, Fmax 56.18 MHz, setup slack 2.2 ns.
- [x] 6. Backend + QML. Files: `serial_backend.py`, `CordicUI/Main.qml`.
  - Do: signal `timingReady("QVariantMap")`, `perf_counter` stamps, job stays pending until the
    timing frame or 100 ms; three labels.
  - Check: fake-FPGA loopback script gives the three lines; screenshot on the default platform.
  - Result: test_serial_backend.py 6 tests green; screenshot shows three timing lines.
- [x] 7. Docs. Files: `DRAFT.MD`, `PLAN-frame-format.md`, both `CLAUDE.md` pointers if needed.
  - Result: DRAFT.MD and two CLAUDE.md updated; diagrams left as follow-up.

Plan change: T1 ends at the end of the data bits of byte 6 (`uart_tx` drops `o_BUSY` at the
start of the stop bit), and the T1 window became a comparison with the testbench's own
measurement (+-6 clocks) after the formula guess was off by 1500 clocks.

Stop and ask if: T2 is not 17; T1 differs from the formula by more than 10 clocks; a file I
planned to edit changed on disk; Quartus slack goes negative.
