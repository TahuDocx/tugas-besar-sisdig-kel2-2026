-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.frameConst.all;

-- Define entity
entity frameTx_tb is
end frameTx_tb;

-- Define architecture
architecture sim of frameTx_tb is
	-- tipe tempat menampung byte yang diterima uart_rx.
	type t_bytes is array (0 to 63) of std_logic_vector (7 downto 0);

	-- sinyal penggerak masukan frameTx.
	signal v_res		:	std_logic := '0';
	signal v_clk		:	std_logic := '0';
	signal v_send		:	std_logic := '0';
	signal v_ok			:	std_logic := '0';
	signal v_xn			:	std_logic_vector (15 downto 0) := (others => '0');
	signal v_yn			:	std_logic_vector (15 downto 0) := (others => '0');
	signal v_zn			:	std_logic_vector (15 downto 0) := (others => '0');
	-- sinyal antara frameTx, uart_tx, dan uart_rx.
	signal v_tx_busy	:	std_logic;
	signal v_tx_start	:	std_logic;
	signal v_tx_data	:	std_logic_vector (7 downto 0);
	signal v_busy		:	std_logic;
	signal v_zdone		:	std_logic;
	signal v_line		:	std_logic;
	-- keluaran uart_rx: strobe byte, byte, dan penanda data rusak.
	signal v_rx_valid	:	std_logic;
	signal v_rx_byte	:	std_logic_vector (7 downto 0);
	signal v_corrupt	:	std_logic;
	-- byte yang sudah diterima dan jumlahnya (hanya diubah p_collect).
	signal v_got		:	t_bytes := (others => (others => '0'));
	signal v_count		:	integer := 0;
	-- jumlah pulsa ZDone dan nilai v_count saat pulsa terakhir (hanya diubah p_zdone).
	signal v_zd_cnt		:	integer := 0;
	signal v_zd_at		:	integer := 0;
	-- penanda simulasi selesai, menghentikan clock.
	signal v_done		:	boolean := false;
