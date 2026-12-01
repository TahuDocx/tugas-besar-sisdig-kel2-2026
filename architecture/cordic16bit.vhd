-- Library
library ieee;
use ieee.std_logic_1164.all;

-- Define entity
entity cordic16bit is
	port	(
				Rx	  :		in		std_logic;						-- saluran serial masuk dari laptop
				Tx		:		out		std_logic;						-- saluran serial keluar ke laptop
				Clk		:		in		std_logic;						-- sinyal clock
				Res	  :		in		std_logic;						-- tombol reset KEY0 DE1 (aktif rendah, asinkron)
				LedOk	:		out		std_logic;						-- LEDG[0]: balasan terakhir OK (set saat Done, hapus saat Start atau Bad)
				LedDone	:		out		std_logic;						-- LEDG[1]: berganti tiap Done
				LedBad	:		out		std_logic;						-- LEDR[0]: permintaan terakhir rusak (set saat Bad, hapus saat Start)
				LedCrrp	:		out		std_logic						-- LEDR[9]: byte UART rusak pernah diterima (tetap menyala)
				);
end cordic16bit;

architecture rtl of cordic16bit is
	component register4bit is
		port	(
					A			:		in		std_logic_vector (3 downto 0);	-- data A
					En		:		in		std_logic;						-- sinyal Enable
					Res		:		in		std_logic;						-- sinyal Reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;						-- sinyal Clock
					Data	:		out		std_logic_vector (3 downto 0)	-- luaran data
					);
	end component;

  component uart_rx is
    port	(
          i_CLOCK			:	in	std_logic;						-- Clock input
          i_RX			:	in	std_logic;						-- Serial input line
          o_DATA			:	out	std_logic_vector(7 downto 0);	-- Byte read from the log at i_log_ADDR
          i_log_ADDR		:	in	std_logic_vector(7 downto 0);	-- Log address to read
          o_sig_CRRP_DATA	:	out	std_logic := '0';				---Currupted data flag
          o_BUSY			:	out	std_logic;						-- High while a reception is in progress
          o_VALID			:	out	std_logic := '0';				-- One-clock pulse: a good byte was just received
          o_BYTE			:	out	std_logic_vector(7 downto 0) := (others => '0')	-- Last good byte, held until the next one
          );
  end component;

  component frameRx is
    port	(
          Res		:		in		std_logic;						-- sinyal reset (sinkron, aktif tinggi)
          Clk		:		in		std_logic;						-- sinyal clock
          RxValid	:		in		std_logic;						-- pulsa 1 clock: byte baru dari uart_rx
          RxByte	:		in		std_logic_vector (7 downto 0);	-- byte yang diterima uart_rx
          X0		:		out		std_logic_vector (15 downto 0);	-- nilai awal x dari frame valid terakhir (Q2.14)
          Y0		:		out		std_logic_vector (15 downto 0);	-- nilai awal y dari frame valid terakhir (Q2.14)
          Z0		:		out		std_logic_vector (15 downto 0);	-- nilai awal z dari frame valid terakhir (Q2.14)
          Mode	:		out		std_logic;						-- 0 = rotasi (HDR_ROTATION), 1 = vektor (HDR_VECTORING)
          Start	:		out		std_logic;						-- pulsa 1 clock: frame valid lengkap diterima
          Bad		:		out		std_logic;						-- pulsa 1 clock: frame lengkap, checksum salah
          Active	:		out		std_logic						-- 1 selama frame sedang diterima (header sudah diterima, belum selesai atau timeout)
          );
  end component;

	component uart_tx is
    port	(
          i_CLOCK		:	in	std_logic;						-- Clock input
          i_START		:	in	std_logic;						----Signal from TOP to begin transmission
          o_BUSY		:	out	std_logic;						----Signal to TOP to wait until transmission has finished
          i_DATA		:	in	std_logic_vector(7 downto 0);	----Data vector from TOP
          o_TX_LINE	:	out	std_logic := '1'				----Uart output to TOP
          );
  end component;

  component frameTx is
    port	(
          Res		:		in		std_logic;						-- sinyal reset (sinkron, aktif tinggi)
          Clk		:		in		std_logic;						-- sinyal clock
          Send	:		in		std_logic;						-- pulsa 1 clock: kirim satu frame balasan (diabaikan saat Busy)
          Ok		:		in		std_logic;						-- 1 = HDR_OK dengan Xn, Yn, Zn; 0 = HDR_BAD dengan data nol
          Xn		:		in		std_logic_vector (15 downto 0);	-- hasil x_N (Q2.14), diambil saat Send
          Yn		:		in		std_logic_vector (15 downto 0);	-- hasil y_N (Q2.14), diambil saat Send
          Zn		:		in		std_logic_vector (15 downto 0);	-- hasil z_N (Q2.14), diambil saat Send
          TxBusy	:		in		std_logic;						-- o_BUSY dari uart_tx
          TxStart	:		out		std_logic;						-- ke i_START uart_tx: pulsa 1 clock per byte
          TxData	:		out		std_logic_vector (7 downto 0);	-- ke i_DATA uart_tx: byte yang dikirim
          Busy	:		out		std_logic;						-- 1 selama frame dikirim (dari Send sampai byte terakhir selesai)
          ZDone	:		out		std_logic						-- pulsa 1 clock: byte 6 (byte rendah Zn) selesai dikirim
          );
  end component;

  component timeTx is
    port	(
          Res		:		in		std_logic;						-- sinyal reset (sinkron, aktif tinggi)
          Clk		:		in		std_logic;						-- sinyal clock
          Send	:		in		std_logic;						-- pulsa 1 clock: kirim satu frame waktu (diabaikan saat Busy)
          T1		:		in		std_logic_vector (31 downto 0);	-- hitungan clock T1, diambil saat Send
          T2		:		in		std_logic_vector (31 downto 0);	-- hitungan clock T2, diambil saat Send
          TxBusy	:		in		std_logic;						-- o_BUSY dari uart_tx
          TxStart	:		out		std_logic;						-- ke i_START uart_tx: pulsa 1 clock per byte
          TxData	:		out		std_logic_vector (7 downto 0);	-- ke i_DATA uart_tx: byte yang dikirim
          Busy	:		out		std_logic						-- 1 selama frame dikirim (dari Send sampai byte terakhir selesai)
          );
  end component;

  component counter32bit is
    port	(
          En		:		in		std_logic;						-- sinyal enable
          Res		:		in		std_logic;						-- sinyal reset (sinkron, aktif tinggi)
          Clk		:		in		std_logic;						-- sinyal clock
          Count	:		out		std_logic_vector (31 downto 0)	-- hasil penghitungan
          );
  end component;

  component cordicFsm is
    port	(
          Start	:		in		std_logic;						-- sinyal mulai (start)
          K			:		in		std_logic_vector(3 downto 0);						-- sinyal k = count dari counter
          Res		:		in		std_logic;						-- sinyal reset (sinkron, aktif tinggi)
          Clk		:		in		std_logic;						-- sinyal clock
          Load	:		out		std_logic;						-- pemilih mux datapath: 1 = ambil X0, Y0, Z0
          En		:		out		std_logic;						-- enable register X, Y, Z datapath
          KClr	:		out		std_logic;						-- reset counter k
          KInc	:		out		std_logic;						-- enable counter k (k <= k + 1)
          Done	:		out		std_logic						-- sinyal selesai, hasil x_N, y_N, z_N siap
          );
  end component;

  component counter4bit is
    port	(
          En		:		in		std_logic;						-- sinyal enable
          Res		:		in		std_logic;						-- sinyal reset (sinkron, aktif tinggi)
          Clk		:		in		std_logic;						-- sinyal clock
          Count	:		out		std_logic_vector (3 downto 0)	-- hasil penghitungan
          );
  end component;

  component cordicDatapath16bit is
    port	(
          En		:		in		std_logic;						-- sinyal enable register (aktif saat load dan ITER)
          Res		:		in		std_logic;						-- sinyal reset (sinkron, aktif tinggi)
          Clk		:		in		std_logic;						-- sinyal clock
          Load	:		in		std_logic;						-- pemilih mux: 1 = ambil X0, Y0, Z0
          Mode	:		in		std_logic;						-- 0 = rotasi, 1 = vektor
          K		  :		in		std_logic_vector (3 downto 0);	-- langkah iterasi k (0-15), dari FSM
          X0		:		in		std_logic_vector (15 downto 0);	-- nilai awal x (Q2.14)
          Y0		:		in		std_logic_vector (15 downto 0);	-- nilai awal y (Q2.14)
          Z0		:		in		std_logic_vector (15 downto 0);	-- nilai awal z (Q2.14)
          Xn		:		out		std_logic_vector (15 downto 0);	-- luaran x_N (Q2.14)
          Yn		:		out		std_logic_vector (15 downto 0);	-- luaran y_N (Q2.14)
          Zn		:		out		std_logic_vector (15 downto 0)	-- luaran z_N (Q2.14)
          );
  end component;

  signal v_rx_valid : std_logic;
  signal v_rx_byte : std_logic_vector(7 downto 0);
  signal v_x0 : std_logic_vector (15 downto 0);
  signal v_y0 : std_logic_vector (15 downto 0);
  signal v_z0 : std_logic_vector (15 downto 0);
  signal v_xn : std_logic_vector (15 downto 0);
  signal v_yn : std_logic_vector (15 downto 0);
  signal v_zn : std_logic_vector (15 downto 0);
  signal v_mode : std_logic;
  signal v_rx_start : std_logic;
  signal v_bad : std_logic;
  signal v_send : std_logic;
  signal v_done : std_logic;
  signal v_ok : std_logic;
  signal v_tx_start : std_logic; -- ke uart_tx: gabungan frameTx dan timeTx
  signal v_tx_data : std_logic_vector(7 downto 0); -- ke uart_tx: dipilih dari frameTx atau timeTx
  signal v_tx_busy : std_logic;
  signal v_ftx_start : std_logic; -- TxStart dari frameTx
  signal v_ftx_data : std_logic_vector(7 downto 0); -- TxData dari frameTx
  signal v_ttx_start : std_logic; -- TxStart dari timeTx
  signal v_ttx_data : std_logic_vector(7 downto 0); -- TxData dari timeTx
  signal v_rx_busy : std_logic; -- uart_rx sedang menerima satu byte
  signal v_active : std_logic; -- frameRx sedang menerima frame
  signal v_zdone : std_logic; -- frameTx: byte 6 selesai dikirim
  signal v_frame_busy : std_logic; -- frameTx sedang mengirim frame hasil
  signal v_time_busy : std_logic; -- timeTx sedang mengirim frame waktu
  signal v_time_send : std_logic; -- pulsa: kirim frame waktu
  signal v_t1 : std_logic_vector (31 downto 0); -- hitungan T1 (clock)
  signal v_t2 : std_logic_vector (31 downto 0); -- hitungan T2 (clock)
  signal v_t1_begin : std_logic; -- pulsa: bit pertama frame permintaan
  signal v_t1_res : std_logic; -- reset counter T1 (global atau awal frame)
  signal v_t2_res : std_logic; -- reset counter T2 (global atau Start FSM)
  signal r_busy_prev : std_logic := '0'; -- v_rx_busy satu clock lalu, untuk deteksi sisi naik
  signal r_fbusy_prev : std_logic := '0'; -- v_frame_busy satu clock lalu, untuk deteksi sisi turun
  signal r_t1_run : std_logic := '0'; -- T1 sedang menghitung
  signal r_t2_run : std_logic := '0'; -- T2 sedang menghitung
  signal r_ok_frame : std_logic := '0'; -- frame hasil terakhir adalah OK
  signal v_k_counter : std_logic_vector(3 downto 0);
  signal v_load : std_logic;
  signal v_en : std_logic;
  signal v_kinc : std_logic;
  signal v_kclr : std_logic;
  signal v_res : std_logic; -- reset after 2 FF
  signal v_cnt_res : std_logic; -- reset counter k (global atau KClr)
  signal r_led_ok : std_logic := '0'; -- penahan: balasan terakhir OK
  signal r_led_done : std_logic := '0'; -- penahan: berganti tiap Done
  signal r_led_bad : std_logic := '0'; -- penahan: permintaan terakhir rusak
  signal r_res_meta : std_logic := '1'; -- FF 1 sinkronisasi Res (bisa metastabil), '1' = tombol dilepas
  signal r_res_sync : std_logic := '1'; -- FF 2 sinkronisasi Res (domain Clk), '1' = tombol dilepas
