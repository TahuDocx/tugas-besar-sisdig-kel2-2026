-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

-- Define entity
entity shifterNbit_tb is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit
				);
end shifterNbit_tb;

-- Define architecture
architecture sim of shifterNbit_tb is
	-- sinyal masukan dan luaran unit yang diuji.
	signal	v_a		:	std_logic_vector (W - 1 downto 0)	:= (others => '0');
	signal	v_s		:	std_logic_vector (6 downto 0)		:= (others => '0');
	signal	v_data	:	std_logic_vector (W - 1 downto 0);

begin
	-- unit yang diuji: pergeseran kanan aritmetika selebar W bit.
	uut : entity work.shifterNbit
		generic map	(W => W)
		port map	(A => v_a, S => v_s, Data => v_data);

	-- proses uji: semua S = 0..127 untuk setiap nilai A, bandingkan dengan shift_right numeric_std.
	p_test : process
		variable	v_seed1		:	positive	:= 17;
		variable	v_seed2		:	positive	:= 4242;
		variable	v_rand		:	real;
		variable	v_val		:	std_logic_vector (W - 1 downto 0);
		variable	v_exp		:	std_logic_vector (W - 1 downto 0);
		variable	v_errors	:	natural		:= 0;

		-- jalankan satu nilai A untuk semua S dan hitung ketidakcocokan.
		procedure check_all (a_val : in std_logic_vector (W - 1 downto 0)) is
		begin
			-- uji setiap jumlah geser 0..127.
			for n in 0 to 127 loop
				v_a <= a_val;
				v_s <= std_logic_vector(to_unsigned(n, 7));
				wait for 10 ns;
				-- nilai acuan: geser kanan aritmetika dari numeric_std.
				v_exp := std_logic_vector(shift_right(signed(a_val), n));
				-- bandingkan luaran dengan acuan, laporkan 10 galat pertama.
				if (v_data /= v_exp) then
					v_errors := v_errors + 1;
					if (v_errors <= 10) then
						report "FAIL A=" & integer'image(to_integer(signed(a_val(W - 1 downto W - 8)))) & "(top8) S=" & integer'image(n) severity error;
					end if;
				end if;
			end loop;
		end procedure;
	begin
		-- nilai nol.
		check_all((others => '0'));
		-- semua bit satu (-1).
		check_all((others => '1'));
		-- positif terbesar 0111...1.
		v_val := (others => '1');
		v_val(W - 1) := '0';
		check_all(v_val);
		-- negatif terkecil 1000...0.
		v_val := (others => '0');
		v_val(W - 1) := '1';
		check_all(v_val);
		-- pola 0101... dan 1010...
		for i in 0 to W - 1 loop
			if (i mod 2 = 0) then
				v_val(i) := '1';
			-- indeks ganjil bernilai 0.
			else
				v_val(i) := '0';
			end if;
		end loop;
		check_all(v_val);
		check_all(not v_val);
		-- satu bit tunggal pada setiap posisi, positif dan negatif.
		for i in 0 to W - 1 loop
			v_val := (others => '0');
			v_val(i) := '1';
			check_all(v_val);
			check_all(not v_val);
		end loop;
		-- nilai acak semu dengan seed tetap, dibangun bit demi bit.
		for r in 0 to 39 loop
			for i in 0 to W - 1 loop
				uniform(v_seed1, v_seed2, v_rand);
				if (v_rand >= 0.5) then
					v_val(i) := '1';
				-- bit acak di bawah 0.5 bernilai 0.
				else
					v_val(i) := '0';
				end if;
			end loop;
			check_all(v_val);
		end loop;

		-- laporan akhir.
		if (v_errors = 0) then
			report "PASS";
		-- ada galat: laporkan jumlahnya dan hentikan simulasi.
		else
			report "FAIL " & integer'image(v_errors) & " errors" severity failure;
		end if;
		wait;
	end process;
end sim;
