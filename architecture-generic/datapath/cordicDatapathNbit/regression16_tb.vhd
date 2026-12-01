-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

-- Define entity
-- regresi W = 16: cordicDatapath asli (../architecture) vs cordicDatapathNbit generik.
-- keduanya diberi masukan acak yang sama dan dibandingkan tiap siklus clock.
entity regression16_tb is
end regression16_tb;

-- Define architecture
architecture sim of regression16_tb is
	component cordicDatapath16bit is
		port	(
					En		:		in		std_logic;							-- sinyal enable register
					Res		:		in		std_logic;							-- sinyal reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;							-- sinyal clock
					Load	:		in		std_logic;							-- pemilih mux: 1 = ambil X0, Y0, Z0
					Mode	:		in		std_logic;							-- 0 = rotasi, 1 = vektor
					K		:		in		std_logic_vector (3 downto 0);		-- langkah iterasi k (0-15)
					X0		:		in		std_logic_vector (15 downto 0);		-- nilai awal x (Q2.14)
					Y0		:		in		std_logic_vector (15 downto 0);		-- nilai awal y (Q2.14)
					Z0		:		in		std_logic_vector (15 downto 0);		-- nilai awal z (Q2.14)
					Xn		:		out		std_logic_vector (15 downto 0);		-- luaran x (Q2.14)
					Yn		:		out		std_logic_vector (15 downto 0);		-- luaran y (Q2.14)
					Zn		:		out		std_logic_vector (15 downto 0)		-- luaran z (Q2.14)
					);
	end component;

	component cordicDatapathNbit is
		generic	(
					W		:				positive := 16						-- lebar kata dalam bit
					);
		port	(
					En		:		in		std_logic;							-- sinyal enable register
					Res		:		in		std_logic;							-- sinyal reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;							-- sinyal clock
					Load	:		in		std_logic;							-- pemilih mux: 1 = ambil X0, Y0, Z0
					Mode	:		in		std_logic;							-- 0 = rotasi, 1 = vektor
					K		:		in		std_logic_vector (4 downto 0);		-- langkah iterasi k (0-31)
					X0		:		in		std_logic_vector (W - 1 downto 0);	-- nilai awal x
					Y0		:		in		std_logic_vector (W - 1 downto 0);	-- nilai awal y
					Z0		:		in		std_logic_vector (W - 1 downto 0);	-- nilai awal z
					Xn		:		out		std_logic_vector (W - 1 downto 0);	-- luaran x
					Yn		:		out		std_logic_vector (W - 1 downto 0);	-- luaran y
					Zn		:		out		std_logic_vector (W - 1 downto 0)	-- luaran z
					);
	end component;

	-- jumlah kasus acak
	constant CASES							:	integer := 500;
	-- sinyal kendali bersama
	signal	v_en, v_res, v_clk, v_load, v_mode	:	std_logic := '0';
	-- langkah iterasi k, 4 bit untuk datapath asli
	signal	v_k								:	std_logic_vector (3 downto 0) := (others => '0');
	-- langkah iterasi k, 5 bit untuk datapath generik (bit 4 = 0)
	signal	v_k5							:	std_logic_vector (4 downto 0) := (others => '0');
	-- nilai awal acak
	signal	v_x0, v_y0, v_z0				:	std_logic_vector (15 downto 0) := (others => '0');
	-- luaran datapath asli
	signal	v_xa, v_ya, v_za				:	std_logic_vector (15 downto 0);
	-- luaran datapath generik
	signal	v_xg, v_yg, v_zg				:	std_logic_vector (15 downto 0);

begin
	-- k 5 bit: bit 4 bernilai 0, bit bawah sama dengan k 4 bit.
	v_k5 <= '0' & v_k;

	-- datapath asli 16 bit
	u_orig : cordicDatapath16bit
		port map (En => v_en, Res => v_res, Clk => v_clk, Load => v_load, Mode => v_mode,
				  K => v_k, X0 => v_x0, Y0 => v_y0, Z0 => v_z0, Xn => v_xa, Yn => v_ya, Zn => v_za);

	-- datapath generik dengan W = 16
	u_gen : cordicDatapathNbit
		generic map (W => 16)
		port map (En => v_en, Res => v_res, Clk => v_clk, Load => v_load, Mode => v_mode,
				  K => v_k5, X0 => v_x0, Y0 => v_y0, Z0 => v_z0, Xn => v_xg, Yn => v_yg, Zn => v_zg);

	-- proses stimulus: kasus acak, muat lalu 16 iterasi, bandingkan tiap siklus
	stim : process
		variable	v_seed1, v_seed2	:	positive := 42;
		variable	v_r					:	real;
		variable	v_errors			:	integer := 0;
		variable	v_checks			:	integer := 0;

		-- satu siklus clock: tepi naik setelah 5 ns, lalu turun 5 ns kemudian
		procedure tick is
		begin
			wait for 5 ns;
			v_clk <= '1';
			wait for 5 ns;
			v_clk <= '0';
			wait for 1 ns;
		end procedure;

		-- bilangan acak 16 bit (0 .. 65535)
		impure function rand16 return std_logic_vector is
		begin
			uniform(v_seed1, v_seed2, v_r);
			return std_logic_vector(to_unsigned(integer(trunc(v_r * 65536.0)) mod 65536, 16));
		end function;

		-- bandingkan luaran kedua datapath, catat bila beda
		procedure check(c : integer; k : integer) is
		begin
			v_checks := v_checks + 1;
			-- jika salah satu luaran beda, laporkan (maksimal 20 laporan)
			if (v_xa /= v_xg or v_ya /= v_yg or v_za /= v_zg) then
				v_errors := v_errors + 1;
				-- laporan hanya untuk 20 kesalahan pertama
				if (v_errors <= 20) then
					report "FAIL kasus " & integer'image(c) & " k=" & integer'image(k) severity error;
				end if;
			end if;
		end procedure;

	begin
		-- reset awal satu siklus, cek keduanya nol
		v_res <= '1';
		tick;
		check(0, -1);
		v_res <= '0';
		-- telusuri semua kasus acak
		for c in 1 to CASES loop
			v_x0 <= rand16;
			v_y0 <= rand16;
			v_z0 <= rand16;
			uniform(v_seed1, v_seed2, v_r);
			-- mode acak: separuh rotasi, separuh vektor
			-- jika bilangan acak di bawah 0,5, pakai mode rotasi.
			if (v_r < 0.5) then
				v_mode <= '0';
			-- jika tidak, pakai mode vektor.
			else
				v_mode <= '1';
			end if;
			v_load <= '1';
			v_en <= '1';
			tick;
			check(c, -1);
			v_load <= '0';
			-- iterasi k = 0 .. 15
			for k in 0 to 15 loop
				v_k <= std_logic_vector(to_unsigned(k, 4));
				tick;
				check(c, k);
			end loop;
			-- tahan: En = 0, register tidak boleh berubah
			v_en <= '0';
			tick;
			check(c, 16);
		end loop;
		-- ringkasan
		-- jika tidak ada kesalahan, laporkan lulus.
		if (v_errors = 0) then
			report "PASS regresi W=16 kasus=" & integer'image(CASES) & " cek=" & integer'image(v_checks);
		-- jika ada kesalahan, laporkan gagal.
		else
			report "FAIL " & integer'image(v_errors) & " errors" severity failure;
		end if;
		wait;
	end process;
end sim;
