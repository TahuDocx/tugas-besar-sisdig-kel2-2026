-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;
library std;
use std.textio.all;

-- Define entity
entity atanhLutNbit_tb is
	generic	(
				W		:				positive := 16						-- lebar kata (16 sampai 128, kelipatan 8), memilih golden_W<W>.txt
				);
end atanhLutNbit_tb;

-- Define architecture
architecture sim of atanhLutNbit_tb is
	-- alamat tabel ke DUT
	signal	v_sel	:	std_logic_vector (6 downto 0) := (others => '0');
	-- luaran DUT
	signal	v_data	:	std_logic_vector (W - 1 downto 0);
begin
	-- pasang DUT atanhLutNbit dengan lebar W.
	u_dut : entity work.atanhLutNbit
		generic map (W => W)
		port map (Sel => v_sel, Data => v_data);

	-- baca baris L dari golden file, beri Sel = k, bandingkan Data dengan atanh golden.
	p_check : process
		file		f_gold		:	text;
		variable	v_status	:	file_open_status;
		variable	v_line		:	line;
		variable	v_c			:	character;
		variable	v_k			:	integer;
		variable	v_shift		:	integer;
		variable	v_expected	:	std_logic_vector (W - 1 downto 0);
		variable	v_lines		:	integer := 0;
		variable	v_errors	:	integer := 0;
	begin
		file_open(v_status, f_gold, "golden_W" & integer'image(W) & ".txt", read_mode);
		assert (v_status = open_ok) report "FAIL: golden file tidak bisa dibuka" severity failure;

		-- baca file baris demi baris sampai baris pertama setelah blok L.
		while not endfile(f_gold) loop
			readline(f_gold, v_line);
			-- lewati baris kosong.
			if (v_line'length > 0) then
				read(v_line, v_c);
				-- baris L: k, shift (desimal), atanh (hex).
				if (v_c = 'L') then
					read(v_line, v_k);
					read(v_line, v_shift);
					hread(v_line, v_expected);
					v_sel <= std_logic_vector(to_unsigned(v_k, 7));
					wait for 1 ns;
					v_lines := v_lines + 1;
					-- bandingkan luaran DUT dengan nilai golden.
					if (v_data /= v_expected) then
						v_errors := v_errors + 1;
						report "FAIL k=" & integer'image(v_k) & " W=" & integer'image(W) severity error;
					end if;
				-- baris komentar: lewati.
				elsif (v_c = '#') then
					null;
				-- baris selain L dan #: blok L selesai.
				else
					exit;
				end if;
			end if;
		end loop;
		file_close(f_gold);

		-- harus tepat W baris L.
		if (v_lines /= W) then
			v_errors := v_errors + 1;
			report "FAIL jumlah baris L = " & integer'image(v_lines) severity error;
		end if;

		-- ringkasan hasil.
		if (v_errors = 0) then
			report "PASS";
		-- ada galat: laporkan jumlahnya dan hentikan simulasi.
		else
			report "FAIL " & integer'image(v_errors) & " errors" severity failure;
		end if;
		wait;
	end process;
end sim;
