# 50 MHz board clock.
create_clock -name Clk -period 20.000 [get_ports Clk]

# Rx and Res are asynchronous inputs, each through a 2-FF synchronizer in the design.
set_false_path -from [get_ports {Rx Res}]

# Tx goes to the CH340 at 115200 baud; no timing relation to Clk is needed.
set_false_path -to [get_ports Tx]
