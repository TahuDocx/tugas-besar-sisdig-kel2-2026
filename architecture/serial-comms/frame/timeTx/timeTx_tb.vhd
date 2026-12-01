-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.frameConst.all;

-- Define entity
entity timeTx_tb is
end timeTx_tb;

-- Define architecture
architecture sim of timeTx_tb is
	-- tipe tempat menampung byte yang diterima uart_rx.
	type t_bytes is array (0 to 63) of std_logic_vector (7 downto 0);

	-- sinyal penggerak masukan timeTx.
	signal v_res		:	std_logic := '0';
	signal v_clk		:	std_logic := '0';
	signal v_send		:	std_logic := '0';
	signal v_t1			:	std_logic_vector (31 downto 0) := (others => '0');
	signal v_t2			:	std_logic_vector (31 downto 0) := (others => '0');
	-- sinyal antara timeTx, uart_tx, dan uart_rx.
	signal v_tx_busy	:	std_logic;
	signal v_tx_start	:	std_logic;
	signal v_tx_data	:	std_logic_vector (7 downto 0);
	signal v_busy		:	std_logic;
	signal v_line		:	std_logic;
	-- keluaran uart_rx: strobe byte, byte, dan penanda data rusak.
	signal v_rx_valid	:	std_logic;
	signal v_rx_byte	:	std_logic_vector (7 downto 0);
	signal v_corrupt	:	std_logic;
	-- byte yang sudah diterima dan jumlahnya (hanya diubah p_collect).
	signal v_got		:	t_bytes := (others => (others => '0'));
	signal v_count		:	integer := 0;
	-- penanda simulasi selesai, menghentikan clock.
	signal v_done		:	boolean := false;
begin
	-- timeTx yang diuji.
	u_dut	:	entity work.timeTx port map (
		Res		=>	v_res,
		Clk		=>	v_clk,
		Send	=>	v_send,
		T1		=>	v_t1,
		T2		=>	v_t2,
		TxBusy	=>	v_tx_busy,
		TxStart	=>	v_tx_start,
		TxData	=>	v_tx_data,
		Busy	=>	v_busy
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

	-- urutan pengujian T1 sampai T3.
	p_stim	:	process
		variable v_errors	:	integer := 0;
		variable v_base		:	integer;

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

		-- tunggu 10 byte baru diterima (maks 100000 clock), lalu periksa isinya dan Busy.
		procedure expect_frame (name : in string; base : in integer; f : in t_bytes) is
		begin
			for i in 1 to 100000 loop
				exit when v_count >= base + 10;
				wait until rising_edge(v_clk);
			end loop;
			-- beri waktu agar byte ke-11 (bila ada, salah) sempat muncul.
			wait_clks(3000);
			check(v_count = base + 10, name & ": jumlah byte bukan 10");
			for i in 0 to 9 loop
				check(v_got(base + i) = f(i), name & ": byte " & integer'image(i) & " salah");
			end loop;
			check(v_busy = '0', name & ": Busy masih '1' setelah byte terakhir");
		end procedure;

		-- frame waktu yang diharapkan (dihitung dengan alat: XOR byte 0..8).
		variable f1 : t_bytes := (others => (others => '0'));
		variable f2 : t_bytes := (others => (others => '0'));
	begin
		-- T1 = 64900 = 0x0000FD84, T2 = 17 = 0x00000011.
		f1(0) := x"B1"; f1(1) := x"00"; f1(2) := x"00"; f1(3) := x"FD"; f1(4) := x"84";
		f1(5) := x"00"; f1(6) := x"00"; f1(7) := x"00"; f1(8) := x"11"; f1(9) := x"D9";
		-- T1 = 0xFFFFFFFF, T2 = 0.
		f2(0) := x"B1"; f2(1) := x"FF"; f2(2) := x"FF"; f2(3) := x"FF"; f2(4) := x"FF";
		f2(9) := x"B1";

		-- reset awal selama 3 clock.
		v_res <= '1';
		wait_clks(3);
		v_res <= '0';
		wait_clks(3);

		-- T1: frame waktu biasa, Busy naik tepat setelah Send.
		v_t1 <= x"0000FD84";
		v_t2 <= x"00000011";
		v_base := v_count;
		pulse_send;
		wait_clks(3);
		check(v_busy = '1', "T1: Busy bukan '1' tepat setelah Send");
		expect_frame("T1", v_base, f1);

		-- T2: nilai terbesar 32 bit.
		v_t1 <= x"FFFFFFFF";
		v_t2 <= x"00000000";
		v_base := v_count;
		pulse_send;
		wait_clks(3);
		check(v_busy = '1', "T2: Busy bukan '1' tepat setelah Send");
		expect_frame("T2", v_base, f2);

		-- T3: Send kedua saat Busy '1' diabaikan, masukan diubah agar terdeteksi bila terpakai.
		v_t1 <= x"0000FD84";
		v_t2 <= x"00000011";
		v_base := v_count;
		pulse_send;
		wait_clks(500);
		check(v_busy = '1', "T3: Busy bukan '1' di tengah frame");
		v_t1 <= x"12345678";
		pulse_send;
		expect_frame("T3", v_base, f1);

		-- tidak boleh ada data rusak di sisi penerima.
		check(v_corrupt = '0', "uart_rx menandai data rusak");

		-- ringkasan: PASS hanya bila tidak ada galat.
		if (v_errors = 0) then
			report "PASS timeTx_tb" severity note;
		else
			report "FAIL timeTx_tb: " & integer'image(v_errors) & " galat" severity error;
		end if;
		v_done <= true;
		wait;
	end process;
end sim;
