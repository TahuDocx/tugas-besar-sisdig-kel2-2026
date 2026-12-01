-- Library
library ieee;
use ieee.std_logic_1164.all;
use work.frameConst.all;

-- Define entity
entity frameRxNbit_tb is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit (16 sampai 128, kelipatan 8)
				);
end frameRxNbit_tb;

-- Define architecture
architecture sim of frameRxNbit_tb is
	-- jumlah byte per kata data, panjang frame, dan indeks checksum.
	constant W_BYTES	:	integer := W / 8;
	constant FRAME_LEN	:	integer := 3 * W_BYTES + 2;
	constant LAST_IDX	:	integer := FRAME_LEN - 1;

	-- tipe urutan byte satu frame permintaan.
	type t_frame is array (0 to LAST_IDX) of std_logic_vector (7 downto 0);

	-- buat kata W-bit dari dua bagian 16-bit agar semua byte terisi untuk W = 16 sampai 128.
	function make_word (
		hi16	:	std_logic_vector (15 downto 0);
		lo16	:	std_logic_vector (15 downto 0)
	) return std_logic_vector is
		variable v_res	:	std_logic_vector (W - 1 downto 0) := (others => '0');
	begin
		v_res(W - 1 downto W - 16) := hi16;
		-- untuk W > 16, isi byte rendah dari lo16.
		if (W > 16) then
			-- ulangi pola lo16 agar semua byte rendah (sampai W = 128) berbeda dan tidak nol.
			for i in 0 to W - 17 loop
				v_res(i) := lo16(i mod 16);
			end loop;
		end if;
		return v_res;
	end function;

	-- susun frame permintaan lengkap dengan checksum XOR (ditambah bad_xor untuk uji galat).
	function make_frame (
		hdr		:	std_logic_vector (7 downto 0);
		x		:	std_logic_vector (W - 1 downto 0);
		y		:	std_logic_vector (W - 1 downto 0);
		z		:	std_logic_vector (W - 1 downto 0);
		bad_xor	:	std_logic_vector (7 downto 0)
	) return t_frame is
		variable v_f	:	t_frame := (others => (others => '0'));
		variable v_xor	:	std_logic_vector (7 downto 0);
		variable v_bx	:	std_logic_vector (7 downto 0);
		variable v_by	:	std_logic_vector (7 downto 0);
		variable v_bz	:	std_logic_vector (7 downto 0);
	begin
		v_f(0) := hdr;
		v_xor := hdr;
		-- pecah X, Y, Z per byte (byte tinggi dulu) dan hitung checksum XOR.
		for i in 0 to W_BYTES - 1 loop
			v_bx := x(W - 1 - 8 * i downto W - 8 - 8 * i);
			v_by := y(W - 1 - 8 * i downto W - 8 - 8 * i);
			v_bz := z(W - 1 - 8 * i downto W - 8 - 8 * i);
			v_f(1 + i) := v_bx;
			v_f(1 + W_BYTES + i) := v_by;
			v_f(1 + 2 * W_BYTES + i) := v_bz;
			v_xor := v_xor xor v_bx xor v_by xor v_bz;
		end loop;
		v_f(LAST_IDX) := v_xor xor bad_xor;
		return v_f;
	end function;

	-- sinyal penggerak masukan frameRxNbit.
	signal v_res		:	std_logic := '0';
	signal v_clk		:	std_logic := '0';
	signal v_rx_valid	:	std_logic := '0';
	signal v_rx_byte	:	std_logic_vector (7 downto 0) := (others => '0');
	-- sinyal keluaran frameRxNbit.
	signal v_x0			:	std_logic_vector (W - 1 downto 0);
	signal v_y0			:	std_logic_vector (W - 1 downto 0);
	signal v_z0			:	std_logic_vector (W - 1 downto 0);
	signal v_mode		:	std_logic;
	signal v_start		:	std_logic;
	signal v_bad		:	std_logic;
	signal v_active		:	std_logic;
	-- penghitung pulsa Start dan Bad (total sejak awal simulasi).
	signal v_start_cnt	:	integer := 0;
	signal v_bad_cnt	:	integer := 0;
	-- penanda simulasi selesai, menghentikan clock.
	signal v_done		:	boolean := false;
