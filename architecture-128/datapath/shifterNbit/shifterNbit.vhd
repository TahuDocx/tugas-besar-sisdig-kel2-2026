-- Library
library ieee;
use ieee.std_logic_1164.all;

-- Define entity
entity shifterNbit is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit
				);
	port	(
				A		:		in		std_logic_vector (W - 1 downto 0);	-- data A (bertanda, Q2.(W-2))
				S		:		in		std_logic_vector (6 downto 0);		-- jumlah geser ke kanan (0-127)
				Data	:		out		std_logic_vector (W - 1 downto 0)	-- luaran data, A digeser S bit
				);
end shifterNbit;

-- Define architecture
architecture behavioral of shifterNbit is
	-- tipe larik berisi 8 sinyal selebar W bit: masukan dan luaran tiap tahap geser.
	type	StageArray	is array (0 to 7) of std_logic_vector (W - 1 downto 0);

	-- sinyal antartahap: v_stage(0) = A, v_stage(j + 1) = luaran tahap j.
	signal	v_stage	:	StageArray;
	-- sinyal berisi salinan bit tanda A(W - 1) untuk mengisi bit kiri yang kosong.
	signal	v_sign	:	std_logic_vector (W - 1 downto 0);

begin
	-- bit tanda A disalin ke seluruh bit v_sign.
	v_sign <= (others => A(W - 1));

	-- tahap 0 menerima A tanpa diubah.
	v_stage(0) <= A;

	-- tujuh tahap geser logaritmik: tahap j menggeser 2**j bit bila S(j) = '1'.
	g_stage : for j in 0 to 6 generate
	begin
		-- bila 2**j < W: geser sebagian, bit kiri diisi bit tanda.
		g_part : if (2 ** j < W) generate
		begin
			-- tahap j: S(j) = '0' meneruskan masukan, S(j) = '1' menggeser kanan 2**j bit.
			v_stage(j + 1) <= v_stage(j) when S(j) = '0' else
								v_sign(2 ** j - 1 downto 0) & v_stage(j)(W - 1 downto 2 ** j);
		end generate g_part;

		-- bila 2**j >= W: geser melewati seluruh kata, hasilnya semua bit tanda.
		g_full : if (2 ** j >= W) generate
		begin
			-- tahap j: S(j) = '0' meneruskan masukan, S(j) = '1' mengisi seluruh kata dengan bit tanda.
			v_stage(j + 1) <= v_stage(j) when S(j) = '0' else v_sign;
		end generate g_full;
	end generate g_stage;

	-- luaran adalah keluaran tahap terakhir.
	Data <= v_stage(7);
end behavioral;
