-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Define entity
entity counterNbit_tb is
	generic	(
				W		:				positive := 5						-- lebar penghitung dalam bit
				);
end counterNbit_tb;

-- Define architecture
architecture sim of counterNbit_tb is
	-- sinyal penggerak masukan counterNbit.
	signal	v_en	:	std_logic := '0';
	signal	v_res	:	std_logic := '0';
	signal	v_clk	:	std_logic := '0';
	-- luaran counterNbit.
	signal	v_count	:	std_logic_vector (W - 1 downto 0);
	-- penanda simulasi selesai, menghentikan clock.
	signal	v_done	:	boolean := false;
begin
	-- counterNbit yang diuji.
	u_dut : entity work.counterNbit
		generic map (W => W)
		port map (En => v_en, Res => v_res, Clk => v_clk, Count => v_count);

	-- clock 20 ns, berhenti saat v_done.
	p_clk : process
	begin
		-- selama simulasi berjalan, bangkitkan clock.
		if (v_done = false) then
			v_clk <= '0';
			wait for 10 ns;
			v_clk <= '1';
			wait for 10 ns;
		else
			wait;
		end if;
	end process;

	-- urutan pengujian C1 sampai C6.
	p_stim : process
		variable	v_errors	:	integer := 0;
		variable	v_max		:	unsigned (W - 1 downto 0) := (others => '1');

		-- catat sebuah kegagalan beserta namanya.
		procedure check (cond : in boolean; msg : in string) is
		begin
			-- kondisi salah: cetak FAIL dan tambah penghitung galat.
			if (cond = false) then
				report "FAIL " & msg severity error;
				v_errors := v_errors + 1;
			end if;
		end procedure;

		-- tunggu n sisi naik clock lalu beri 2 ns agar luaran stabil.
		procedure wait_clks (n : in integer) is
		begin
			-- ulangi sebanyak n sisi naik clock.
			for i in 1 to n loop
				wait until rising_edge(v_clk);
			end loop;
			wait for 2 ns;
		end procedure;
	begin
		-- C1: reset sinkron membuat Count = 0.
		v_res <= '1';
		wait_clks(2);
		check(unsigned(v_count) = 0, "C1: Count bukan 0 setelah reset");
		v_res <= '0';

		-- C2: En = 0 menahan nilai.
		wait_clks(3);
		check(unsigned(v_count) = 0, "C2: Count berubah saat En = 0");

		-- C3: En = 1 menambah 1 tiap clock (5 clock -> 5).
		v_en <= '1';
		wait_clks(5);
		check(unsigned(v_count) = 5, "C3: Count bukan 5 setelah 5 clock");

		-- C4: En kembali 0 menahan nilai 5.
		v_en <= '0';
		wait_clks(4);
		check(unsigned(v_count) = 5, "C4: Count tidak ditahan");

		-- C5: reset menang atas En, lalu hitung ulang dari 0.
		v_en <= '1';
		v_res <= '1';
		wait_clks(2);
		check(unsigned(v_count) = 0, "C5: reset tidak menang atas En");
		v_res <= '0';
		wait_clks(3);
		check(unsigned(v_count) = 3, "C5: tidak menghitung ulang dari 0");

		-- C6: uji berputar (wraparound) ke 0 untuk W <= 16, atau hitung lebih jauh untuk W > 16.
		v_en <= '0';
		v_res <= '1';
		wait_clks(1);
		check(unsigned(v_count) = 0, "C6: Count bukan 0 sebelum uji lanjut");
		v_res <= '0';
		v_en <= '1';
		-- jika lebar <= 16 bit, jalankan penuh 2^W siklus untuk menguji wraparound.
		if (W <= 16) then
			-- hitung hingga nilai maksimum (2^W - 1).
			for i in 1 to to_integer(resize(v_max, 31)) loop
				wait until rising_edge(v_clk);
			end loop;
			wait for 2 ns;
			check(unsigned(v_count) = v_max, "C6: Count belum mencapai nilai maksimum");
			wait_clks(1);
			check(unsigned(v_count) = 0, "C6: Count tidak berputar ke 0");
		else
			-- untuk lebar > 16 bit, uji 100 siklus naik lalu reset kembali ke 0.
			wait_clks(100);
			check(unsigned(v_count) = 100, "C6: Count bukan 100 setelah 100 clock");
			v_res <= '1';
			wait_clks(1);
			check(unsigned(v_count) = 0, "C6: Count bukan 0 setelah reset akhir");
		end if;

		-- ringkasan: PASS hanya bila tidak ada galat.
		if (v_errors = 0) then
			report "PASS";
		else
			report "FAIL " & integer'image(v_errors) & " errors" severity failure;
		end if;
		v_done <= true;
		wait;
	end process;
end sim;
