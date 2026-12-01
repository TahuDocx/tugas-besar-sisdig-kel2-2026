# CORDIC hyperbolic on FPGA (Tugas Besar)

Laptop GUI (`cordic-interface/`) talks to a Terasic DE1 (`architecture/`) over UART.
System diagram: `system_overview.svg`. Status and open gaps: `DRAFT.MD`.

- Indentation: not the global 2-space default. Match each folder's existing files: VHDL tabs
  (width 4, layout in `architecture/convention.md`), Python and QML 4 spaces, JS 2 spaces.

## Lessons

- 2026-11-19: The laptop-DE1 link is a CH340 USB-TTL module wired to the DE1 GPIO header (3.3 V),
  not the DB9 RS-232 port (UART_RXD/UART_TXD); never assume the link hardware, ask. Why: the first
  system diagram showed the RS-232 port and its pins.
- 2026-11-19: Before labelling a block or signal in a diagram, read the VHDL entity ports and
  comments; never infer from file names or GUI docs. Why: labelled `asciiHex` "value → ASCII" (it
  is RX ASCII → 7-seg), and the core input as "t" (it is `X0`, `Y0`, `Z0`, Q2.14).
- 2026-11-26: Write the full AAR (Expected/Happened/Why/Next) whenever the turn used any tool,
  even a read-only grep; `AAR: no action` only for pure Q&A. Why: answered after a grep with
  "AAR: no action"; the Stop hook flagged it.
- 2026-11-26: In block diagrams, draw every multi-bit signal in bus style (thick + width slash) or
  give it its own legend entry. Why: K (4-bit) in cordic16bit_top.svg used the "control (1-bit)"
  style; review caught it.
- 2026-11-19: In SVGs, override a property a CSS class sets (`text-anchor`, `stroke-width`, ...)
  by another class or inline `style="..."`, never by a presentation attribute. Why: CSS beats
  attributes; "ctrl" stayed centered on an arrow, and 11-26 a 4-bit bus stayed thin.
- 2026-11-24: Before minimizing FSM next-state logic, list every input value each state can see
  and check the equations by script over all states x inputs; trace the counter's real behaviour
  from its VHDL (`counter4bit` wraps 15 -> 0 on the last ITER edge, so k = 0 in DONE). Why: first
  D1 = Q0 e + Q1 s failed with e = 1 in DONE; then I wrongly wrote "k = 15 stays in DONE".
- 2026-11-24: In SVG text, separate items with ` · ` or separate `<text>` elements, never runs of
  spaces. Why: SVG collapses whitespace; equations in cordic_fsm_schematic.svg ran together.
