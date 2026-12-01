# 50 MHz board clock.
create_clock -name Clk -period 20.000 [get_ports Clk]

# Rx and Res are asynchronous inputs, each through a 2-FF synchronizer in the design.
set_false_path -from [get_ports {Rx Res}]

# Tx and status LEDs have no single-cycle timing relation to Clk.
set_false_path -to [get_ports {Tx LedOk LedDone LedBad LedCrrp}]

# Datapath runs at 8 cycles per iteration (FSM pulses En every 8th Clk during ITER),
# giving 160 ns across the 128-bit ripple-carry adders and shifters (worst path ~92 ns).
set_multicycle_path -setup -end 8 -from [get_registers {*u_datapath*u_reg_* *u_counter* *u_frame_rx*v_mode}] -to [get_registers {*u_datapath*u_reg_*}]
set_multicycle_path -hold -end 7 -from [get_registers {*u_datapath*u_reg_* *u_counter* *u_frame_rx*v_mode}] -to [get_registers {*u_datapath*u_reg_*}]

# v_mode (rotation/vectoring) is set by frameRx at the same edge as Start and only first used at
# the first capture clock, 8 cycles later, so it gets the same 8-cycle budget.
