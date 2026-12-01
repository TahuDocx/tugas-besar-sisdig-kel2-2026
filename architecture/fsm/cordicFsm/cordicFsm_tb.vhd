-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Define entity
entity cordicFsm_tb is
end cordicFsm_tb;

-- Define architecture
architecture sim of cordicFsm_tb is
	-- komponen yang diuji.
	component cordicFsm is
		port	(
					Start	:		in		std_logic;
					K			:		in		std_logic_vector (3 downto 0);
					Res		:		in		std_logic;
					Clk		:		in		std_logic;
					Load	:		out		std_logic;
					En		:		out		std_logic;
					KClr	:		out		std_logic;
					KInc	:		out		std_logic;
					Done	:		out		std_logic
					);
	end component;

	-- komponen penghitung k, seperti pada rangkaian puncak.
	component counter4bit is
		port	(
					En		:		in		std_logic;
					Res		:		in		std_logic;
					Clk		:		in		std_logic;
					Count	:		out		std_logic_vector (3 downto 0)
					);
	end component;

	-- sinyal penggerak masukan cordicFsm.
	signal v_start	:	std_logic := '0';
	signal v_res		:	std_logic := '0';
	signal v_clk		:	std_logic := '0';
	-- sinyal keluaran cordicFsm.
	signal v_load		:	std_logic;
	signal v_en			:	std_logic;
	signal v_kclr		:	std_logic;
	signal v_kinc		:	std_logic;
	signal v_done		:	std_logic;
	-- nilai k dari penghitung dan reset penghitung (KClr atau Res).
	signal v_k			:	std_logic_vector (3 downto 0);
	signal v_k_res	:	std_logic;
	-- penanda simulasi selesai, menghentikan clock.
	signal v_stop		:	boolean := false;
begin
	-- hubungkan cordicFsm ke sinyal testbench.
	u_dut	:	cordicFsm port map (
		Start	=>	v_start,
		K			=>	v_k,
		Res		=>	v_res,
		Clk		=>	v_clk,
		Load	=>	v_load,
		En		=>	v_en,
		KClr	=>	v_kclr,
		KInc	=>	v_kinc,
		Done	=>	v_done
	);

	-- reset penghitung k: KClr atau Res.
	v_k_res <= v_kclr or v_res;

	-- penghitung k, enable dari KInc.
	u_cnt	:	counter4bit port map (
		En		=>	v_kinc,
		Res		=>	v_k_res,
		Clk		=>	v_clk,
		Count	=>	v_k
	);

	-- clock 20 ns (50 MHz), berhenti saat v_stop.
	p_clk	:	process
	begin
		-- selama simulasi berjalan, bangkitkan clock.
		if (v_stop = false) then
			v_clk <= '0';
			wait for 10 ns;
			v_clk <= '1';
			wait for 10 ns;
		else
			wait;
		end if;
	end process;

	-- urutan pengujian T1 sampai T6.
	p_stim	:	process
		variable v_errors	:	integer := 0;

		-- catat sebuah kegagalan beserta namanya dan waktunya.
		procedure check (cond : in boolean; msg : in string) is
		begin
			-- kondisi salah: cetak FAIL dan tambah penghitung galat.
			if (cond = false) then
				report "FAIL " & msg & " @ " & time'image(now) severity error;
				v_errors := v_errors + 1;
			end if;
		end procedure;

		-- satu siklus clock: ubah masukan di sisi turun (10 ns sebelum sisi naik),
		-- tunggu 5 ns, periksa keluaran (Mealy sudah stabil), lalu tunggu sisi naik.
		procedure cycle (start : in std_logic; res : in std_logic; name : in string;
								e_load : in std_logic; e_en : in std_logic; e_kclr : in std_logic;
								e_kinc : in std_logic; e_done : in std_logic;
								e_k : in integer) is
		begin
			-- tunggu sisi turun clock, lalu ubah masukan.
			wait until falling_edge(v_clk);
			v_start <= start;
			v_res <= res;
			wait for 5 ns;
			-- periksa semua keluaran dan nilai k.
			check(v_load = e_load, name & ": Load salah");
			check(v_en = e_en, name & ": En salah");
			check(v_kclr = e_kclr, name & ": KClr salah");
			check(v_kinc = e_kinc, name & ": KInc salah");
			check(v_done = e_done, name & ": Done salah");
			check(v_k = std_logic_vector(to_unsigned(e_k, 4)), name & ": K salah");
		end procedure;

		-- keadaan IDLE tanpa Start: Load = KClr = 1, lainnya 0, k = 0.
		procedure idle_cycle (name : in string) is
		begin
			cycle('0', '0', name, '1', '0', '1', '0', '0', 0);
		end procedure;

		-- satu proses penuh: Start, 16 clock ITER, satu clock DONE, kembali IDLE.
		procedure run_once (name : in string) is
		begin
			-- Start satu clock di IDLE: En = 1 (Mealy), keadaan berikutnya ITER.
			cycle('1', '0', name & " start", '1', '1', '1', '0', '0', 0);
			-- ITER tepat 16 clock, k = 0 sampai 15.
			for i in 0 to 15 loop
				cycle('0', '0', name & " iter " & integer'image(i), '0', '1', '0', '1', '0', i);
			end loop;
			-- DONE satu clock: Done = 1, En = 0, k kembali 0 (counter melingkar).
			cycle('0', '0', name & " done", '0', '0', '0', '0', '1', 0);
			-- kembali ke IDLE.
			idle_cycle(name & " idle");
		end procedure;
	begin
		-- T1: reset awal 2 clock, lalu keadaan IDLE.
		cycle('0', '1', "T1 res a", '1', '0', '1', '0', '0', 0);
		cycle('0', '1', "T1 res b", '1', '0', '1', '0', '0', 0);
		idle_cycle("T1 idle");
		idle_cycle("T1 idle 2");

		-- T2 sampai T4: satu proses penuh.
		run_once("T2-4");

		-- T5: Start kedua mengulang proses (counter dibersihkan KClr).
		run_once("T5");

		-- T6: Res di tengah ITER (k = 5), keadaan kembali IDLE di sisi naik berikutnya.
		cycle('1', '0', "T6 start", '1', '1', '1', '0', '0', 0);
		for i in 0 to 4 loop
			cycle('0', '0', "T6 iter " & integer'image(i), '0', '1', '0', '1', '0', i);
		end loop;
		cycle('0', '1', "T6 res", '0', '1', '0', '1', '0', 5);
		idle_cycle("T6 idle");
		idle_cycle("T6 idle 2");

		-- ringkasan: PASS hanya bila tidak ada galat.
		if (v_errors = 0) then
			report "PASS cordicFsm_tb" severity note;
		else
			report "FAIL cordicFsm_tb: " & integer'image(v_errors) & " galat" severity error;
		end if;
		v_stop <= true;
		wait;
	end process;
end sim;
