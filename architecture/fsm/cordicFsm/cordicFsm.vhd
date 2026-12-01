-- Library
library ieee;
use ieee.std_logic_1164.all;

-- Define entity
entity cordicFsm is
	port	(
				Start	:		in		std_logic;						-- sinyal mulai (start)
				K			:		in		std_logic_vector(3 downto 0);						-- sinyal k = count dari counter
				Res		:		in		std_logic;						-- sinyal reset (sinkron, aktif tinggi)
				Clk		:		in		std_logic;						-- sinyal clock
				Load	:		out		std_logic;						-- pemilih mux datapath: 1 = ambil X0, Y0, Z0
				En		:		out		std_logic;						-- enable register X, Y, Z datapath
				KClr	:		out		std_logic;						-- reset counter k
				KInc	:		out		std_logic;						-- enable counter k (k <= k + 1)
				Done	:		out		std_logic						-- sinyal selesai, hasil x_N, y_N, z_N siap
				);
end cordicFsm;

-- Define architecture
architecture rtl of cordicFsm is
	component register4bit is
		port	(
					A			:		in		std_logic_vector (3 downto 0);	-- data A
					En		:		in		std_logic;						-- sinyal Enable
					Res		:		in		std_logic;						-- sinyal Reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;						-- sinyal Clock
					Data	:		out		std_logic_vector (3 downto 0)	-- luaran data
					);
	end component;

	-- sinyal k = N-1 (15)
	signal	v_klast			:	std_logic;
	-- bit state Q1 dan Q0 (IDLE = 00, ITER = 01, DONE = 11, 10 tidak dipakai)
	signal	v_q1, v_q0	:	std_logic;
	-- masukan D flip-flop state (state berikutnya)
	signal	v_d1, v_d0	:	std_logic;
	-- suku bersama ITER = not Q1 and Q0
	signal	v_iter			:	std_logic;
	-- masukan register state (2 bit atas tidak dipakai)
	signal	v_state_in	:	std_logic_vector (3 downto 0);
	-- luaran register state (2 bit atas tidak dipakai)
	signal	v_state			:	std_logic_vector (3 downto 0);

begin
	-- masukan register state: 2 bit atas 0, 2 bit bawah D1 dan D0.
	v_state_in <= "00" & v_d1 & v_d0;
  
	-- v_klast memeriksa counter K = N-1 = 15
	v_klast <= K(0) and K(1) and K(2) and K(3);

	-- register state, selalu aktif. Res sinkron membawa state ke IDLE (00).
	u_state : register4bit
		port map (A => v_state_in, En => '1', Res => Res, Clk => Clk, Data => v_state);

	-- suku ITER: state sekarang ITER (01).
	v_iter <= (not v_q1) and v_q0;
	-- D1 = ITER and v_klast + Q1 and Start (ITER ke DONE, DONE bertahan selama Start = 1).
	v_d1 <= (v_iter and v_klast) or (v_q1 and Start);
	-- D0 = Start + ITER (IDLE ke ITER, ITER bertahan atau ke DONE, DONE bertahan).
	v_d0 <= Start or v_iter;

	-- bit state Q1 diambil dari bit 1 register state.
	v_q1 <= v_state(1);
	-- bit state Q0 diambil dari bit 0 register state.
	v_q0 <= v_state(0);

	-- En aktif saat ITER, atau saat IDLE dan Start = 1 (Mealy).
	En <= v_iter or ((not v_q1) and Start);
	-- Load aktif saat IDLE (DONE: don't care).
	Load <= not v_q0;
	-- KClr aktif saat IDLE.
	KClr <= not v_q0;
	-- KInc aktif saat ITER.
	KInc <= v_iter;
	-- Done aktif saat DONE.
	Done <= v_q1;
end rtl;
