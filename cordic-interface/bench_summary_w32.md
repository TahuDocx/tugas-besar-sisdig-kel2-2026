# FPGA vs Python benchmark (60 cases, 5 runs each, COM8 @ 115200, generic W = 32)

Times are means over the runs. Python fixed = bit-exact `cordic.compute` (n = 32, Q2.30); Python float = same CORDIC in double precision, n = 32; float err = its mean abs err vs math library. FPGA T2 = core only (Start to Done), T1 = whole job incl. UART, laptop = serial round trip as the PC sees it.

| func | cases | model match | mean abs err | max abs err | float err | Python fixed (µs) | Python float (µs) | FPGA T2 (µs) | FPGA T1 (ms) | laptop (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| cosh | 10 | 10/10 | 4.28e-09 | 1.01e-08 | 4.64e-10 | 161.6 | 109.5 | 1.30 | 2.340 | 5.514 |
| sinh | 10 | 10/10 | 5.17e-09 | 1.19e-08 | 7.65e-10 | 169.3 | 110.2 | 1.30 | 2.340 | 5.462 |
| exp | 10 | 10/10 | 9.45e-09 | 2.21e-08 | 7.65e-10 | 164.0 | 116.2 | 1.30 | 2.340 | 5.497 |
| atanh | 10 | 10/10 | 7.78e-09 | 2.02e-08 | 5.00e-10 | 147.9 | 104.1 | 1.30 | 2.340 | 5.491 |
| ln | 10 | 10/10 | 6.01e-09 | 2.12e-08 | 9.05e-10 | 162.4 | 112.1 | 1.30 | 2.340 | 5.485 |
| sqrt | 10 | 10/10 | 8.63e-09 | 1.38e-08 | 2.97e-16 | 186.4 | 131.8 | 1.30 | 2.340 | 5.323 |

All: mean abs err 6.89e-09, max 2.21e-08; model match 60/60.
