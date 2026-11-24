-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;
library std;
use std.textio.all;

-- Define entity
entity cordicDatapathNbit_tb is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit (16, 24, 32)
				);
end cordicDatapathNbit_tb;

-- Define architecture
architecture sim of cordicDatapathNbit_tb is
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

	-- sinyal kendali datapath
	signal	v_en, v_res, v_clk, v_load, v_mode	:	std_logic := '0';
	-- langkah iterasi k
	signal	v_k							:	std_logic_vector (4 downto 0) := (others => '0');
	-- nilai awal x, y, z
	signal	v_x0, v_y0, v_z0			:	std_logic_vector (W - 1 downto 0) := (others => '0');
	-- luaran register x, y, z
	signal	v_xn, v_yn, v_zn			:	std_logic_vector (W - 1 downto 0);

begin
	-- unit yang diuji
	u_dut : cordicDatapathNbit
		generic map (W => W)
		port map (En => v_en, Res => v_res, Clk => v_clk, Load => v_load, Mode => v_mode,
				  K => v_k, X0 => v_x0, Y0 => v_y0, Z0 => v_z0, Xn => v_xn, Yn => v_yn, Zn => v_zn);

	-- proses stimulus: baca golden_W<W>.txt, jalankan tiap kasus, bandingkan tiap langkah
	stim : process
		-- file golden dari tools/gen_golden.py
		file		f_golden	:	text;
		-- baris yang sedang dibaca dan karakter pertamanya (L, C, N, #)
		variable	v_line		:	line;
		variable	v_c			:	character;
		-- langkah k dan mode (0 = rotasi, 1 = vektor) dari golden
		variable	v_step		:	integer;
		variable	v_mode_i	:	integer;
		-- nilai x, y, z golden pada langkah v_step
		variable	v_gx, v_gy, v_gz	:	std_logic_vector (W - 1 downto 0);
		-- jumlah kasus terbaca dan jumlah kasus menurut baris "N" (-1 = belum ada)
		variable	v_case		:	integer := 0;
		variable	v_expected	:	integer := -1;
		-- jumlah kesalahan dan jumlah pengecekan
		variable	v_errors	:	integer := 0;
		variable	v_checks	:	integer := 0;

		-- satu siklus clock: tepi naik setelah 5 ns, lalu turun 5 ns kemudian
		procedure tick is
		begin
			wait for 5 ns;
			v_clk <= '1';
			wait for 5 ns;
			v_clk <= '0';
			wait for 1 ns;
		end procedure;

		-- baca satu baris langkah "k x y z" ke v_step, v_gx, v_gy, v_gz
		procedure readStep is
		begin
			readline(f_golden, v_line);
			read(v_line, v_step);
			hread(v_line, v_gx);
			hread(v_line, v_gy);
			hread(v_line, v_gz);
		end procedure;

		-- bandingkan luaran register dengan golden langkah v_step, catat bila beda
		procedure check is
		begin
			v_checks := v_checks + 1;
			-- jika salah satu luaran beda dari golden, laporkan (maksimal 20 laporan)
			if (v_xn /= v_gx or v_yn /= v_gy or v_zn /= v_gz) then
				v_errors := v_errors + 1;
				-- laporan hanya untuk 20 kesalahan pertama
				if (v_errors <= 20) then
					report "FAIL kasus " & integer'image(v_case) & " k=" & integer'image(v_step)
						& " x=" & integer'image(to_integer(signed(v_xn))) & "/" & integer'image(to_integer(signed(v_gx)))
						& " y=" & integer'image(to_integer(signed(v_yn))) & "/" & integer'image(to_integer(signed(v_gy)))
						& " z=" & integer'image(to_integer(signed(v_zn))) & "/" & integer'image(to_integer(signed(v_gz)))
						severity error;
				end if;
			end if;
		end procedure;

	begin
		file_open(f_golden, "golden_W" & integer'image(W) & ".txt", read_mode);
		-- reset awal satu siklus
		v_res <= '1';
		tick;
		v_res <= '0';
		-- telusuri file baris demi baris
		while not endfile(f_golden) loop
			readline(f_golden, v_line);
			-- baris kosong dilewati
			if (v_line'length > 0) then
				read(v_line, v_c);
				-- baris "C mode": kasus baru, muat nilai awal lalu iterasi W langkah
				if (v_c = 'C') then
					v_case := v_case + 1;
					read(v_line, v_mode_i);
					readStep;
					-- mode 1 dari golden: vektor
					if (v_mode_i = 1) then
						v_mode <= '1';
					-- mode 0 dari golden: rotasi
					else
						v_mode <= '0';
					end if;
					-- muat X0, Y0, Z0 (Load = 1, En = 1)
					v_x0 <= v_gx;
					v_y0 <= v_gy;
					v_z0 <= v_gz;
					v_load <= '1';
					v_en <= '1';
					tick;
					check;
					v_load <= '0';
					-- iterasi k = 0 .. W - 1, cek isi register setelah tiap clock
					for k in 0 to W - 1 loop
						readStep;
						v_k <= std_logic_vector(to_unsigned(k, 5));
						tick;
						check;
					end loop;
					-- tahan: En = 0 dan K berubah, register tidak boleh berubah
					v_en <= '0';
					v_k <= (others => '1');
					tick;
					check;
				-- baris "N jumlah": jumlah kasus yang seharusnya ada di file
				elsif (v_c = 'N') then
					read(v_line, v_expected);
				end if;
			end if;
		end loop;
		file_close(f_golden);
		-- reset di tengah: Res = 1 mengalahkan En dan Load, semua register menjadi 0
		v_x0 <= (others => '1');
		v_load <= '1';
		v_en <= '1';
		v_res <= '1';
		tick;
		v_step := -1;
		v_gx := (others => '0');
		v_gy := (others => '0');
		v_gz := (others => '0');
		check;
		-- ringkasan: PASS bila semua langkah cocok dan jumlah kasus sama dengan baris "N"
		if (v_errors = 0 and v_case > 0 and v_case = v_expected) then
			report "PASS W=" & integer'image(W) & " kasus=" & integer'image(v_case)
				& " cek=" & integer'image(v_checks);
		-- ada langkah yang beda, atau file golden terpotong
		else
			report "FAIL " & integer'image(v_errors) & " errors, kasus=" & integer'image(v_case)
				& "/" & integer'image(v_expected) severity failure;
		end if;
		wait;
	end process;
end sim;
