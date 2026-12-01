-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

-- Define entity
entity fullAdderNbit_tb is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit
				);
end fullAdderNbit_tb;

-- Define architecture
architecture sim of fullAdderNbit_tb is
	-- sinyal penghubung ke unit yang diuji.
	signal	v_a		:	std_logic_vector (W - 1 downto 0) := (others => '0');
	signal	v_b		:	std_logic_vector (W - 1 downto 0) := (others => '0');
	signal	v_cin	:	std_logic := '0';
	signal	v_s		:	std_logic_vector (W - 1 downto 0);
	signal	v_cout	:	std_logic;

begin
	-- unit yang diuji: penjumlah ripple carry selebar W bit.
	uut : entity work.fullAdderNbit
		generic map (W => W)
		port map (A => v_a, B => v_b, Cin => v_cin, S => v_s, Cout => v_cout);

	-- proses pengujian: pojok nilai dan 200 pasang acak.
	process
		-- benih generator acak (tetap, agar hasil dapat diulang).
		variable	v_seed1		:	positive := 7;
		variable	v_seed2		:	positive := 1234;
		variable	v_rand		:	real;
		-- nilai uji, nilai pojok, dan jumlah acuan selebar W + 1 bit.
		variable	v_val_a		:	unsigned (W - 1 downto 0);
		variable	v_val_b		:	unsigned (W - 1 downto 0);
		variable	v_val_cin	:	std_logic;
		variable	v_sum		:	unsigned (W downto 0);
		-- tipe larik nilai pojok.
		type	CornerArray	is array (0 to 3) of unsigned (W - 1 downto 0);
		variable	v_corner	:	CornerArray;
		-- cacah kesalahan dan nomor uji.
		variable	v_errors	:	integer := 0;
		variable	v_test		:	integer := 0;

		-- prosedur satu uji: terapkan masukan, tunggu, bandingkan dengan jumlah acuan.
		procedure check (a_in : in unsigned; b_in : in unsigned; cin_in : in std_logic) is
		begin
			v_test := v_test + 1;
			v_a <= std_logic_vector(a_in);
			v_b <= std_logic_vector(b_in);
			v_cin <= cin_in;
			wait for 10 ns;
			-- hitung jumlah acuan selebar W + 1 bit agar carry tidak hilang.
			v_sum := resize(a_in, W + 1) + resize(b_in, W + 1);
			-- jika Cin = 1, tambahkan 1 ke jumlah acuan.
			if (cin_in = '1') then
				v_sum := v_sum + 1;
			end if;
			-- bandingkan S dengan W bit bawah jumlah acuan.
			if (unsigned(v_s) /= v_sum (W - 1 downto 0)) then
				report "FAIL adder S test " & integer'image(v_test) severity error;
				v_errors := v_errors + 1;
			end if;
			-- bandingkan Cout dengan bit ke-W jumlah acuan.
			if (v_cout /= v_sum (W)) then
				report "FAIL adder Cout test " & integer'image(v_test) severity error;
				v_errors := v_errors + 1;
			end if;
		end procedure;
	begin
		-- siapkan nilai pojok: 0, -1 (semua 1), positif maksimum, negatif minimum.
		v_corner(0) := (others => '0');
		v_corner(1) := (others => '1');
		v_corner(2) := (others => '1');
		v_corner(2)(W - 1) := '0';
		v_corner(3) := (others => '0');
		v_corner(3)(W - 1) := '1';

		-- uji semua pasangan nilai pojok dengan Cin = 0 dan Cin = 1.
		for i in 0 to 3 loop
			-- pasangkan nilai pojok i dengan tiap nilai pojok j.
			for j in 0 to 3 loop
				check(v_corner(i), v_corner(j), '0');
				check(v_corner(i), v_corner(j), '1');
			end loop;
		end loop;

		-- uji 200 pasang acak, dibangun bit demi bit agar sah untuk semua W.
		for n in 1 to 200 loop
			-- bangun A acak.
			for k in 0 to W - 1 loop
				uniform(v_seed1, v_seed2, v_rand);
				-- jika bilangan acak di atas 0,5, bit A bernilai 1.
				if (v_rand > 0.5) then
					v_val_a(k) := '1';
				-- jika tidak, bit A bernilai 0.
				else
					v_val_a(k) := '0';
				end if;
			end loop;
			-- bangun B acak.
			for k in 0 to W - 1 loop
				uniform(v_seed1, v_seed2, v_rand);
				-- jika bilangan acak di atas 0,5, bit B bernilai 1.
				if (v_rand > 0.5) then
					v_val_b(k) := '1';
				-- jika tidak, bit B bernilai 0.
				else
					v_val_b(k) := '0';
				end if;
			end loop;
			-- pilih Cin acak.
			uniform(v_seed1, v_seed2, v_rand);
			-- jika bilangan acak di atas 0,5, Cin bernilai 1.
			if (v_rand > 0.5) then
				v_val_cin := '1';
			-- jika tidak, Cin bernilai 0.
			else
				v_val_cin := '0';
			end if;
			check(v_val_a, v_val_b, v_val_cin);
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
