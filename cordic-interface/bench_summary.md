# FPGA vs Python benchmark (60 cases, 5 runs each, COM8 @ 115200)

Times are means over the runs. Python fixed = bit-exact `cordic.compute` (n = 16, Q2.14); Python float = same CORDIC in double precision, n = 16; float err = its mean abs err vs math library. FPGA T2 = core only (Start to Done), T1 = whole job incl. UART, laptop = serial round trip as the PC sees it.

| func | cases | model match | mean abs err | max abs err | float err | Python fixed (µs) | Python float (µs) | FPGA T2 (µs) | FPGA T1 (ms) | laptop (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| cosh | 10 | 10/10 | 2.00e-04 | 4.63e-04 | 1.91e-05 | 113.4 | 73.4 | 0.34 | 1.298 | 4.371 |
| sinh | 10 | 10/10 | 1.85e-04 | 4.67e-04 | 3.48e-05 | 106.6 | 76.7 | 0.34 | 1.298 | 4.289 |
| exp | 10 | 10/10 | 3.84e-04 | 9.31e-04 | 3.48e-05 | 114.5 | 74.9 | 0.34 | 1.298 | 4.171 |
| atanh | 10 | 10/10 | 1.65e-04 | 4.54e-04 | 4.12e-05 | 126.8 | 96.6 | 0.34 | 1.298 | 4.146 |
| ln | 10 | 10/10 | 1.98e-04 | 5.47e-04 | 6.99e-05 | 104.3 | 75.5 | 0.34 | 1.298 | 4.271 |
| sqrt | 10 | 10/10 | 3.70e-04 | 1.05e-03 | 2.72e-10 | 110.8 | 73.0 | 0.34 | 1.298 | 4.148 |

All: mean abs err 2.50e-04, max 1.05e-03; model match 60/60.