begin
	-- frameTx yang diuji.
	u_dut	:	entity work.frameTx port map (
		Res		=>	v_res,
		Clk		=>	v_clk,
		Send	=>	v_send,
		Ok		=>	v_ok,
		Xn		=>	v_xn,
		Yn		=>	v_yn,
		Zn		=>	v_zn,
		TxBusy	=>	v_tx_busy,
		TxStart	=>	v_tx_start,
		TxData	=>	v_tx_data,
		Busy	=>	v_busy,
		ZDone	=>	v_zdone
	);

	-- pemancar UART sungguhan.
	u_tx	:	entity work.uart_tx port map (
		i_CLOCK		=>	v_clk,
		i_START		=>	v_tx_start,
		o_BUSY		=>	v_tx_busy,
		i_DATA		=>	v_tx_data,
		o_TX_LINE	=>	v_line
	);

	-- penerima UART sungguhan, saluran serial dihubungkan langsung (loopback).
	u_rx	:	entity work.uart_rx port map (
		i_CLOCK			=>	v_clk,
		i_RX			=>	v_line,
		o_DATA			=>	open,
		i_log_ADDR		=>	x"00",
		o_sig_CRRP_DATA	=>	v_corrupt,
		o_BUSY			=>	open,
		o_VALID			=>	v_rx_valid,
		o_BYTE			=>	v_rx_byte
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

	-- kumpulkan byte yang dilaporkan uart_rx lewat o_VALID.
	p_collect	:	process (v_clk)
	begin
		-- pada sisi naik clock, simpan byte bila strobe aktif.
		if (rising_edge(v_clk)) then
			-- strobe o_VALID aktif dan tempat masih cukup: simpan byte.
			if (v_rx_valid = '1' and v_count < 64) then
				v_got(v_count) <= v_rx_byte;
				v_count <= v_count + 1;
			end if;
		end if;
	end process;

	-- catat tiap pulsa ZDone: jumlahnya dan jumlah byte yang sudah diterima saat itu.
	p_zdone	:	process (v_clk)
	begin
		-- pada sisi naik clock, catat bila pulsa ZDone aktif.
		if (rising_edge(v_clk)) then
			-- pulsa ZDone aktif: tambah hitungan dan simpan v_count.
			if (v_zdone = '1') then
				v_zd_cnt <= v_zd_cnt + 1;
				v_zd_at <= v_count;
			end if;
		end if;
	end process;

	-- urutan pengujian T1 sampai T3.
	p_stim	:	process
		variable v_errors	:	integer := 0;
		variable v_base		:	integer;
		variable v_seen_hi	:	boolean;

		-- tunggu n clock.
		procedure wait_clks (n : in integer) is
		begin
			for i in 1 to n loop
				wait until rising_edge(v_clk);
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

		-- beri pulsa Send satu clock.
		procedure pulse_send is
		begin
			wait until rising_edge(v_clk);
			v_send <= '1';
			wait until rising_edge(v_clk);
			v_send <= '0';
		end procedure;

		-- tunggu 8 byte baru diterima (maks 100000 clock), lalu periksa isinya dan Busy.
		procedure expect_frame (name : in string; base : in integer; zd : in integer; f : in t_bytes) is
		begin
			for i in 1 to 100000 loop
				exit when v_count >= base + 8;
				wait until rising_edge(v_clk);
			end loop;
			-- beri waktu agar byte ke-9 (bila ada, salah) sempat muncul.
			wait_clks(3000);
			check(v_count = base + 8, name & ": jumlah byte bukan 8");
			for i in 0 to 7 loop
				check(v_got(base + i) = f(i), name & ": byte " & integer'image(i) & " salah");
			end loop;
			check(v_busy = '0', name & ": Busy masih '1' setelah byte terakhir");
			-- tepat satu pulsa ZDone per frame, saat bit data terakhir byte 6 selesai. uart_tx menurunkan
			-- o_BUSY di awal stop bit, jadi uart_rx baru menerima byte 0..5 (6 byte).
			check(v_zd_cnt = zd, name & ": jumlah pulsa ZDone salah");
			check(v_zd_at = base + 6, name & ": ZDone tidak saat bit data terakhir byte 6 selesai");
		end procedure;

		-- frame balasan yang diharapkan.
		variable f1 : t_bytes := (others => (others => '0'));
		variable f2 : t_bytes := (others => (others => '0'));
	begin
		f1(0) := x"B0"; f1(1) := x"4D"; f1(2) := x"48"; f1(3) := x"FF";
		f1(4) := x"FF"; f1(5) := x"80"; f1(6) := x"00"; f1(7) := x"35";
		f2(0) := x"BE"; f2(7) := x"BE";

		-- reset awal selama 3 clock.
		v_res <= '1';
		wait_clks(3);
		v_res <= '0';
		wait_clks(3);

		-- T1: balasan ok, Busy naik tepat setelah Send.
		v_ok <= '1';
		v_xn <= x"4D48";
		v_yn <= x"FFFF";
		v_zn <= x"8000";
		v_base := v_count;
		pulse_send;
		wait_clks(3);
		check(v_busy = '1', "T1: Busy bukan '1' tepat setelah Send");
		expect_frame("T1", v_base, 1, f1);

		-- T2: balasan bad, data nol walau Xn bukan nol.
		v_ok <= '0';
		v_base := v_count;
		pulse_send;
		wait_clks(3);
		check(v_busy = '1', "T2: Busy bukan '1' tepat setelah Send");
		expect_frame("T2", v_base, 2, f2);

		-- T3: Send kedua saat Busy '1' diabaikan, masukan diubah agar terdeteksi bila terpakai.
		v_ok <= '1';
		v_base := v_count;
		pulse_send;
		wait_clks(500);
		check(v_busy = '1', "T3: Busy bukan '1' di tengah frame");
		v_ok <= '0';
		v_xn <= x"1234";
		pulse_send;
		expect_frame("T3", v_base, 3, f1);

		-- tidak boleh ada data rusak di sisi penerima.
		check(v_corrupt = '0', "uart_rx menandai data rusak");

		-- ringkasan: PASS hanya bila tidak ada galat.
		if (v_errors = 0) then
			report "PASS frameTx_tb" severity note;
		else
			report "FAIL frameTx_tb: " & integer'image(v_errors) & " galat" severity error;
		end if;
		v_done <= true;
		wait;
	end process;
end sim;
