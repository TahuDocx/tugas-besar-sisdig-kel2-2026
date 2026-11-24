-- Library
library ieee;
use ieee.std_logic_1164.all;
use work.lutConst.all;

-- Define entity
entity cordicDatapath16bit is
	port	(
				En		:		in		std_logic;						-- sinyal enable register (aktif saat load dan ITER)
				Res		:		in		std_logic;						-- sinyal reset (sinkron, aktif tinggi)
				Clk		:		in		std_logic;						-- sinyal clock
				Load	:		in		std_logic;						-- pemilih mux: 1 = ambil X0, Y0, Z0
				Mode	:		in		std_logic;						-- 0 = rotasi, 1 = vektor
				K		:		in		std_logic_vector (3 downto 0);	-- langkah iterasi k (0-15), dari FSM
				X0		:		in		std_logic_vector (15 downto 0);	-- nilai awal x (Q2.14)
				Y0		:		in		std_logic_vector (15 downto 0);	-- nilai awal y (Q2.14)
				Z0		:		in		std_logic_vector (15 downto 0);	-- nilai awal z (Q2.14)
				Xn		:		out		std_logic_vector (15 downto 0);	-- luaran x_N (Q2.14)
				Yn		:		out		std_logic_vector (15 downto 0);	-- luaran y_N (Q2.14)
				Zn		:		out		std_logic_vector (15 downto 0)	-- luaran z_N (Q2.14)
				);
end cordicDatapath16bit;

-- Define architecture
architecture structural of cordicDatapath16bit is
	component register16bit is
		port	(
					A		:		in		std_logic_vector (15 downto 0);	-- data A
					En		:		in		std_logic;						-- sinyal Enable
					Res		:		in		std_logic;						-- sinyal Reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;						-- sinyal Clock
					Data	:		out		std_logic_vector (15 downto 0)	-- luaran data
					);
	end component;

	component mux16bit2to1 is
		port	(
					A		:		in		std_logic_vector (15 downto 0);	-- data A, dipilih saat Sel = '0'
					B		:		in		std_logic_vector (15 downto 0);	-- data B, dipilih saat Sel = '1'
					Sel		:		in		std_logic;						-- sinyal pemilih
					Data	:		out		std_logic_vector (15 downto 0)	-- luaran data terpilih
					);
	end component;

	component fullAdder16bit is
		port	(
					A		:		in		std_logic_vector (15 downto 0);	-- data masukan A
					B		:		in		std_logic_vector (15 downto 0);	-- data masukan B
					Cin		:		in		std_logic;						-- carry masukan
					S		:		out		std_logic_vector (15 downto 0);	-- hasil penjumlahan
					Cout	:		out		std_logic						-- carry luaran
					);
	end component;

	component shifter16bit is
		port	(
					A		:		in		std_logic_vector (15 downto 0);	-- data A (bertanda, Q2.14)
					S		:		in		std_logic_vector (3 downto 0);	-- jumlah geser ke kanan (0-15)
					Data	:		out		std_logic_vector (15 downto 0)	-- luaran data, A digeser S bit
					);
	end component;

	component lut16bit4sel is
		generic	(
					Table	:				LutArray						-- isi tabel: SHIFT_LUT atau ATANH_LUT
					);
		port	(
					Sel		:		in		std_logic_vector (3 downto 0);	-- alamat tabel (langkah k, 0-15)
					Data	:		out		std_logic_vector (15 downto 0)	-- luaran isi tabel pada alamat Sel
					);
	end component;

	-- isi register X, Y, Z
	signal	v_x, v_y, v_z				:	std_logic_vector (15 downto 0);
	-- luaran mux masukan register (nilai awal atau hasil iterasi)
	signal	v_x_in, v_y_in, v_z_in		:	std_logic_vector (15 downto 0);
	-- hasil add/sub (x_next, y_next, z_next)
	signal	v_x_next, v_y_next, v_z_next	:	std_logic_vector (15 downto 0);
	-- luaran barrel shifter: x >>> s dan y >>> s
	signal	v_xs, v_ys					:	std_logic_vector (15 downto 0);
	-- luaran ROM: s[k] (4 bit bawah dipakai) dan A[k] = atanh(2^-s[k]) dalam Q2.14
	signal	v_shift, v_atanh			:	std_logic_vector (15 downto 0);
	-- arah putaran d dan sinyal kurang untuk x/y (not d) dan z (d)
	signal	v_d, v_sub_xy, v_sub_z		:	std_logic;
	-- mask xor: semua bit = sinyal kurang, untuk membalik operand B saat mengurangi
	signal	v_mask_xy, v_mask_z			:	std_logic_vector (15 downto 0);
	-- operand B add/sub setelah dibalik (komplemen satu bila mengurangi)
	signal	v_xb, v_yb, v_zb			:	std_logic_vector (15 downto 0);

begin
	-- === ROM: s[k] dan A[k], alamat = K ===
	u_shift_lut : lut16bit4sel
		generic map (Table => SHIFT_LUT)
		port map (Sel => K, Data => v_shift);

	u_atanh_lut : lut16bit4sel
		generic map (Table => ATANH_LUT)
		port map (Sel => K, Data => v_atanh);

	-- === mux masukan: Load = 1 ambil nilai awal, Load = 0 ambil hasil iterasi ===
	u_mux_x : mux16bit2to1
		port map (A => v_x_next, B => X0, Sel => Load, Data => v_x_in);

	u_mux_y : mux16bit2to1
		port map (A => v_y_next, B => Y0, Sel => Load, Data => v_y_in);

	u_mux_z : mux16bit2to1
		port map (A => v_z_next, B => Z0, Sel => Load, Data => v_z_in);

	-- === register X, Y, Z ===
	u_reg_x : register16bit
		port map (A => v_x_in, En => En, Res => Res, Clk => Clk, Data => v_x);

	u_reg_y : register16bit
		port map (A => v_y_in, En => En, Res => Res, Clk => Clk, Data => v_y);

	u_reg_z : register16bit
		port map (A => v_z_in, En => En, Res => Res, Clk => Clk, Data => v_z);

	-- === barrel shifter: geser kanan aritmetika sebanyak s[k] ===
	u_shift_x : shifter16bit
		port map (A => v_x, S => v_shift(3 downto 0), Data => v_xs);

	u_shift_y : shifter16bit
		port map (A => v_y, S => v_shift(3 downto 0), Data => v_ys);

	-- === logika arah ===
	-- d = Mode ? y[15] : not z[15]. rotasi: d = 1 bila z >= 0. vektor: d = 1 bila y < 0.
	v_d <= v_y(15) when (Mode = '1') else not v_z(15);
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
	u_add_x : fullAdder16bit
		port map (A => v_x, B => v_yb, Cin => v_sub_xy, S => v_x_next, Cout => open);

	-- y_next = y + d * (x >>> s)
	u_add_y : fullAdder16bit
		port map (A => v_y, B => v_xb, Cin => v_sub_xy, S => v_y_next, Cout => open);

	-- z_next = z - d * A[k]
	u_add_z : fullAdder16bit
		port map (A => v_z, B => v_zb, Cin => v_sub_z, S => v_z_next, Cout => open);

	-- === luaran: isi register ===
	-- isi register X dimasukkan ke luaran Xn.
	Xn <= v_x;
	-- isi register Y dimasukkan ke luaran Yn.
	Yn <= v_y;
	-- isi register Z dimasukkan ke luaran Zn.
	Zn <= v_z;
end structural;
