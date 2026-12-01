-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.uartConst.all;

-- Define entity
entity cordic16bit_tb is
end cordic16bit_tb;

-- Define architecture
architecture sim of cordic16bit_tb is
	-- komponen yang diuji (top level).
	component cordic16bit is
		port	(
					Rx		:		in		std_logic;
					Tx		:		out		std_logic;
					Clk		:		in		std_logic;
					Res		:		in		std_logic;
					LedOk	:		out		std_logic;
					LedDone	:		out		std_logic;
					LedBad	:		out		std_logic;
					LedCrrp	:		out		std_logic
					);
	end component;

	-- tipe urutan byte satu frame (permintaan atau balasan).
	type t_frame is array (0 to 7) of std_logic_vector (7 downto 0);
	-- tempat byte balasan yang ditangkap dari saluran Tx.
	type t_buf is array (0 to 63) of std_logic_vector (7 downto 0);
	-- waktu sisi turun start bit tiap byte yang ditangkap.
	type t_times is array (0 to 63) of time;

	-- waktu satu bit UART dan satu periode clock (50 MHz).
	constant T_CLK	:	time := 20 ns;
	constant T_BIT	:	time := CLKS_PER_BIT * T_CLK;
	-- T2 (Start sampai Done) = 1 clock load + 16 iterasi.
	constant T2_EXPECT	:	integer := 17;
	-- toleransi T1 terhadap ukuran testbench (clock): sinkronisasi Rx 2 FF dan pencuplikan di top level.
	constant T1_TOL	:	integer := 6;

	-- sinyal penggerak masukan top level (Res = KEY0, aktif rendah, awalnya dilepas).
	signal v_res		:	std_logic := '1';
	signal v_clk		:	std_logic := '0';
	signal v_rx			:	std_logic := '1';
	-- sinyal keluaran top level.
	signal v_tx			:	std_logic;
	signal v_led_ok		:	std_logic;
	signal v_led_done	:	std_logic;
	signal v_led_bad	:	std_logic;
	signal v_led_crrp	:	std_logic;
	-- byte balasan yang sudah ditangkap dan jumlahnya.
	signal v_buf		:	t_buf := (others => (others => '0'));
	signal v_cnt		:	integer := 0;
	signal v_fall_t		:	t_times := (others => 0 ns);
	-- penanda simulasi selesai, menghentikan clock.
	signal v_done		:	boolean := false;
