# FPGA vs Python benchmark (60 cases, 5 runs each, COM8 @ 115200, generic W = 16)

Times are means over the runs. Python fixed = bit-exact `cordic.compute` (n = 16, Q2.14); Python float = same CORDIC in double precision, n = 16; float err = its mean abs err vs math library. FPGA T2 = core only (Start to Done), T1 = whole job incl. UART, laptop = serial round trip as the PC sees it.

| func | cases | model match | mean abs err | max abs err | float err | Python fixed (µs) | Python float (µs) | FPGA T2 (µs) | FPGA T1 (ms) | laptop (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| cosh | 10 | 10/10 | 2.00e-04 | 4.63e-04 | 1.91e-05 | 138.6 | 94.0 | 0.66 | 1.298 | 4.277 |
| sinh | 10 | 10/10 | 1.85e-04 | 4.67e-04 | 3.48e-05 | 137.7 | 91.4 | 0.66 | 1.298 | 4.184 |
| exp | 10 | 10/10 | 3.84e-04 | 9.31e-04 | 3.48e-05 | 125.2 | 92.6 | 0.66 | 1.298 | 4.287 |
| atanh | 10 | 10/10 | 1.65e-04 | 4.54e-04 | 4.12e-05 | 133.6 | 93.0 | 0.66 | 1.298 | 4.275 |
| ln | 10 | 10/10 | 1.98e-04 | 5.47e-04 | 6.99e-05 | 120.3 | 94.6 | 0.66 | 1.298 | 4.289 |
| sqrt | 10 | 10/10 | 3.70e-04 | 1.05e-03 | 2.72e-10 | 130.9 | 105.2 | 0.66 | 1.298 | 4.173 |

All: mean abs err 2.50e-04, max 1.05e-03; model match 60/60.
