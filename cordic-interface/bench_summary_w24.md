# FPGA vs Python benchmark (60 cases, 5 runs each, COM8 @ 115200, generic W = 24)

Times are means over the runs. Python fixed = bit-exact `cordic.compute` (n = 24, Q2.22); Python float = same CORDIC in double precision, n = 24; float err = its mean abs err vs math library. FPGA T2 = core only (Start to Done), T1 = whole job incl. UART, laptop = serial round trip as the PC sees it.

| func | cases | model match | mean abs err | max abs err | float err | Python fixed (µs) | Python float (µs) | FPGA T2 (µs) | FPGA T1 (ms) | laptop (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| cosh | 10 | 10/10 | 1.00e-06 | 2.10e-06 | 9.44e-08 | 141.9 | 102.9 | 0.98 | 1.819 | 4.905 |
| sinh | 10 | 10/10 | 1.14e-06 | 2.36e-06 | 1.67e-07 | 133.6 | 94.4 | 0.98 | 1.819 | 4.823 |
| exp | 10 | 10/10 | 2.14e-06 | 4.46e-06 | 1.67e-07 | 136.1 | 93.5 | 0.98 | 1.819 | 4.793 |
| atanh | 10 | 10/10 | 1.14e-06 | 2.15e-06 | 1.27e-07 | 149.2 | 92.7 | 0.98 | 1.819 | 4.935 |
| ln | 10 | 10/10 | 1.27e-06 | 3.66e-06 | 3.08e-07 | 138.6 | 89.0 | 0.98 | 1.819 | 4.909 |
| sqrt | 10 | 10/10 | 1.81e-06 | 3.74e-06 | 8.39e-15 | 140.2 | 93.7 | 0.98 | 1.819 | 4.800 |

All: mean abs err 1.42e-06, max 4.46e-06; model match 60/60.
