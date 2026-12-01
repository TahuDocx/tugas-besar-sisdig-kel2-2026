-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Define entity
entity counter32bit_tb is
end counter32bit_tb;

-- Define architecture
architecture sim of counter32bit_tb is
	-- sinyal penggerak masukan counter32bit.
	signal v_en		:	std_logic := '0';
	signal v_res	:	std_logic := '0';
	signal v_clk	:	std_logic := '0';
	-- luaran counter32bit.
	signal v_count	:	std_logic_vector (31 downto 0);
	-- penanda simulasi selesai, menghentikan clock.
	signal v_done	:	boolean := false;
begin
	-- counter32bit yang diuji.
	u_dut	:	entity work.counter32bit port map (
		En		=>	v_en,
		Res		=>	v_res,
		Clk		=>	v_clk,
		Count	=>	v_count
	);

	-- clock 20 ns, berhenti saat v_done.
	p_clk	:	process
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

	-- urutan pengujian C1 sampai C5.
	p_stim	:	process
		variable v_errors	:	integer := 0;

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

		-- ringkasan: PASS hanya bila tidak ada galat.
		if (v_errors = 0) then
			report "PASS counter32bit_tb" severity note;
		else
			report "FAIL counter32bit_tb: " & integer'image(v_errors) & " galat" severity error;
		end if;
		v_done <= true;
		wait;
	end process;
end sim;
