-- Library
library ieee;
use ieee.std_logic_1164.all;

-- Define entity
entity muxNbit2to1 is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit
				);
	port	(
				A		:		in		std_logic_vector (W - 1 downto 0);	-- data A, dipilih saat Sel = '0'
				B		:		in		std_logic_vector (W - 1 downto 0);	-- data B, dipilih saat Sel = '1'
				Sel		:		in		std_logic;							-- sinyal pemilih
				Data	:		out		std_logic_vector (W - 1 downto 0)	-- luaran data terpilih
				);
end muxNbit2to1;

-- Define architecture
architecture behavioral of muxNbit2to1 is
begin
	-- jika Sel bernilai 0, maka A diteruskan ke luaran. selain itu, B diteruskan.
	with Sel select
		Data <=	A	when '0',
				B	when others;
end behavioral;