begin

  -- Sinkronisasi 2 FF: tombol Res asinkron terhadap Clk
  p_res_sync : process(Clk) begin
    if rising_edge(Clk) then
      r_res_meta <= Res;
      r_res_sync <= r_res_meta;
    end if;
  end process;

  -- Res internal (sinkron, aktif tinggi) untuk semua blok: KEY0 aktif rendah, dibalik.
  v_res <= not r_res_sync;

  u_uart_rx : uart_rx
    port map (i_CLOCK => Clk, i_RX => Rx, o_DATA => open, i_log_ADDR => x"00", o_sig_CRRP_DATA => LedCrrp, o_BUSY => v_rx_busy, o_VALID => v_rx_valid, o_BYTE => v_rx_byte);

  u_frame_rx : frameRx
    port map (Res => v_res, Clk => Clk, RxValid => v_rx_valid, RxByte => v_rx_byte, X0 => v_x0, Y0 => v_y0, Z0 => v_z0, Mode => v_mode, Start => v_rx_start, Bad => v_bad, Active => v_active);

  u_uart_tx : uart_tx
    port map (i_CLOCK => Clk, i_START => v_tx_start, o_BUSY => v_tx_busy, i_DATA => v_tx_data, o_TX_LINE => Tx);

  u_frame_tx : frameTx
    port map (Res => v_res, Clk => Clk, Send => v_send, Ok => v_ok, Xn => v_xn, Yn => v_yn, Zn => v_zn, TxBusy => v_tx_busy, TxStart => v_ftx_start, TxData => v_ftx_data, Busy => v_frame_busy, ZDone => v_zdone);

  u_time_tx : timeTx
    port map (Res => v_res, Clk => Clk, Send => v_time_send, T1 => v_t1, T2 => v_t2, TxBusy => v_tx_busy, TxStart => v_ttx_start, TxData => v_ttx_data, Busy => v_time_busy);

  u_t1_counter : counter32bit
    port map (En => r_t1_run, Res => v_t1_res, Clk => Clk, Count => v_t1);

  u_t2_counter : counter32bit
    port map (En => r_t2_run, Res => v_t2_res, Clk => Clk, Count => v_t2);

  u_FSM : cordicFsm
    port map (Start => v_rx_start, K => v_k_counter, Res => v_res, Clk => Clk, Load => v_load, En => v_en, KClr => v_kclr, KInc => v_kinc, Done => v_done);

  u_counter : counter4bit
    port map (En => v_kinc, Res => v_cnt_res, Clk => Clk, Count => v_k_counter);

  u_datapath : cordicDatapath16bit
    port map (En => v_en, Res => v_res, Clk => Clk, Load => v_load, Mode => v_mode, K => v_k_counter, X0 => v_x0, Y0 => v_y0, Z0 => v_z0, Xn => v_xn, Yn => v_yn, Zn => v_zn);
  
  -- reset counter k: reset global atau KClr dari FSM (state IDLE).
  v_cnt_res <= v_res or v_kclr;

  -- kirim balasan saat FSM selesai (frame OK) atau saat frame rusak (FSM tidak jalan).
  v_send <= v_done or v_bad;

  -- Ok = 0 hanya pada pulsa Bad; saat Done, v_bad = 0 sehingga Ok = 1.
  v_ok <= not v_bad;

  -- penahan LED: pulsa Done, Start, Bad hanya 1 clock, jadi disimpan agar terlihat.
  p_led : process(Clk) begin
    -- pada sisi naik clock, perbarui penahan.
    if rising_edge(Clk) then
      -- reset: semua LED padam.
      if (v_res = '1') then
        r_led_ok <= '0';
        r_led_done <= '0';
        r_led_bad <= '0';
      else
        -- Start atau Bad: hapus penanda OK.
        if (v_rx_start = '1' or v_bad = '1') then
          r_led_ok <= '0';
        end if;
        -- Start: hapus penanda rusak.
        if (v_rx_start = '1') then
          r_led_bad <= '0';
        end if;
        -- Bad: set penanda rusak.
        if (v_bad = '1') then
          r_led_bad <= '1';
        end if;
        -- Done: set penanda OK dan balik LED Done.
        if (v_done = '1') then
          r_led_ok <= '1';
          r_led_done <= not r_led_done;
        end if;
      end if;
    end if;
  end process;

  -- uart_tx dipakai bergantian oleh frameTx dan timeTx (tidak pernah bersamaan): pulsa start digabung.
  v_tx_start <= v_ftx_start or v_ttx_start;

  -- data uart_tx: dari timeTx saat frame waktu dikirim, selain itu dari frameTx.
  v_tx_data <= v_ttx_data when (v_time_busy = '1') else v_ftx_data;

  -- T1 mulai di bit pertama frame permintaan: uart_rx mulai menerima byte saat frameRx diam.
  v_t1_begin <= '1' when (v_rx_busy = '1' and r_busy_prev /= '1' and v_active = '0') else '0';

  -- reset counter T1: reset global atau awal frame permintaan baru.
  v_t1_res <= v_res or v_t1_begin;

  -- reset counter T2: reset global atau Start dari frameRx (awal kerja FSM).
  v_t2_res <= v_res or v_rx_start;

  -- frame waktu dikirim saat frameTx selesai mengirim frame hasil OK (Busy turun).
  v_time_send <= '1' when (r_fbusy_prev = '1' and v_frame_busy = '0' and r_ok_frame = '1') else '0';

  -- kendali T1 dan T2: T1 jalan dari awal frame sampai ZDone, T2 jalan dari Start sampai Done.
  p_time : process(Clk) begin
    -- pada sisi naik clock, perbarui penanda.
    if rising_edge(Clk) then
      -- simpan v_rx_busy dan v_frame_busy untuk deteksi sisi.
      r_busy_prev <= v_rx_busy;
      r_fbusy_prev <= v_frame_busy;
      -- reset: semua berhenti.
      if (v_res = '1') then
        r_t1_run <= '0';
        r_t2_run <= '0';
        r_ok_frame <= '0';
      else
        -- awal frame permintaan: T1 mulai menghitung. Byte 6 hasil selesai: T1 berhenti.
        if (v_t1_begin = '1') then
          r_t1_run <= '1';
        elsif (v_zdone = '1') then
          r_t1_run <= '0';
        end if;
        -- Start dari frameRx: T2 mulai menghitung. Done dari FSM: T2 berhenti.
        if (v_rx_start = '1') then
          r_t2_run <= '1';
        elsif (v_done = '1') then
          r_t2_run <= '0';
        end if;
        -- Send ke frameTx: ingat apakah frame hasil yang dikirim adalah OK.
        if (v_send = '1') then
          r_ok_frame <= v_ok;
        end if;
      end if;
    end if;
  end process;

  -- LED ke luaran top level.
  LedOk <= r_led_ok;
  LedDone <= r_led_done;
  LedBad <= r_led_bad;


end rtl;