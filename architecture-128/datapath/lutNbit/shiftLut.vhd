-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.lutConstN.all;

-- Define entity
entity shiftLut is
	port	(
				Sel		:		in		std_logic_vector (6 downto 0);		-- alamat tabel (langkah k, 0-127)
				Data	:		out		std_logic_vector (6 downto 0)		-- jumlah geser SHIFT_SCHED(k), 7 bit
				);
end shiftLut;

-- Define architecture
architecture behavioral of shiftLut is
begin
	-- baca jadwal geser pada langkah k = Sel.
	Data <= std_logic_vector(to_unsigned(SHIFT_SCHED(to_integer(unsigned(Sel))), 7));
end behavioral;
