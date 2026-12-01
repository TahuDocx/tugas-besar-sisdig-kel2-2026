-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Define entity
entity cordicFsmNbit_tb is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit (4 sampai 128)
				);
end cordicFsmNbit_tb;

-- Define architecture
architecture sim of cordicFsmNbit_tb is
	-- sinyal penggerak masukan cordicFsmNbit.
	signal	v_start		:	std_logic := '0';
	signal	v_res		:	std_logic := '0';
	signal	v_clk		:	std_logic := '0';
	-- sinyal keluaran cordicFsmNbit.
	signal	v_load		:	std_logic;
	signal	v_en		:	std_logic;
	signal	v_kclr		:	std_logic;
	signal	v_kinc		:	std_logic;
	signal	v_done		:	std_logic;
	-- nilai k dari penghitung dan reset penghitung (KClr atau Res).
	signal	v_k			:	std_logic_vector (6 downto 0);
	signal	v_k_res		:	std_logic;
	-- jumlah clock per iterasi (penghitung fase 3 bit).
	constant PH			:	integer := 8;
	-- penanda simulasi selesai, menghentikan clock.
	signal	v_stop		:	boolean := false;
begin
	-- hubungkan cordicFsmNbit ke sinyal testbench.
	u_dut : entity work.cordicFsmNbit
		generic map (W => W)
		port map (
			Start	=> v_start,
			K		=> v_k,
			Res		=> v_res,
			Clk		=> v_clk,
			Load	=> v_load,
			En		=> v_en,
			KClr	=> v_kclr,
			KInc	=> v_kinc,
			Done	=> v_done
		);

	-- reset penghitung k: KClr atau Res.
	v_k_res <= v_kclr or v_res;

	-- penghitung k selebar 7 bit, enable dari KInc.
	u_cnt : entity work.counterNbit
		generic map (W => 7)
		port map (
			En		=> v_kinc,
			Res		=> v_k_res,
			Clk		=> v_clk,
			Count	=> v_k
		);

	-- clock 20 ns (50 MHz), berhenti saat v_stop.
	p_clk : process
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

	-- urutan pengujian T1 sampai T7.
	p_stim : process
		variable	v_errors	:	integer := 0;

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
		-- tunggu 5 ns, periksa keluaran (Mealy sudah stabil), lalu tunggu sisi naik berikutnya.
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
			check(v_k = std_logic_vector(to_unsigned(e_k, 7)), name & ": K salah");
		end procedure;

		-- satu iterasi k: PH - 1 clock tunggu (En = KInc = 0) lalu satu clock tangkap (En = KInc = 1).
		procedure iter_cycles (name : in string; i : in integer) is
		begin
			-- clock tunggu: fase 0 sampai PH - 2, K tetap i.
			for j in 0 to PH - 2 loop
				cycle('0', '0', name & " iter " & integer'image(i) & " wait " & integer'image(j), '0', '0', '0', '0', '0', i);
			end loop;
			-- clock tangkap: En = 1, KInc = 1, K = i sebelum sisi naik.
			cycle('0', '0', name & " iter " & integer'image(i) & " capture", '0', '1', '0', '1', '0', i);
		end procedure;

		-- keadaan IDLE tanpa Start: Load = KClr = 1, lainnya 0, k = 0.
		procedure idle_cycle (name : in string) is
		begin
			cycle('0', '0', name, '1', '0', '1', '0', '0', 0);
		end procedure;

		-- satu proses penuh: Start, W iterasi (PH clock per iterasi), DONE, lalu IDLE.
		procedure run_once (name : in string) is
		begin
			-- Start satu clock di IDLE: En = 1 (Mealy), keadaan berikutnya ITER fase 0.
			cycle('1', '0', name & " start", '1', '1', '1', '0', '0', 0);
			-- ITER tepat PH*W clock, k = 0 sampai W - 1.
			for i in 0 to W - 1 loop
				-- satu iterasi: PH clock.
				iter_cycles(name, i);
			end loop;
			-- DONE satu clock: Done = 1, En = 0, K = W mod 128.
			cycle('0', '0', name & " done", '0', '0', '0', '0', '1', W mod 128);
			-- siklus pertama IDLE: KClr = 1 membersihkan K ke 0 pada sisi naik.
			cycle('0', '0', name & " idle clear", '1', '0', '1', '0', '0', W mod 128);
			-- siklus kedua IDLE: K sudah kembali 0.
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

		-- T5: Start kedua mengulang proses (membuktikan KClr membersihkan K kembali ke 0).
		run_once("T5");

		-- T6: Start ditahan tinggi saat DONE menjaga state tetap di DONE sampai Start = '0'.
		cycle('1', '0', "T6 start", '1', '1', '1', '0', '0', 0);
		-- jalankan seluruh iterasi W langkah.
		for i in 0 to W - 1 loop
			iter_cycles("T6", i);
		end loop;
		-- tahan Start = '1' selama dua siklus di DONE.
		cycle('1', '0', "T6 done hold 1", '0', '0', '0', '0', '1', W mod 128);
		cycle('1', '0', "T6 done hold 2", '0', '0', '0', '0', '1', W mod 128);
		-- turunkan Start = '0' di DONE untuk kembali ke IDLE.
		cycle('0', '0', "T6 done release", '0', '0', '0', '0', '1', W mod 128);
		cycle('0', '0', "T6 idle clear", '1', '0', '1', '0', '0', W mod 128);
		idle_cycle("T6 idle");

		-- T7: Res sinkron di tengah ITER (k = 3) membawa state kembali ke IDLE dan membersihkan K.
		cycle('1', '0', "T7 start", '1', '1', '1', '0', '0', 0);
		-- jalankan 3 iterasi penuh (k = 0, 1, 2).
		for i in 0 to 2 loop
			iter_cycles("T7", i);
		end loop;
		-- aktifkan Res = '1' saat ITER fase 0 dengan k = 3.
		cycle('0', '1', "T7 res", '0', '0', '0', '0', '0', 3);
		idle_cycle("T7 idle 1");
		idle_cycle("T7 idle 2");

		-- ringkasan: PASS hanya bila tidak ada galat.
		if (v_errors = 0) then
			report "PASS";
		else
			report "FAIL " & integer'image(v_errors) & " errors" severity failure;
		end if;
		v_stop <= true;
		wait;
	end process;
end sim;
