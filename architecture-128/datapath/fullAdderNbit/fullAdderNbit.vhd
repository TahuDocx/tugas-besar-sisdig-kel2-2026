-- Library
library ieee;
use ieee.std_logic_1164.all;

-- Define entity
entity fullAdderNbit is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit
				);
	port	(
				A		:		in		std_logic_vector (W - 1 downto 0);	-- data masukan A
				B		:		in		std_logic_vector (W - 1 downto 0);	-- data masukan B
				Cin		:		in		std_logic;							-- carry masukan
				S		:		out		std_logic_vector (W - 1 downto 0);	-- hasil penjumlahan
				Cout	:		out		std_logic							-- carry luaran
				);
end fullAdderNbit;

-- Define architecture
architecture behavioral of fullAdderNbit is
	-- carry antar bit. v_carry(0) adalah Cin, v_carry(W) adalah Cout.
	signal	v_carry	:	std_logic_vector (W downto 0);

begin
	-- carry bit pertama berasal dari masukan Cin.
	v_carry(0) <= Cin;

	-- rangkaian ripple carry: W full adder, carry keluar tiap bit masuk ke bit berikutnya.
	adder : for i in 0 to W - 1 generate
		-- jumlah bit ke-i adalah A xor B xor carry masuk.
		S(i) <= A(i) xor B(i) xor v_carry(i);
		-- carry keluar bit ke-i bernilai 1 jika A dan B bernilai 1, atau carry masuk dan (A xor B) bernilai 1.
		v_carry(i + 1) <= (A(i) and B(i)) or (v_carry(i) and (A(i) xor B(i)));
	end generate adder;

	-- carry bit terakhir dimasukkan ke luaran Cout.
	Cout <= v_carry(W);
end behavioral;