begin
	-- hubungkan top level ke sinyal testbench.
	u_dut	:	cordic16bit port map (
		Rx		=>	v_rx,
		Tx		=>	v_tx,
		Clk		=>	v_clk,
		Res		=>	v_res,
		LedOk	=>	v_led_ok,
		LedDone	=>	v_led_done,
		LedBad	=>	v_led_bad,
		LedCrrp	=>	v_led_crrp
	);

	-- clock 20 ns (50 MHz), berhenti saat v_done.
	p_clk	:	process
	begin
		-- selama simulasi berjalan, bangkitkan clock.
		if (v_done = false) then
			v_clk <= '0';
			wait for T_CLK / 2;
			v_clk <= '1';
			wait for T_CLK / 2;
		else
			wait;
		end if;
	end process;

	-- penangkap Tx: tiap start bit, ambil 8 bit data di tengah bit, simpan ke v_buf.
	p_capture	:	process
		variable v_byte	:	std_logic_vector (7 downto 0);
	begin
		-- tunggu start bit (sisi turun saluran Tx).
		wait until falling_edge(v_tx);
		-- catat waktu start bit byte ini.
		v_fall_t(v_cnt mod 64) <= now;
		-- pindah ke tengah bit data pertama.
		wait for T_BIT + T_BIT / 2;
		-- ambil 8 bit data, bit terendah dulu.
		for i in 0 to 7 loop
			v_byte(i) := v_tx;
			wait for T_BIT;
		end loop;
		-- simpan byte dan naikkan penghitung (v_buf diisi sebelum v_cnt berubah).
		v_buf(v_cnt mod 64) <= v_byte;
		v_cnt <= v_cnt + 1;
		-- stop bit harus '1' (sedang di tengah stop bit).
		assert (v_tx = '1') report "FAIL stop bit Tx bukan 1" severity error;
	end process;

	-- urutan pengujian T1 sampai T5.
	p_stim	:	process
		variable v_errors	:	integer := 0;
		variable v_n0		:	integer;
		-- waktu start bit byte pertama frame permintaan terakhir.
		variable v_req0		:	time;

		-- catat sebuah kegagalan beserta namanya.
		procedure check (cond : in boolean; msg : in string) is
		begin
			-- kondisi salah: cetak FAIL dan tambah penghitung galat.
			if (cond = false) then
				report "FAIL " & msg severity error;
				v_errors := v_errors + 1;
			end if;
		end procedure;

		-- kirim satu byte 8N1 ke Rx: start, 8 bit data (LSB dulu), stop.
		procedure send_byte (b : in std_logic_vector (7 downto 0)) is
		begin
			-- start bit.
			v_rx <= '0';
			wait for T_BIT;
			-- 8 bit data.
			for i in 0 to 7 loop
				v_rx <= b(i);
				wait for T_BIT;
			end loop;
			-- stop bit.
			v_rx <= '1';
			wait for T_BIT;
		end procedure;

		-- kirim satu frame permintaan 8 byte.
		procedure send_frame (f : in t_frame) is
		begin
			v_req0 := now;
			for i in 0 to 7 loop
				send_byte(f(i));
			end loop;
		end procedure;

		-- tunggu balasan 8 byte sejak v_n0, lalu bandingkan dengan frame yang diharapkan.
		procedure expect (name : in string; f : in t_frame; timed : in boolean) is
			variable v_t1		:	integer;
			variable v_t2		:	integer;
			variable v_xor		:	std_logic_vector (7 downto 0);
			variable v_ref		:	integer;
		begin
			-- tunggu sampai 8 byte baru masuk (batas 3 ms).
			wait until v_cnt = v_n0 + 8 for 3 ms;
			check(v_cnt = v_n0 + 8, name & ": jumlah byte balasan salah");
			-- bandingkan tiap byte.
			for i in 0 to 7 loop
				check(v_buf((v_n0 + i) mod 64) = f(i), name & ": byte balasan salah");
			end loop;
			-- balasan OK diikuti frame waktu 10 byte, balasan rusak tidak.
			if (timed = true) then
				-- tunggu 10 byte frame waktu (batas 3 ms).
				wait until v_cnt = v_n0 + 18 for 3 ms;
				check(v_cnt = v_n0 + 18, name & ": jumlah byte frame waktu salah");
				-- header dan checksum (XOR byte 0..8) frame waktu.
				check(v_buf((v_n0 + 8) mod 64) = x"B1", name & ": header frame waktu salah");
				v_xor := (others => '0');
				for i in 8 to 16 loop
					v_xor := v_xor xor v_buf((v_n0 + i) mod 64);
				end loop;
				check(v_buf((v_n0 + 17) mod 64) = v_xor, name & ": checksum frame waktu salah");
				-- T1 dan T2 (4 byte, byte tinggi dulu).
				v_t1 := 256 * to_integer(unsigned(v_buf((v_n0 + 11) mod 64))) + to_integer(unsigned(v_buf((v_n0 + 12) mod 64)));
				v_t2 := 256 * to_integer(unsigned(v_buf((v_n0 + 15) mod 64))) + to_integer(unsigned(v_buf((v_n0 + 16) mod 64)));
				check(v_buf((v_n0 + 9) mod 64) = x"00" and v_buf((v_n0 + 10) mod 64) = x"00", name & ": T1 lebih dari 16 bit");
				check(v_buf((v_n0 + 13) mod 64) = x"00" and v_buf((v_n0 + 14) mod 64) = x"00", name & ": T2 lebih dari 16 bit");
				report name & ": T1 = " & integer'image(v_t1) & " clock, T2 = " & integer'image(v_t2) & " clock" severity note;
				check(v_t2 = T2_EXPECT, name & ": T2 bukan 17 clock");
				-- T1 acuan: dari start bit byte pertama permintaan sampai akhir bit data byte 6 balasan
				-- (start bit + 8 bit data = 9 bit setelah sisi turun start bit byte 6), diukur testbench.
				v_ref := (v_fall_t((v_n0 + 6) mod 64) + 9 * T_BIT - v_req0) / T_CLK;
				report name & ": T1 acuan testbench = " & integer'image(v_ref) & " clock" severity note;
				check(abs(v_t1 - v_ref) <= T1_TOL, name & ": T1 menyimpang dari ukuran testbench");
			end if;
			-- diam 20 bit: tidak boleh ada byte tambahan.
			wait for 20 * T_BIT;
			if (timed = true) then
				check(v_cnt = v_n0 + 18, name & ": ada byte tambahan setelah frame waktu");
			else
				check(v_cnt = v_n0 + 8, name & ": ada byte balasan tambahan");
			end if;
		end procedure;

		-- periksa keadaan LED status (LedCrrp harus selalu 0 karena tidak ada byte rusak).
		procedure check_led (name : in string; ok : in std_logic; done : in std_logic; bad : in std_logic) is
		begin
			check(v_led_ok = ok, name & ": LedOk salah");
			check(v_led_done = done, name & ": LedDone salah");
			check(v_led_bad = bad, name & ": LedBad salah");
			check(v_led_crrp = '0', name & ": LedCrrp menyala");
		end procedure;

		-- frame uji, dihitung dari model Python bit-exact (16 iterasi, jadwal LUT).
		-- T1: rotasi x = 0x4D48, y = 0, z = 0x2000 -> cosh/sinh 0,5.
		constant REQ1 : t_frame := (x"A0", x"4D", x"48", x"00", x"00", x"20", x"00", x"85");
		constant REP1 : t_frame := (x"B0", x"48", x"2C", x"21", x"5B", x"FF", x"FF", x"AE");
		-- T2: vektor x = 0x4000, y = 0xE000, z = 0 -> x = 0x2DE4, y = 0, z = 0xDCDD.
		constant REQ2 : t_frame := (x"A1", x"40", x"00", x"E0", x"00", x"00", x"00", x"01");
		constant REP2 : t_frame := (x"B0", x"2D", x"E4", x"00", x"00", x"DC", x"DD", x"78");
		-- T3: permintaan T1 dengan checksum salah -> balasan HDR_BAD, data nol.
		constant REQ3 : t_frame := (x"A0", x"4D", x"48", x"00", x"00", x"20", x"00", x"86");
		constant REP3 : t_frame := (x"BE", x"00", x"00", x"00", x"00", x"00", x"00", x"BE");
		-- T4: rotasi x = 0x4D48, y = 0, z = 0xE000 -> cosh 0,5 dan -sinh 0,5.
		constant REQ4 : t_frame := (x"A0", x"4D", x"48", x"00", x"00", x"E0", x"00", x"45");
		constant REP4 : t_frame := (x"B0", x"48", x"2A", x"DE", x"A7", x"FF", x"FF", x"AB");
	begin
		-- tekan KEY0 selama 5 clock (aktif rendah), lalu lepas.
		v_res <= '0';
		wait for 5 * T_CLK;
		v_res <= '1';
		wait for 20 * T_CLK;
		-- saluran Tx diam harus '1' setelah reset.
		check(v_tx = '1', "reset: Tx tidak diam di 1");

		-- T1: permintaan rotasi valid.
		v_n0 := v_cnt;
		send_frame(REQ1);
		expect("T1", REP1, true);
		check_led("T1", '1', '1', '0');

		-- T2: permintaan vektor valid.
		v_n0 := v_cnt;
		send_frame(REQ2);
		expect("T2", REP2, true);
		check_led("T2", '1', '0', '0');

		-- T3: checksum permintaan salah, balasan HDR_BAD.
		v_n0 := v_cnt;
		send_frame(REQ3);
		expect("T3", REP3, false);
		check_led("T3", '0', '0', '1');

		-- T4: permintaan valid setelah frame rusak, core pulih.
		v_n0 := v_cnt;
		send_frame(REQ4);
		expect("T4", REP4, true);
		check_led("T4", '1', '1', '0');

		-- T5: KEY0 ditekan di tengah frame (3 byte masuk), lalu frame vektor utuh.
		v_n0 := v_cnt;
		send_byte(REQ1(0));
		send_byte(REQ1(1));
		send_byte(REQ1(2));
		v_res <= '0';
		wait for 5 * T_CLK;
		v_res <= '1';
		wait for 20 * T_CLK;
		send_frame(REQ2);
		expect("T5", REP2, true);
		-- reset di tengah T5 menghapus LedDone ke 0, Done berikutnya membaliknya jadi 1.
		check_led("T5", '1', '1', '0');

		-- ringkasan: PASS hanya bila tidak ada galat.
		if (v_errors = 0) then
			report "PASS cordic16bit_tb" severity note;
		else
			report "FAIL cordic16bit_tb: " & integer'image(v_errors) & " galat" severity error;
		end if;
		v_done <= true;
		wait;
	end process;
end sim;
