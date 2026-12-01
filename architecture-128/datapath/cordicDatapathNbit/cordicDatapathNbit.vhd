-- Library
library ieee;
use ieee.std_logic_1164.all;

-- Define entity
entity cordicDatapathNbit is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit (16 sampai 128, kelipatan 8), format Q2.(W-2)
				);
	port	(
				En		:		in		std_logic;							-- sinyal enable register (aktif saat load dan ITER)
				Res		:		in		std_logic;							-- sinyal reset (sinkron, aktif tinggi)
				Clk		:		in		std_logic;							-- sinyal clock
				Load	:		in		std_logic;							-- pemilih mux: 1 = ambil X0, Y0, Z0
				Mode	:		in		std_logic;							-- 0 = rotasi, 1 = vektor
				K		:		in		std_logic_vector (6 downto 0);		-- langkah iterasi k (0 sampai W-1), dari FSM
				X0		:		in		std_logic_vector (W - 1 downto 0);	-- nilai awal x (Q2.(W-2))
				Y0		:		in		std_logic_vector (W - 1 downto 0);	-- nilai awal y (Q2.(W-2))
				Z0		:		in		std_logic_vector (W - 1 downto 0);	-- nilai awal z (Q2.(W-2))
				Xn		:		out		std_logic_vector (W - 1 downto 0);	-- luaran x_N (Q2.(W-2))
				Yn		:		out		std_logic_vector (W - 1 downto 0);	-- luaran y_N (Q2.(W-2))
				Zn		:		out		std_logic_vector (W - 1 downto 0)	-- luaran z_N (Q2.(W-2))
				);
end cordicDatapathNbit;

-- Define architecture
architecture structural of cordicDatapathNbit is
	-- register W bit dengan enable dan reset sinkron (X, Y, Z)
	component registerNbit is
		generic	(
					W		:				positive := 16						-- lebar kata dalam bit
					);
		port	(
					A		:		in		std_logic_vector (W - 1 downto 0);	-- data A
					En		:		in		std_logic;							-- sinyal Enable
					Res		:		in		std_logic;							-- sinyal Reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;							-- sinyal Clock
					Data	:		out		std_logic_vector (W - 1 downto 0)	-- luaran data
					);
	end component;

	-- mux 2 ke 1 selebar W bit (nilai awal atau hasil iterasi)
	component muxNbit2to1 is
		generic	(
					W		:				positive := 16						-- lebar kata dalam bit
					);
		port	(
					A		:		in		std_logic_vector (W - 1 downto 0);	-- data A, dipilih saat Sel = '0'
					B		:		in		std_logic_vector (W - 1 downto 0);	-- data B, dipilih saat Sel = '1'
					Sel		:		in		std_logic;							-- sinyal pemilih
					Data	:		out		std_logic_vector (W - 1 downto 0)	-- luaran data terpilih
					);
	end component;

	-- penjumlah ripple carry W bit (add/sub x, y, z)
	component fullAdderNbit is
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
	end component;

	-- barrel shifter kanan aritmetika W bit, geser 0-127
	component shifterNbit is
		generic	(
					W		:				positive := 16						-- lebar kata dalam bit
					);
		port	(
					A		:		in		std_logic_vector (W - 1 downto 0);	-- data A (bertanda, Q2.(W-2))
					S		:		in		std_logic_vector (6 downto 0);		-- jumlah geser ke kanan (0-127)
					Data	:		out		std_logic_vector (W - 1 downto 0)	-- luaran data, A digeser S bit
					);
	end component;

	-- ROM sudut A[k] = atanh(2^-s[k]) dalam Q2.(W-2)
	component atanhLutNbit is
		generic	(
					W		:				positive := 16						-- lebar kata dalam bit
					);
		port	(
					Sel		:		in		std_logic_vector (6 downto 0);		-- alamat tabel (langkah k, 0-127)
					Data	:		out		std_logic_vector (W - 1 downto 0)	-- atanh(2^-s[k]) dalam Q2.(W-2)
					);
	end component;

	-- ROM jadwal geser s[k], 7 bit
	component shiftLut is
		port	(
					Sel		:		in		std_logic_vector (6 downto 0);		-- alamat tabel (langkah k, 0-127)
					Data	:		out		std_logic_vector (6 downto 0)		-- jumlah geser s[k]
					);
	end component;

	-- isi register X, Y, Z
	signal	v_x, v_y, v_z					:	std_logic_vector (W - 1 downto 0);
	-- luaran mux masukan register (nilai awal atau hasil iterasi)
	signal	v_x_in, v_y_in, v_z_in			:	std_logic_vector (W - 1 downto 0);
	-- hasil add/sub (x_next, y_next, z_next)
	signal	v_x_next, v_y_next, v_z_next	:	std_logic_vector (W - 1 downto 0);
	-- luaran barrel shifter: x >>> s dan y >>> s
	signal	v_xs, v_ys						:	std_logic_vector (W - 1 downto 0);
	-- luaran ROM geser: s[k]
	signal	v_shift							:	std_logic_vector (6 downto 0);
	-- luaran ROM sudut: A[k] = atanh(2^-s[k]) dalam Q2.(W-2)
	signal	v_atanh							:	std_logic_vector (W - 1 downto 0);
	-- arah putaran d dan sinyal kurang untuk x/y (not d) dan z (d)
	signal	v_d, v_sub_xy, v_sub_z			:	std_logic;
	-- mask xor: semua bit = sinyal kurang, untuk membalik operand B saat mengurangi
	signal	v_mask_xy, v_mask_z				:	std_logic_vector (W - 1 downto 0);
	-- operand B add/sub setelah dibalik (komplemen satu bila mengurangi)
	signal	v_xb, v_yb, v_zb				:	std_logic_vector (W - 1 downto 0);

