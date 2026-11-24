-- Library
library ieee;
use ieee.std_logic_1164.all;

-- Define package
-- UART bit timing shared by uart_rx and uart_tx, so both run at the same baud rate.
-- Compile this package before uart_rx.vhd and uart_tx.vhd.
package uartConst is
	-- clocks per UART bit: round(50 MHz / 115200 baud) = 434 (115207 baud, 0.006 % fast).
	constant CLKS_PER_BIT	:	integer := 434;
	-- clock count in the middle of a bit: RX samples here, TX changes the line here.
	constant HALF_BIT		:	integer := CLKS_PER_BIT / 2;
end uartConst;