begin
	-- hubungkan frameRxNbit ke sinyal testbench.
	u_dut	:	entity work.frameRxNbit
		generic map (W => W)
		port map (
			Res		=>	v_res,
			Clk		=>	v_clk,
			RxValid	=>	v_rx_valid,
			RxByte	=>	v_rx_byte,
			X0		=>	v_x0,
			Y0		=>	v_y0,
			Z0		=>	v_z0,
			Mode	=>	v_mode,
			Start	=>	v_start,
			Bad		=>	v_bad,
			Active	=>	v_active
		);

	-- clock 20 ns (50 MHz), berhenti saat v_done.
	p_clk	:	process
	begin
		-- selama simulasi berjalan, bangkitkan clock.
		if (v_done = false) then
			v_clk <= '0';
			wait for 10 ns;
			v_clk <= '1';
			wait for 10 ns;
		-- simulasi selesai: hentikan clock.
		else
			wait;
		end if;
	end process;

	-- hitung sisi naik Clk saat Start atau Bad bernilai '1'.
	p_count	:	process (v_clk)
	begin
		-- pada sisi naik clock, tambah penghitung bila pulsa aktif.
		if (rising_edge(v_clk)) then
			-- pulsa Start aktif: tambah penghitung Start.
			if (v_start = '1') then
				v_start_cnt <= v_start_cnt + 1;
			end if;
			-- pulsa Bad aktif: tambah penghitung Bad.
			if (v_bad = '1') then
				v_bad_cnt <= v_bad_cnt + 1;
			end if;
		end if;
	end process;

	-- urutan pengujian R1 sampai R7.
	p_stim	:	process
		variable v_errors	:	integer := 0;
		variable v_start0	:	integer;
		variable v_bad0		:	integer;

		-- kirim satu byte: RxValid satu clock, lalu diam 49 clock (total 50 clock per byte).
		procedure send_byte (b : in std_logic_vector (7 downto 0)) is
		begin
			wait until rising_edge(v_clk);
			v_rx_byte <= b;
			v_rx_valid <= '1';
			wait until rising_edge(v_clk);
			v_rx_valid <= '0';
			for i in 1 to 49 loop
				wait until rising_edge(v_clk);
			end loop;
		end procedure;

		-- kirim satu frame lengkap sepanjang FRAME_LEN byte.
		procedure send_frame (f : in t_frame) is
		begin
			for i in 0 to LAST_IDX loop
				send_byte(f(i));
			end loop;
		end procedure;

		-- catat sebuah kegagalan beserta namanya.
		procedure check (cond : in boolean; msg : in string) is
		begin
			-- kondisi salah: cetak FAIL dan tambah penghitung galat.
			if (cond = false) then
				report "FAIL " & msg severity error;
				v_errors := v_errors + 1;
			end if;
		end procedure;

		-- periksa jumlah pulsa sejak baseline dan nilai keluaran.
		procedure expect (
			name	:	in	string;
			n_start	:	in	integer;
			n_bad	:	in	integer;
			mode	:	in	std_logic;
			x		:	in	std_logic_vector (W - 1 downto 0);
			y		:	in	std_logic_vector (W - 1 downto 0);
			z		:	in	std_logic_vector (W - 1 downto 0)
		) is
		begin
			check(v_start_cnt - v_start0 = n_start, name & ": jumlah Start salah");
			check(v_bad_cnt - v_bad0 = n_bad, name & ": jumlah Bad salah");
			check(v_mode = mode, name & ": Mode salah");
			check(v_x0 = x, name & ": X0 salah");
			check(v_y0 = y, name & ": Y0 salah");
			check(v_z0 = z, name & ": Z0 salah");
		end procedure;

		-- vektor uji selebar W bit.
		constant X1	:	std_logic_vector (W - 1 downto 0) := make_word(x"4D48", x"A35C");
		constant Y1	:	std_logic_vector (W - 1 downto 0) := make_word(x"0000", x"7E19");
		constant Z1	:	std_logic_vector (W - 1 downto 0) := make_word(x"2000", x"5B2D");

		constant X2	:	std_logic_vector (W - 1 downto 0) := make_word(x"4000", x"1234");
		constant Y2	:	std_logic_vector (W - 1 downto 0) := make_word(x"E000", x"9ABC");
		constant Z2	:	std_logic_vector (W - 1 downto 0) := make_word(x"0000", x"DEF0");

		constant X5	:	std_logic_vector (W - 1 downto 0) := make_word(x"6000", x"4321");
		constant Y5	:	std_logic_vector (W - 1 downto 0) := make_word(x"E000", x"8765");
		constant Z5	:	std_logic_vector (W - 1 downto 0) := make_word(x"0000", x"BEEF");

		-- frame uji valid dan frame dengan checksum salah.
		constant F1	:	t_frame := make_frame(HDR_ROTATION, X1, Y1, Z1, x"00");
		constant F2	:	t_frame := make_frame(HDR_VECTORING, X2, Y2, Z2, x"00");
		constant F3	:	t_frame := make_frame(HDR_VECTORING, X5, Y5, Z5, x"01");
		constant F5	:	t_frame := make_frame(HDR_VECTORING, X5, Y5, Z5, x"00");
	begin
		-- reset awal selama 3 clock.
		v_res <= '1';
		for i in 1 to 3 loop
			wait until rising_edge(v_clk);
		end loop;
		v_res <= '0';
		wait until rising_edge(v_clk);

		-- R1: permintaan rotasi valid.
		v_start0 := v_start_cnt;
		v_bad0 := v_bad_cnt;
		send_frame(F1);
		expect("R1", 1, 0, '0', X1, Y1, Z1);

		-- R2: permintaan vektor valid.
		v_start0 := v_start_cnt;
		v_bad0 := v_bad_cnt;
		send_frame(F2);
		expect("R2", 1, 0, '1', X2, Y2, Z2);

		-- R3: checksum salah, keluaran tetap nilai R2.
		v_start0 := v_start_cnt;
		v_bad0 := v_bad_cnt;
		send_frame(F3);
		expect("R3", 0, 1, '1', X2, Y2, Z2);

		-- R4: byte sampah di keadaan diam diabaikan, lalu frame R1.
		v_start0 := v_start_cnt;
		v_bad0 := v_bad_cnt;
		send_byte(x"00");
		send_byte(x"FF");
		send_byte(x"42");
		send_frame(F1);
		expect("R4", 1, 0, '0', X1, Y1, Z1);

		-- R5: frame sebagian, diam lebih dari TIMEOUT_CLKS, lalu frame utuh.
		v_start0 := v_start_cnt;
		v_bad0 := v_bad_cnt;
		send_byte(HDR_VECTORING);
		send_byte(x"60");
		send_byte(x"00");
		for i in 1 to TIMEOUT_CLKS + 300 loop
			wait until rising_edge(v_clk);
		end loop;
		send_frame(F5);
		expect("R5", 1, 0, '1', X5, Y5, Z5);

		-- R6: Res di tengah frame, lalu frame R2 utuh.
		v_start0 := v_start_cnt;
		v_bad0 := v_bad_cnt;
		send_byte(HDR_ROTATION);
		send_byte(x"4D");
		send_byte(x"48");
		wait until rising_edge(v_clk);
		v_res <= '1';
		wait until rising_edge(v_clk);
		wait until rising_edge(v_clk);
		v_res <= '0';
		send_frame(F2);
		expect("R6", 1, 0, '1', X2, Y2, Z2);

		-- R7: Active = 1 selama frame sedang diterima, 0 saat diam, selesai, timeout, atau reset.
		check(v_active = '0', "R7: Active bukan 0 saat diam");
		-- byte sampah di keadaan diam tidak membuat Active naik.
		send_byte(x"42");
		check(v_active = '0', "R7: Active naik oleh byte sampah");
		-- header diterima: Active naik.
		send_byte(HDR_ROTATION);
		check(v_active = '1', "R7: Active bukan 1 setelah header");
		-- diam melebihi TIMEOUT_CLKS: frame dibuang, Active turun.
		for i in 1 to TIMEOUT_CLKS + 300 loop
			wait until rising_edge(v_clk);
		end loop;
		check(v_active = '0', "R7: Active bukan 0 setelah timeout");
		-- frame utuh: Active 1 di tengah, 0 setelah byte checksum.
		send_byte(F1(0));
		send_byte(F1(1));
		check(v_active = '1', "R7: Active bukan 1 di tengah frame");
		for i in 2 to LAST_IDX loop
			send_byte(F1(i));
		end loop;
		check(v_active = '0', "R7: Active bukan 0 setelah frame selesai");
		-- reset di tengah frame: Active turun.
		send_byte(F1(0));
		send_byte(F1(1));
		v_res <= '1';
		wait until rising_edge(v_clk);
		wait until rising_edge(v_clk);
		v_res <= '0';
		wait until rising_edge(v_clk);
		check(v_active = '0', "R7: Active bukan 0 setelah reset");

		-- ringkasan: PASS hanya bila tidak ada galat.
		if (v_errors = 0) then
			report "PASS frameRxNbit_tb" severity note;
		-- ada galat: laporkan kegagalan.
		else
			report "FAIL frameRxNbit_tb: " & integer'image(v_errors) & " galat" severity failure;
		end if;
		v_done <= true;
		wait;
	end process;
end sim;
