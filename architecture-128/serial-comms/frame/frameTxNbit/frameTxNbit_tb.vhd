-- Library
library ieee;
use ieee.std_logic_1164.all;
use work.frameConst.all;

-- Define entity
entity frameTxNbit_tb is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit (16 sampai 128, kelipatan 8)
				);
end frameTxNbit_tb;

-- Define architecture
architecture sim of frameTxNbit_tb is
	-- jumlah byte per kata data, panjang frame, dan indeks data terakhir.
	constant W_BYTES	:	integer := W / 8;
	constant FRAME_LEN	:	integer := 3 * W_BYTES + 2;
	constant Z_LAST_IDX	:	integer := 3 * W_BYTES;
	constant LAST_IDX	:	integer := FRAME_LEN - 1;

	-- tipe tempat menampung byte yang diterima uart_rx.
	type t_bytes is array (0 to 191) of std_logic_vector (7 downto 0);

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

	-- bangun frame balasan HDR_OK yang diharapkan beserta checksum XOR.
	function make_ok_frame (
		x	:	std_logic_vector (W - 1 downto 0);
		y	:	std_logic_vector (W - 1 downto 0);
		z	:	std_logic_vector (W - 1 downto 0)
	) return t_bytes is
		variable v_f	:	t_bytes := (others => (others => '0'));
		variable v_xor	:	std_logic_vector (7 downto 0);
		variable v_bx	:	std_logic_vector (7 downto 0);
		variable v_by	:	std_logic_vector (7 downto 0);
		variable v_bz	:	std_logic_vector (7 downto 0);
	begin
		v_f(0) := HDR_OK;
		v_xor := HDR_OK;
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
		v_f(LAST_IDX) := v_xor;
		return v_f;
	end function;

	-- sinyal penggerak masukan frameTxNbit.
	signal v_res		:	std_logic := '0';
	signal v_clk		:	std_logic := '0';
	signal v_send		:	std_logic := '0';
	signal v_ok			:	std_logic := '0';
	signal v_xn			:	std_logic_vector (W - 1 downto 0) := (others => '0');
	signal v_yn			:	std_logic_vector (W - 1 downto 0) := (others => '0');
	signal v_zn			:	std_logic_vector (W - 1 downto 0) := (others => '0');
	-- sinyal antara frameTxNbit, uart_tx, dan uart_rx.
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
	-- frameTxNbit yang diuji.
	u_dut	:	entity work.frameTxNbit
		generic map (W => W)
		port map (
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
		-- simulasi selesai: hentikan clock.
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
			if (v_rx_valid = '1' and v_count < 192) then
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

		-- tunggu FRAME_LEN byte baru diterima (maks FRAME_LEN * 4500 clock), lalu periksa isinya, Busy, dan ZDone.
		procedure expect_frame (name : in string; base : in integer; zd : in integer; f : in t_bytes) is
		begin
			for i in 1 to FRAME_LEN * 4500 loop
				exit when v_count >= base + FRAME_LEN;
				wait until rising_edge(v_clk);
			end loop;
			-- beri waktu agar byte tambahan (bila ada, salah) sempat muncul.
			wait_clks(3000);
			check(v_count = base + FRAME_LEN, name & ": jumlah byte bukan FRAME_LEN");
			for i in 0 to LAST_IDX loop
				check(v_got(base + i) = f(i), name & ": byte " & integer'image(i) & " salah");
			end loop;
			check(v_busy = '0', name & ": Busy masih '1' setelah byte terakhir");
			-- tepat satu pulsa ZDone per frame, saat bit data terakhir byte Z_LAST_IDX selesai.
			check(v_zd_cnt = zd, name & ": jumlah pulsa ZDone salah");
			check(v_zd_at = base + Z_LAST_IDX, name & ": ZDone tidak saat byte data terakhir selesai");
		end procedure;

		-- vektor hasil uji selebar W bit.
		constant X_TEST	:	std_logic_vector (W - 1 downto 0) := make_word(x"4D48", x"A35C");
		constant Y_TEST	:	std_logic_vector (W - 1 downto 0) := make_word(x"FFFF", x"7E19");
		constant Z_TEST	:	std_logic_vector (W - 1 downto 0) := make_word(x"8000", x"5B2D");
		constant X_ALT	:	std_logic_vector (W - 1 downto 0) := make_word(x"1234", x"5678");

		-- frame balasan yang diharapkan.
		variable f1		:	t_bytes := (others => (others => '0'));
		variable f2		:	t_bytes := (others => (others => '0'));
	begin
		f1 := make_ok_frame(X_TEST, Y_TEST, Z_TEST);
		f2(0) := HDR_BAD;
		f2(LAST_IDX) := HDR_BAD;

		-- reset awal selama 3 clock.
		v_res <= '1';
		wait_clks(3);
		v_res <= '0';
		wait_clks(3);

		-- T1: balasan ok, Busy naik tepat setelah Send.
		v_ok <= '1';
		v_xn <= X_TEST;
		v_yn <= Y_TEST;
		v_zn <= Z_TEST;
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
		v_xn <= X_ALT;
		pulse_send;
		expect_frame("T3", v_base, 3, f1);

		-- tidak boleh ada data rusak di sisi penerima.
		check(v_corrupt = '0', "uart_rx menandai data rusak");

		-- ringkasan: PASS hanya bila tidak ada galat.
		if (v_errors = 0) then
			report "PASS frameTxNbit_tb" severity note;
		-- ada galat: laporkan kegagalan.
		else
			report "FAIL frameTxNbit_tb: " & integer'image(v_errors) & " galat" severity failure;
		end if;
		v_done <= true;
		wait;
	end process;
end sim;
