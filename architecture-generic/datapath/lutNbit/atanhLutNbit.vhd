-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.lutConstN.all;

-- Define entity
entity atanhLutNbit is
	generic	(
				W		:				positive := 16						-- lebar kata (4 sampai 32), format Q2.(W-2)
				);
	port	(
				Sel		:		in		std_logic_vector (4 downto 0);		-- alamat tabel (langkah k, 0-31)
				Data	:		out		std_logic_vector (W - 1 downto 0)	-- atanh(2^-s[k]) dalam Q2.(W-2)
				);
end atanhLutNbit;

-- Define architecture
architecture behavioral of atanhLutNbit is
	-- tipe tabel 32 entri x W bit.
	type LutArray is array (0 to 31) of std_logic_vector (W - 1 downto 0);

	-- membangun tabel dari ATANH_MASTER dibulatkan ke Q2.(W-2), dievaluasi saat elaborasi.
	function buildTable return LutArray is
		variable t	:	LutArray;
	begin
		-- periksa W lebih dulu, karena tabel dibangun saat elaborasi sebelum assert konkuren berjalan.
		assert (W >= 4 and W <= 32) report "atanhLutNbit: W harus 4 sampai 32" severity failure;
		-- tabel hanya diisi untuk W yang sah, agar W > 32 tidak memicu eksponen negatif.
		if (W >= 4 and W <= 32) then
			-- isi tiap entri dengan nilai induk yang sudah dibulatkan.
			for k in 0 to 31 loop
				t(k) := std_logic_vector(to_signed(atanhRound(ATANH_MASTER(k), W), W));
			end loop;
		end if;
		return t;
	end buildTable;

	-- tabel atanh untuk lebar W.
	constant TABLE	:	LutArray := buildTable;
begin
	-- hentikan simulasi bila W di luar 4 sampai 32 (W > 32 membuat eksponen 2 ** (sh - 1) negatif).
	assert (W >= 4 and W <= 32) report "atanhLutNbit: W harus 4 sampai 32" severity failure;

	-- baca entri tabel pada alamat Sel.
	Data <= TABLE(to_integer(unsigned(Sel)));
end behavioral;
