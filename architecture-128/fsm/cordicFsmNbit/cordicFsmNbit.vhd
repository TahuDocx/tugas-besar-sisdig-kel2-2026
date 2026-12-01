-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Define entity
entity cordicFsmNbit is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit (4 sampai 128)
				);
	port	(
				Start	:		in		std_logic;							-- sinyal mulai (start)
				K		:		in		std_logic_vector (6 downto 0);		-- sinyal k = count dari counter (0 sampai W-1)
				Res		:		in		std_logic;							-- sinyal reset (sinkron, aktif tinggi)
				Clk		:		in		std_logic;							-- sinyal clock
				Load	:		out		std_logic;							-- pemilih mux datapath: 1 = ambil X0, Y0, Z0
				En		:		out		std_logic;							-- enable register X, Y, Z datapath
				KClr	:		out		std_logic;							-- reset counter k
				KInc	:		out		std_logic;							-- enable counter k (k <= k + 1)
				Done	:		out		std_logic							-- sinyal selesai, hasil x_N, y_N, z_N siap
				);
end cordicFsmNbit;

-- Define architecture
architecture rtl of cordicFsmNbit is
	-- register 4 bit untuk menyimpan state FSM (Q1, Q0; bit 2 dan 3 tidak dipakai)
	component register4bit is
		port	(
					A		:		in		std_logic_vector (3 downto 0);		-- data A
					En		:		in		std_logic;							-- sinyal Enable
					Res		:		in		std_logic;							-- sinyal Reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;							-- sinyal Clock
					Data	:		out		std_logic_vector (3 downto 0)		-- luaran data
					);
	end component;

	-- penghitung biner sinkron generik, dipakai sebagai penghitung fase 3 bit
	component counterNbit is
		generic	(
					W		:				positive := 5						-- lebar penghitung dalam bit
					);
		port	(
					En		:		in		std_logic;							-- sinyal enable
					Res		:		in		std_logic;							-- sinyal reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;							-- sinyal clock
					Count	:		out		std_logic_vector (W - 1 downto 0)	-- hasil penghitungan
					);
	end component;

	-- nilai pembanding konstanta K = W - 1 (mod 128 agar aman saat elaborasi)
	constant	c_klast_val		:	std_logic_vector (6 downto 0) := std_logic_vector(to_unsigned((W - 1) mod 128, 7));

	-- sinyal k = W - 1
	signal	v_klast			:	std_logic;
	-- bit state Q1 dan Q0 (IDLE = 00, ITER = 01, DONE = 11, 10 tidak dipakai)
	signal	v_q1, v_q0		:	std_logic;
	-- fase P pada ITER (0 = siklus tunggu, 1 = siklus tangkap, tiap 8 clock sekali)
	signal	v_p				:	std_logic;
	-- hitungan fase 0-7 selama ITER dan reset penghitung fase (di luar ITER atau Res)
	signal	v_ph			:	std_logic_vector (2 downto 0);
	signal	v_ph_res		:	std_logic;
	-- masukan flip-flop state berikutnya (D1 dan D0)
	signal	v_d1, v_d0		:	std_logic;
	-- suku bersama ITER = not Q1 and Q0
	signal	v_iter			:	std_logic;
	-- suku fase tangkap ITER = ITER and P
	signal	v_step			:	std_logic;
	-- masukan register state (bit 3 tidak dipakai)
	signal	v_state_in		:	std_logic_vector (3 downto 0);
	-- luaran register state (bit 3 tidak dipakai)
	signal	v_state			:	std_logic_vector (3 downto 0);

begin
	-- pastikan W berada pada rentang yang didukung (4 sampai 128).
	assert (W >= 4 and W <= 128)
		report "cordicFsmNbit: W harus 4 sampai 128"
		severity failure;

	-- masukan register state: bit 3 dan 2 = 0 (tidak dipakai), bit 1..0 = D1..D0.
	v_state_in <= "00" & v_d1 & v_d0;

	-- v_klast bernilai 1 saat counter K mencapai W - 1.
	v_klast <= '1' when (K = c_klast_val) else '0';

	-- register state, selalu aktif. Res sinkron membawa state ke IDLE (000).
	u_state : register4bit
		port map (A => v_state_in, En => '1', Res => Res, Clk => Clk, Data => v_state);

	-- bit state Q1 diambil dari bit 1 register state.
	v_q1 <= v_state(1);

	-- bit state Q0 diambil dari bit 0 register state.
	v_q0 <= v_state(0);

	-- penghitung fase: bertambah tiap clock selama ITER, kembali 0 di luar ITER atau saat Res.
	v_ph_res <= Res or (not v_iter);

	-- penghitung fase 3 bit (0 sampai 7), satu iterasi = 8 clock agar adder ripple W bit sempat stabil.
	u_phase : counterNbit
		generic map (W => 3)
		port map (En => v_iter, Res => v_ph_res, Clk => Clk, Count => v_ph);

	-- fase tangkap P = 1 pada fase ke-8 (hitungan 7) dari ITER.
	v_p <= '1' when (v_ph = "111") else '0';

	-- suku ITER: state sekarang adalah ITER (Q1 = 0, Q0 = 1).
	v_iter <= (not v_q1) and v_q0;

	-- suku langkah tangkap: fase ke-8 ITER saat P = 1.
	v_step <= v_iter and v_p;

	-- D1: masuk DONE setelah langkah terakhir selesai, atau bertahan di DONE saat Start = 1.
	v_d1 <= (v_step and v_klast) or (v_q1 and Start);

	-- D0: masuk ITER saat Start = 1, bertahan di ITER, atau bertahan di DONE saat Start = 1.
	v_d0 <= Start or v_iter;

	-- En aktif saat fase tangkap ITER, atau saat IDLE dengan Start = 1 (Mealy load).
	En <= v_step or ((not v_q1) and (not v_q0) and Start);

	-- Load aktif saat IDLE (Q0 = 0).
	Load <= not v_q0;

	-- KClr aktif saat IDLE (Q0 = 0).
	KClr <= not v_q0;

	-- KInc aktif saat fase tangkap ITER.
	KInc <= v_step;

	-- Done aktif saat DONE (Q1 = 1).
	Done <= v_q1;
end rtl;
