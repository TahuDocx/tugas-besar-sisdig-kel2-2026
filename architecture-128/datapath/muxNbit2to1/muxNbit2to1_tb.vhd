-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Define entity
entity muxNbit2to1_tb is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit
				);
end muxNbit2to1_tb;

-- Define architecture
architecture sim of muxNbit2to1_tb is
	-- sinyal penghubung ke unit yang diuji.
	signal	v_a		:	std_logic_vector (W - 1 downto 0) := (others => '0');
	signal	v_b		:	std_logic_vector (W - 1 downto 0) := (others => '0');
	signal	v_sel	:	std_logic := '0';
	signal	v_data	:	std_logic_vector (W - 1 downto 0);

begin
	-- unit yang diuji: mux 2 ke 1 selebar W bit.
	uut : entity work.muxNbit2to1
		generic map (W => W)
		port map (A => v_a, B => v_b, Sel => v_sel, Data => v_data);

	-- proses pengujian: 50 pasang nilai, masing-masing dengan Sel = 0 dan Sel = 1.
	process
		-- nilai uji dan nilai acuan.
		variable	v_val_a		:	unsigned (W - 1 downto 0);
		variable	v_val_b		:	unsigned (W - 1 downto 0);
		variable	v_exp		:	unsigned (W - 1 downto 0);
		-- cacah kesalahan.
		variable	v_errors	:	integer := 0;
	begin
		-- ulangi untuk 50 pasang nilai.
		for i in 0 to 49 loop
			-- bentuk pasangan nilai A dan B yang berbeda tiap iterasi.
			v_val_a := to_unsigned(i * 1237 + 11, W);
			v_val_b := to_unsigned(i * 1301 + 7, W);
			-- pada iterasi ganjil, B dibuat kebalikan A agar semua bit berbeda.
			if (i mod 2 = 1) then
				v_val_b := not v_val_a;
			end if;
			-- pada kelipatan 10, pakai nilai semua 1 dan hanya MSB.
			if (i mod 10 = 0) then
				v_val_a := (others => '1');
				v_val_b := (others => '0');
				v_val_b(W - 1) := '1';
			end if;
			v_a <= std_logic_vector(v_val_a);
			v_b <= std_logic_vector(v_val_b);

			-- uji kedua nilai Sel.
			for s in 0 to 1 loop
				-- terapkan Sel dan tentukan nilai acuan.
				-- jika Sel = 0, acuannya A.
				if (s = 0) then
					v_sel <= '0';
					v_exp := v_val_a;
				-- jika Sel = 1, acuannya B.
				else
					v_sel <= '1';
					v_exp := v_val_b;
				end if;
				wait for 10 ns;
				-- bandingkan luaran dengan nilai acuan.
				if (unsigned(v_data) /= v_exp) then
					report "FAIL mux i=" & integer'image(i) & " Sel=" & integer'image(s) severity error;
					v_errors := v_errors + 1;
				end if;
			end loop;
		end loop;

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
