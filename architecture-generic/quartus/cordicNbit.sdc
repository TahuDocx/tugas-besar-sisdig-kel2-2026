# 50 MHz board clock.
create_clock -name Clk -period 20.000 [get_ports Clk]

# Rx and Res are asynchronous inputs, each through a 2-FF synchronizer in the design.
set_false_path -from [get_ports {Rx Res}]

# Tx and status LEDs have no single-cycle timing relation to Clk.
set_false_path -to [get_ports {Tx LedOk LedDone LedBad LedCrrp}]

# Datapath runs at 2 cycles per iteration (FSM pulses En every 2nd Clk during ITER),
# giving 40 ns across the ripple-carry adders and shifters for W up to 32.
set_multicycle_path -setup -end 2 -from [get_registers {*u_datapath*u_reg_* *u_counter*}] -to [get_registers {*u_datapath*u_reg_*}]
set_multicycle_path -hold -end 1 -from [get_registers {*u_datapath*u_reg_* *u_counter*}] -to [get_registers {*u_datapath*u_reg_*}]
