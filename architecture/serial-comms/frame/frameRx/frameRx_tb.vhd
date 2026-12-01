-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.frameConst.all;

-- Define entity
entity frameRx_tb is
end frameRx_tb;

-- Define architecture
architecture sim of frameRx_tb is
	-- komponen yang diuji.
	component frameRx is
		port	(
					Res		:		in		std_logic;
					Clk		:		in		std_logic;
					RxValid	:		in		std_logic;
					RxByte	:		in		std_logic_vector (7 downto 0);
					X0		:		out		std_logic_vector (15 downto 0);
					Y0		:		out		std_logic_vector (15 downto 0);
					Z0		:		out		std_logic_vector (15 downto 0);
					Mode	:		out		std_logic;
					Start	:		out		std_logic;
					Bad		:		out		std_logic;
					Active	:		out		std_logic
					);
	end component;

	-- tipe urutan byte satu frame permintaan.
	type t_frame is array (0 to 7) of std_logic_vector (7 downto 0);

	-- sinyal penggerak masukan frameRx.
	signal v_res		:	std_logic := '0';
	signal v_clk		:	std_logic := '0';
	signal v_rx_valid	:	std_logic := '0';
	signal v_rx_byte	:	std_logic_vector (7 downto 0) := (others => '0');
	-- sinyal keluaran frameRx.
	signal v_x0			:	std_logic_vector (15 downto 0);
	signal v_y0			:	std_logic_vector (15 downto 0);
	signal v_z0			:	std_logic_vector (15 downto 0);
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
	-- hubungkan frameRx ke sinyal testbench.
	u_dut	:	frameRx port map (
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

	-- urutan pengujian R1 sampai R6.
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

		-- kirim satu frame lengkap 8 byte.
		procedure send_frame (f : in t_frame) is
		begin
			for i in 0 to 7 loop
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
		procedure expect (name : in string; n_start : in integer; n_bad : in integer;
								mode : in std_logic; x : in std_logic_vector (15 downto 0);
								y : in std_logic_vector (15 downto 0); z : in std_logic_vector (15 downto 0)) is
		begin
			check(v_start_cnt - v_start0 = n_start, name & ": jumlah Start salah");
			check(v_bad_cnt - v_bad0 = n_bad, name & ": jumlah Bad salah");
			check(v_mode = mode, name & ": Mode salah");
			check(v_x0 = x, name & ": X0 salah");
			check(v_y0 = y, name & ": Y0 salah");
			check(v_z0 = z, name & ": Z0 salah");
		end procedure;

		-- frame uji dari PLAN-frame-format.md.
		constant F1 : t_frame := (x"A0", x"4D", x"48", x"00", x"00", x"20", x"00", x"85");
		constant F2 : t_frame := (x"A1", x"40", x"00", x"E0", x"00", x"00", x"00", x"01");
		constant F3 : t_frame := (x"A1", x"60", x"00", x"E0", x"00", x"00", x"00", x"20");
		constant F5 : t_frame := (x"A1", x"60", x"00", x"E0", x"00", x"00", x"00", x"21");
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
		expect("R1", 1, 0, '0', x"4D48", x"0000", x"2000");

		-- R2: permintaan vektor valid.
		v_start0 := v_start_cnt;
		v_bad0 := v_bad_cnt;
		send_frame(F2);
		expect("R2", 1, 0, '1', x"4000", x"E000", x"0000");

		-- R3: checksum salah, keluaran tetap nilai R2.
		v_start0 := v_start_cnt;
		v_bad0 := v_bad_cnt;
		send_frame(F3);
		expect("R3", 0, 1, '1', x"4000", x"E000", x"0000");

		-- R4: byte sampah di keadaan diam diabaikan, lalu frame R1.
		v_start0 := v_start_cnt;
		v_bad0 := v_bad_cnt;
		send_byte(x"00");
		send_byte(x"FF");
		send_byte(x"42");
		send_frame(F1);
		expect("R4", 1, 0, '0', x"4D48", x"0000", x"2000");

		-- R5: frame sebagian, diam lebih dari TIMEOUT_CLKS, lalu frame utuh.
		v_start0 := v_start_cnt;
		v_bad0 := v_bad_cnt;
		send_byte(x"A1");
		send_byte(x"60");
		send_byte(x"00");
		for i in 1 to 9000 loop
			wait until rising_edge(v_clk);
		end loop;
		send_frame(F5);
		expect("R5", 1, 0, '1', x"6000", x"E000", x"0000");

		-- R6: Res di tengah frame, lalu frame R2 utuh.
		v_start0 := v_start_cnt;
		v_bad0 := v_bad_cnt;
		send_byte(x"A0");
		send_byte(x"4D");
		send_byte(x"48");
		wait until rising_edge(v_clk);
		v_res <= '1';
		wait until rising_edge(v_clk);
		wait until rising_edge(v_clk);
		v_res <= '0';
		send_frame(F2);
		expect("R6", 1, 0, '1', x"4000", x"E000", x"0000");

		-- R7: Active = 1 selama frame sedang diterima, 0 saat diam, selesai, timeout, atau reset.
		check(v_active = '0', "R7: Active bukan 0 saat diam");
		-- byte sampah di keadaan diam tidak membuat Active naik.
		send_byte(x"42");
		check(v_active = '0', "R7: Active naik oleh byte sampah");
		-- header diterima: Active naik.
		send_byte(x"A0");
		check(v_active = '1', "R7: Active bukan 1 setelah header");
		-- diam melebihi TIMEOUT_CLKS: frame dibuang, Active turun.
		for i in 1 to 9000 loop
			wait until rising_edge(v_clk);
		end loop;
		check(v_active = '0', "R7: Active bukan 0 setelah timeout");
		-- frame utuh: Active 1 di tengah, 0 setelah byte checksum.
		send_byte(F1(0));
		send_byte(F1(1));
		check(v_active = '1', "R7: Active bukan 1 di tengah frame");
		for i in 2 to 7 loop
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
			report "PASS frameRx_tb" severity note;
		else
			report "FAIL frameRx_tb: " & integer'image(v_errors) & " galat" severity error;
		end if;
		v_done <= true;
		wait;
	end process;
end sim;
