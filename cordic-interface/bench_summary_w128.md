# FPGA vs Python benchmark (60 cases, 5 runs each, COM8 @ 115200, generic W = 128)

Times are means over the runs. Python fixed = bit-exact `cordic.compute` (n = 128, Q2.126); Python float = same CORDIC in double precision, n = 128; float err = its mean abs err vs math library. FPGA T2 = core only (Start to Done), T1 = whole job incl. UART, laptop = serial round trip as the PC sees it.

| func | cases | model match | mean abs err | max abs err | float err | Python fixed (µs) | Python float (µs) | FPGA T2 (µs) | FPGA T1 (ms) | laptop (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| cosh | 10 | 10/10 | 5.10e-38 | 1.40e-37 | 3.55e-16 | 493.7 | 431.5 | 20.50 | 8.606 | 11.587 |
| sinh | 10 | 10/10 | 3.70e-38 | 5.38e-38 | 2.36e-16 | 494.6 | 390.5 | 20.50 | 8.606 | 11.502 |
| exp | 10 | 10/10 | 7.31e-38 | 1.94e-37 | 4.83e-16 | 486.1 | 406.3 | 20.50 | 8.606 | 11.538 |
| atanh | 10 | 10/10 | 6.39e-38 | 1.55e-37 | 5.83e-17 | 584.9 | 414.3 | 20.50 | 8.606 | 11.563 |
| ln | 10 | 10/10 | 6.49e-38 | 1.57e-37 | 1.08e-16 | 585.1 | 407.1 | 20.50 | 8.606 | 11.617 |
| sqrt | 10 | 10/10 | 4.23e-37 | 4.66e-37 | 2.97e-16 | 259.3 | 429.6 | 20.50 | 8.606 | 11.478 |

All: mean abs err 1.19e-37, max 4.66e-37; model match 60/60.
