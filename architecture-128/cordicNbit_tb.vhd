-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;
library std;
use std.textio.all;
use work.uartConst.all;
use work.frameConst.all;

-- Define entity
entity cordicNbit_tb is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit (16 sampai 128, kelipatan 8)
				);
end cordicNbit_tb;

-- Define architecture
architecture sim of cordicNbit_tb is
	-- komponen yang diuji (top level generik).
	component cordicNbit is
		generic	(
					W		:				positive := 16						-- lebar kata dalam bit
					);
		port	(
					Rx		:		in		std_logic;							-- saluran serial masuk dari laptop
					Tx		:		out		std_logic;							-- saluran serial keluar ke laptop
					Clk		:		in		std_logic;							-- sinyal clock
					Res		:		in		std_logic;							-- tombol reset KEY0 DE1 (aktif rendah)
					LedOk	:		out		std_logic;							-- LEDG[0]: balasan terakhir OK
					LedDone	:		out		std_logic;							-- LEDG[1]: berganti tiap Done
					LedBad	:		out		std_logic;							-- LEDR[0]: permintaan terakhir rusak
					LedCrrp	:		out		std_logic							-- LEDR[9]: byte UART rusak pernah diterima
					);
	end component;

	-- jumlah byte per kata data dan panjang frame (header + 3 kata + checksum).
	constant W_BYTES	:	integer := W / 8;
	constant FRAME_LEN	:	integer := 3 * W_BYTES + 2;
	constant Z_LAST_IDX	:	integer := 3 * W_BYTES;
	-- tipe urutan byte satu frame permintaan atau balasan.
	type t_frame is array (0 to FRAME_LEN - 1) of std_logic_vector (7 downto 0);
	-- tempat byte balasan yang ditangkap dari saluran Tx.
	type t_buf is array (0 to 127) of std_logic_vector (7 downto 0);
	-- waktu sisi turun start bit tiap byte yang ditangkap.
	type t_times is array (0 to 127) of time;

	-- waktu satu bit UART dan satu periode clock (50 MHz).
	constant T_CLK		:	time := 20 ns;
	constant T_BIT		:	time := CLKS_PER_BIT * T_CLK;
	-- T2 (Start sampai Done) = 1 clock load + 8 * W clock iterasi (8 siklus per iterasi).
	constant T2_EXPECT	:	integer := 8 * W + 1;
	-- toleransi T1 terhadap ukuran testbench (clock): sinkronisasi Rx 2 FF dan pencuplikan di top level.
	constant T1_TOL		:	integer := 6;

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
	-- hubungkan top level generik ke sinyal testbench.
	u_dut	:	cordicNbit
		generic map (W => W)
		port map (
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
		v_fall_t(v_cnt mod 128) <= now;
		-- pindah ke tengah bit data pertama.
		wait for T_BIT + T_BIT / 2;
		-- ambil 8 bit data, bit terendah dulu.
		for i in 0 to 7 loop
			v_byte(i) := v_tx;
			wait for T_BIT;
		end loop;
		-- simpan byte dan naikkan penghitung.
		v_buf(v_cnt mod 128) <= v_byte;
		v_cnt <= v_cnt + 1;
		-- stop bit harus '1' (sedang di tengah stop bit).
		assert (v_tx = '1') report "FAIL stop bit Tx bukan 1" severity error;
	end process;

	-- urutan pengujian T1 sampai T5 menggunakan vektor golden_W<W>.txt.
	p_stim	:	process
		file f_golden		:	text;
		variable v_line		:	line;
		variable v_c		:	character;
		variable v_mode_i	:	integer;
		variable v_step		:	integer;
		variable v_gx		:	std_logic_vector (W - 1 downto 0);
		variable v_gy		:	std_logic_vector (W - 1 downto 0);
		variable v_gz		:	std_logic_vector (W - 1 downto 0);
		variable v_x0		:	std_logic_vector (W - 1 downto 0);
		variable v_y0		:	std_logic_vector (W - 1 downto 0);
		variable v_z0		:	std_logic_vector (W - 1 downto 0);
		variable v_xn		:	std_logic_vector (W - 1 downto 0);
		variable v_yn		:	std_logic_vector (W - 1 downto 0);
		variable v_zn		:	std_logic_vector (W - 1 downto 0);
		variable v_rot_cnt	:	integer := 0;
		variable v_vec_cnt	:	integer := 0;
		variable v_errors	:	integer := 0;
		variable v_n0		:	integer;
		-- waktu start bit byte pertama frame permintaan terakhir.
		variable v_req0		:	time;
		-- frame permintaan dan balasan uji.
		variable v_req1		:	t_frame;
		variable v_rep1		:	t_frame;
		variable v_req2		:	t_frame;
		variable v_rep2		:	t_frame;
		variable v_req3		:	t_frame;
		variable v_rep3		:	t_frame;
		variable v_req4		:	t_frame;
		variable v_rep4		:	t_frame;

		-- bangun satu frame big-endian beserta checksum XOR dari header dan 3 kata W bit.
		function build_frame (
			hdr	:	std_logic_vector (7 downto 0);
			wx	:	std_logic_vector (W - 1 downto 0);
			wy	:	std_logic_vector (W - 1 downto 0);
			wz	:	std_logic_vector (W - 1 downto 0)
		) return t_frame is
			variable v_f	:	t_frame;
			variable v_xor	:	std_logic_vector (7 downto 0);
			variable v_bx	:	std_logic_vector (7 downto 0);
			variable v_by	:	std_logic_vector (7 downto 0);
			variable v_bz	:	std_logic_vector (7 downto 0);
		begin
			v_f(0) := hdr;
			v_xor := hdr;
			-- pecah setiap kata menjadi W_BYTES byte dari tinggi ke rendah.
			for i in 0 to W_BYTES - 1 loop
				v_bx := wx(W - 1 - 8 * i downto W - 8 - 8 * i);
				v_by := wy(W - 1 - 8 * i downto W - 8 - 8 * i);
				v_bz := wz(W - 1 - 8 * i downto W - 8 - 8 * i);
				v_f(1 + i) := v_bx;
				v_f(1 + W_BYTES + i) := v_by;
				v_f(1 + 2 * W_BYTES + i) := v_bz;
				v_xor := v_xor xor v_bx xor v_by xor v_bz;
			end loop;
			v_f(FRAME_LEN - 1) := v_xor;
			return v_f;
		end function;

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

		-- kirim satu frame permintaan FRAME_LEN byte.
		procedure send_frame (f : in t_frame) is
		begin
			v_req0 := now;
			for i in 0 to FRAME_LEN - 1 loop
				send_byte(f(i));
			end loop;
		end procedure;

		-- tunggu balasan FRAME_LEN byte sejak v_n0, lalu bandingkan dengan frame yang diharapkan.
		procedure expect (name : in string; f : in t_frame; timed : in boolean) is
			variable v_t1		:	integer;
			variable v_t2		:	integer;
			variable v_xor		:	std_logic_vector (7 downto 0);
			variable v_ref		:	integer;
		begin
			-- tunggu sampai FRAME_LEN byte baru masuk (batas 5 ms).
			wait until v_cnt = v_n0 + FRAME_LEN for 5 ms;
			check(v_cnt = v_n0 + FRAME_LEN, name & ": jumlah byte balasan salah");
			-- bandingkan tiap byte balasan.
			for i in 0 to FRAME_LEN - 1 loop
				check(v_buf((v_n0 + i) mod 128) = f(i), name & ": byte balasan " & integer'image(i) & " salah");
			end loop;
			-- balasan OK diikuti frame waktu 10 byte, balasan rusak tidak.
			if (timed = true) then
				-- tunggu 10 byte frame waktu (batas 5 ms).
				wait until v_cnt = v_n0 + FRAME_LEN + 10 for 5 ms;
				check(v_cnt = v_n0 + FRAME_LEN + 10, name & ": jumlah byte frame waktu salah");
				-- header dan checksum (XOR byte 0..8) frame waktu.
				check(v_buf((v_n0 + FRAME_LEN) mod 128) = HDR_TIME, name & ": header frame waktu salah");
				v_xor := (others => '0');
				for i in FRAME_LEN to FRAME_LEN + 8 loop
					v_xor := v_xor xor v_buf((v_n0 + i) mod 128);
				end loop;
				check(v_buf((v_n0 + FRAME_LEN + 9) mod 128) = v_xor, name & ": checksum frame waktu salah");
				-- T1 (maks 24 bit pada simulasi) dan T2 (maks 16 bit), byte tinggi dulu.
				check(v_buf((v_n0 + FRAME_LEN + 1) mod 128) = x"00", name & ": T1 lebih dari 24 bit");
				v_t1 := 65536 * to_integer(unsigned(v_buf((v_n0 + FRAME_LEN + 2) mod 128)))
						+ 256 * to_integer(unsigned(v_buf((v_n0 + FRAME_LEN + 3) mod 128)))
						+ to_integer(unsigned(v_buf((v_n0 + FRAME_LEN + 4) mod 128)));
				check(v_buf((v_n0 + FRAME_LEN + 5) mod 128) = x"00"
						and v_buf((v_n0 + FRAME_LEN + 6) mod 128) = x"00", name & ": T2 lebih dari 16 bit");
				v_t2 := 256 * to_integer(unsigned(v_buf((v_n0 + FRAME_LEN + 7) mod 128)))
						+ to_integer(unsigned(v_buf((v_n0 + FRAME_LEN + 8) mod 128)));
				report name & ": T1 = " & integer'image(v_t1) & " clock, T2 = " & integer'image(v_t2) & " clock" severity note;
				check(v_t2 = T2_EXPECT, name & ": T2 tidak sama dengan 8*W+1");
				-- T1 acuan: dari start bit byte pertama permintaan sampai akhir bit data byte Z_LAST_IDX balasan.
				v_ref := (v_fall_t((v_n0 + Z_LAST_IDX) mod 128) + 9 * T_BIT - v_req0) / T_CLK;
				report name & ": T1 acuan testbench = " & integer'image(v_ref) & " clock" severity note;
				check(abs(v_t1 - v_ref) <= T1_TOL, name & ": T1 menyimpang dari ukuran testbench");
			end if;
			-- diam 20 bit: tidak boleh ada byte tambahan.
			wait for 20 * T_BIT;
			if (timed = true) then
				check(v_cnt = v_n0 + FRAME_LEN + 10, name & ": ada byte tambahan setelah frame waktu");
			else
				check(v_cnt = v_n0 + FRAME_LEN, name & ": ada byte balasan tambahan");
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
	begin
		-- baca 2 kasus rotasi dan 1 kasus vektor dari golden_W<W>.txt.
		file_open(f_golden, "golden_W" & integer'image(W) & ".txt", read_mode);
		while not endfile(f_golden) loop
			readline(f_golden, v_line);
			next when (v_line'length = 0);
			read(v_line, v_c);
			-- proses hanya baris awal kasus ('C').
			if (v_c = 'C') then
				read(v_line, v_mode_i);
				-- baca langkah 0 (nilai awal).
				readline(f_golden, v_line);
				read(v_line, v_step);
				hread(v_line, v_x0);
				hread(v_line, v_y0);
				hread(v_line, v_z0);
				-- lewati langkah 1..W-1 dan simpan langkah W (nilai akhir).
				for k in 1 to W loop
					readline(f_golden, v_line);
					read(v_line, v_step);
					hread(v_line, v_gx);
					hread(v_line, v_gy);
					hread(v_line, v_gz);
				end loop;
				v_xn := v_gx;
				v_yn := v_gy;
				v_zn := v_gz;
				-- simpan kasus rotasi 1, rotasi 2, dan vektor 1.
				if (v_mode_i = 0) then
					v_rot_cnt := v_rot_cnt + 1;
					if (v_rot_cnt = 1) then
						v_req1 := build_frame(HDR_ROTATION, v_x0, v_y0, v_z0);
						v_rep1 := build_frame(HDR_OK, v_xn, v_yn, v_zn);
					elsif (v_rot_cnt = 2) then
						v_req4 := build_frame(HDR_ROTATION, v_x0, v_y0, v_z0);
						v_rep4 := build_frame(HDR_OK, v_xn, v_yn, v_zn);
					end if;
				else
					v_vec_cnt := v_vec_cnt + 1;
					if (v_vec_cnt = 1) then
						v_req2 := build_frame(HDR_VECTORING, v_x0, v_y0, v_z0);
						v_rep2 := build_frame(HDR_OK, v_xn, v_yn, v_zn);
					end if;
				end if;
			end if;
		end loop;
		file_close(f_golden);
		check(v_rot_cnt >= 2 and v_vec_cnt >= 1, "golden tidak cukup memiliki kasus rotasi/vektor");

		-- siapkan frame T3: T1 dengan checksum dibalik bit 0 -> balasan HDR_BAD data nol.
		v_req3 := v_req1;
		v_req3(FRAME_LEN - 1) := v_req1(FRAME_LEN - 1) xor x"01";
		v_rep3 := (others => (others => '0'));
		v_rep3(0) := HDR_BAD;
		v_rep3(FRAME_LEN - 1) := HDR_BAD;

		-- tekan KEY0 selama 5 clock (aktif rendah), lalu lepas.
		v_res <= '0';
		wait for 5 * T_CLK;
		v_res <= '1';
		wait for 20 * T_CLK;
		-- saluran Tx diam harus '1' setelah reset.
		check(v_tx = '1', "reset: Tx tidak diam di 1");

		-- T1: permintaan rotasi valid.
		v_n0 := v_cnt;
		send_frame(v_req1);
		expect("T1", v_rep1, true);
		check_led("T1", '1', '1', '0');

		-- T2: permintaan vektor valid.
		v_n0 := v_cnt;
		send_frame(v_req2);
		expect("T2", v_rep2, true);
		check_led("T2", '1', '0', '0');

		-- T3: checksum permintaan salah, balasan HDR_BAD tanpa frame waktu.
		v_n0 := v_cnt;
		send_frame(v_req3);
		expect("T3", v_rep3, false);
		check_led("T3", '0', '0', '1');

		-- T4: permintaan valid setelah frame rusak, core pulih.
		v_n0 := v_cnt;
		send_frame(v_req4);
		expect("T4", v_rep4, true);
		check_led("T4", '1', '1', '0');

		-- T5: KEY0 ditekan di tengah frame (3 byte masuk), lalu frame vektor utuh.
		v_n0 := v_cnt;
		send_byte(v_req1(0));
		send_byte(v_req1(1));
		send_byte(v_req1(2));
		v_res <= '0';
		wait for 5 * T_CLK;
		v_res <= '1';
		wait for 20 * T_CLK;
		send_frame(v_req2);
		expect("T5", v_rep2, true);
		-- reset di tengah T5 menghapus LedDone ke 0, Done berikutnya membaliknya jadi 1.
		check_led("T5", '1', '1', '0');

		-- ringkasan: PASS hanya bila tidak ada galat.
		if (v_errors = 0) then
			report "PASS cordicNbit_tb" severity note;
		else
			report "FAIL cordicNbit_tb: " & integer'image(v_errors) & " galat" severity error;
		end if;
		v_done <= true;
		wait;
	end process;
end sim;