begin
	-- W harus 4 sampai 128: tabel induk Q2.126 berisi 128 entri dan K 7 bit.
	assert (W >= 4 and W <= 128) report "cordicDatapathNbit: W harus 4 sampai 128" severity failure;

	-- === ROM: s[k] dan A[k], alamat = K ===
	-- ROM geser: s[k] untuk kedua barrel shifter
	u_shift_lut : shiftLut
		port map (Sel => K, Data => v_shift);

	-- ROM sudut: A[k] untuk add/sub z
	u_atanh_lut : atanhLutNbit
		generic map (W => W)
		port map (Sel => K, Data => v_atanh);

	-- === mux masukan: Load = 1 ambil nilai awal, Load = 0 ambil hasil iterasi ===
	-- mux masukan register X: X0 atau x_next
	u_mux_x : muxNbit2to1
		generic map (W => W)
		port map (A => v_x_next, B => X0, Sel => Load, Data => v_x_in);

	-- mux masukan register Y: Y0 atau y_next
	u_mux_y : muxNbit2to1
		generic map (W => W)
		port map (A => v_y_next, B => Y0, Sel => Load, Data => v_y_in);

	-- mux masukan register Z: Z0 atau z_next
	u_mux_z : muxNbit2to1
		generic map (W => W)
		port map (A => v_z_next, B => Z0, Sel => Load, Data => v_z_in);

	-- === register X, Y, Z ===
	-- register X menyimpan x[k]
	u_reg_x : registerNbit
		generic map (W => W)
		port map (A => v_x_in, En => En, Res => Res, Clk => Clk, Data => v_x);

	-- register Y menyimpan y[k]
	u_reg_y : registerNbit
		generic map (W => W)
		port map (A => v_y_in, En => En, Res => Res, Clk => Clk, Data => v_y);

	-- register Z menyimpan z[k]
	u_reg_z : registerNbit
		generic map (W => W)
		port map (A => v_z_in, En => En, Res => Res, Clk => Clk, Data => v_z);

	-- === barrel shifter: geser kanan aritmetika sebanyak s[k] ===
	-- shifter X: x >>> s[k], operand untuk y_next
	u_shift_x : shifterNbit
		generic map (W => W)
		port map (A => v_x, S => v_shift, Data => v_xs);

	-- shifter Y: y >>> s[k], operand untuk x_next
	u_shift_y : shifterNbit
		generic map (W => W)
		port map (A => v_y, S => v_shift, Data => v_ys);

	-- === logika arah ===
	-- d = Mode ? y[W-1] : not z[W-1]. rotasi: d = 1 bila z >= 0. vektor: d = 1 bila y < 0.
	v_d <= v_y(W - 1) when (Mode = '1') else not v_z(W - 1);
	-- x dan y mengurangi saat d = 0 (d = 1: x+ y+, d = 0: x- y-).
	v_sub_xy <= not v_d;
	-- z mengurangi saat d = 1 (d = 1: z-, d = 0: z+).
	v_sub_z <= v_d;
	-- mask x/y berisi v_sub_xy di semua bit.
	v_mask_xy <= (others => v_sub_xy);
	-- mask z berisi v_sub_z di semua bit.
	v_mask_z <= (others => v_sub_z);

	-- === add/sub: A + (B xor sub) + sub = A + B atau A - B (komplemen dua) ===
	-- operand B untuk x (y >>> s), dibalik bila mengurangi.
	v_yb <= v_ys xor v_mask_xy;
	-- operand B untuk y (x >>> s), dibalik bila mengurangi.
	v_xb <= v_xs xor v_mask_xy;
	-- operand B untuk z (A[k]), dibalik bila mengurangi.
	v_zb <= v_atanh xor v_mask_z;

	-- x_next = x + d * (y >>> s)
	u_add_x : fullAdderNbit
		generic map (W => W)
		port map (A => v_x, B => v_yb, Cin => v_sub_xy, S => v_x_next, Cout => open);

	-- y_next = y + d * (x >>> s)
	u_add_y : fullAdderNbit
		generic map (W => W)
		port map (A => v_y, B => v_xb, Cin => v_sub_xy, S => v_y_next, Cout => open);

	-- z_next = z - d * A[k]
	u_add_z : fullAdderNbit
		generic map (W => W)
		port map (A => v_z, B => v_zb, Cin => v_sub_z, S => v_z_next, Cout => open);

	-- === luaran: isi register ===
	-- isi register X dimasukkan ke luaran Xn.
	Xn <= v_x;
	-- isi register Y dimasukkan ke luaran Yn.
	Yn <= v_y;
	-- isi register Z dimasukkan ke luaran Zn.
	Zn <= v_z;
end structural;
