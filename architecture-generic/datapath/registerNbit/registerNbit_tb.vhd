-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Define entity
entity registerNbit_tb is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit
				);
end registerNbit_tb;

-- Define architecture
architecture sim of registerNbit_tb is
	-- sinyal penghubung ke unit yang diuji.
	signal	v_a		:	std_logic_vector (W - 1 downto 0) := (others => '0');
	signal	v_en	:	std_logic := '0';
	signal	v_res	:	std_logic := '0';
	signal	v_clk	:	std_logic := '0';
	signal	v_data	:	std_logic_vector (W - 1 downto 0);

begin
	-- unit yang diuji: register selebar W bit.
	uut : entity work.registerNbit
		generic map (W => W)
		port map (A => v_a, En => v_en, Res => v_res, Clk => v_clk, Data => v_data);

	-- proses pengujian: beri masukan, beri satu pulsa clock, bandingkan dengan model acuan.
	process
		-- model acuan nilai register.
		variable	v_ref		:	unsigned (W - 1 downto 0) := (others => '0');
		-- nilai uji khusus: semua 1 dan hanya MSB.
		variable	v_ones		:	unsigned (W - 1 downto 0) := (others => '1');
		variable	v_msb		:	unsigned (W - 1 downto 0) := (others => '0');
		-- cacah kesalahan dan nomor langkah.
		variable	v_errors	:	integer := 0;
		variable	v_step		:	integer := 0;

		-- prosedur satu langkah: terapkan masukan, beri pulsa clock, lalu periksa luaran.
		procedure step (a_in : in unsigned; en_in : in std_logic; res_in : in std_logic) is
		begin
			v_step := v_step + 1;
			-- terapkan masukan sebelum tepi clock.
			v_a <= std_logic_vector(a_in);
			v_en <= en_in;
			v_res <= res_in;
			wait for 5 ns;
			-- tepi naik clock.
			v_clk <= '1';
			-- perbarui model acuan: reset diutamakan dari enable.
			-- jika reset aktif, model acuan dikosongkan.
			if (res_in = '1') then
				v_ref := (others => '0');
			-- jika enable aktif, model acuan memuat masukan.
			elsif (en_in = '1') then
				v_ref := a_in;
			end if;
			wait for 1 ns;
			-- bandingkan luaran dengan model acuan.
			if (unsigned(v_data) /= v_ref) then
				report "FAIL register step " & integer'image(v_step) severity error;
				v_errors := v_errors + 1;
			end if;
			-- tepi turun clock.
			v_clk <= '0';
			wait for 4 ns;
		end procedure;
	begin
		-- siapkan nilai MSB saja.
		v_msb(W - 1) := '1';

		-- nilai awal register harus 0.
		wait for 1 ns;
		-- jika luaran awal bukan 0, catat kesalahan.
		if (unsigned(v_data) /= to_unsigned(0, W)) then
			report "FAIL register nilai awal" severity error;
			v_errors := v_errors + 1;
		end if;

		-- reset, lalu muat beberapa nilai dengan En = 1.
		step(to_unsigned(0, W), '0', '1');
		step(to_unsigned(16#1234#, W), '1', '0');
		step(v_ones, '1', '0');
		step(v_msb, '1', '0');
		step(to_unsigned(1, W), '1', '0');
		step(to_unsigned(16#A5A5#, W), '1', '0');
		step(to_unsigned(16#5A5A#, W), '1', '0');

		-- tahan nilai dengan En = 0 walau A berubah.
		step(v_ones, '0', '0');
		step(to_unsigned(16#1234#, W), '0', '0');

		-- reset diutamakan dari enable (Res = 1 dan En = 1).
		step(v_ones, '1', '1');
		step(v_msb, '1', '0');
		step(v_ones, '1', '1');

		-- reset saat En = 0 dan sesudahnya muat ulang.
		step(v_ones, '1', '0');
		step(v_msb, '0', '1');
		step(v_msb, '1', '0');

		-- laporan akhir.
		-- jika tidak ada kesalahan, laporkan lulus.
		if (v_errors = 0) then
			report "PASS";
		-- jika ada kesalahan, laporkan gagal.
		else
			report "FAIL " & integer'image(v_errors) & " errors" severity failure;
		end if;
		wait;
	end process;
end sim;
