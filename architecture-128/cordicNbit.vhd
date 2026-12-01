-- Library
library ieee;
use ieee.std_logic_1164.all;

-- Define entity
entity cordicNbit is
	generic	(
				W		:				positive := 128						-- lebar kata dalam bit (16 sampai 128, kelipatan 8), format Q2.(W-2)
				);
	port	(
				Rx		:		in		std_logic;							-- saluran serial masuk dari laptop
				Tx		:		out		std_logic;							-- saluran serial keluar ke laptop
				Clk		:		in		std_logic;							-- sinyal clock
				Res		:		in		std_logic;							-- tombol reset KEY0 DE1 (aktif rendah, asinkron)
				LedOk	:		out		std_logic;							-- LEDG[0]: balasan terakhir OK (set saat Done, hapus saat Start atau Bad)
				LedDone	:		out		std_logic;							-- LEDG[1]: berganti tiap Done
				LedBad	:		out		std_logic;							-- LEDR[0]: permintaan terakhir rusak (set saat Bad, hapus saat Start)
				LedCrrp	:		out		std_logic							-- LEDR[9]: byte UART rusak pernah diterima (tetap menyala)
				);
end cordicNbit;

-- Define architecture
architecture rtl of cordicNbit is
	-- penerima UART 115200 8N1 dengan sinkronisasi 2 FF
	component uart_rx is
		port	(
					i_CLOCK			:		in		std_logic;						-- Clock input
					i_RX			:		in		std_logic;						-- Serial input line
					o_DATA			:		out		std_logic_vector (7 downto 0);	-- Byte read from the log at i_log_ADDR
					i_log_ADDR		:		in		std_logic_vector (7 downto 0);	-- Log address to read
					o_sig_CRRP_DATA	:		out		std_logic := '0';				-- Corrupted data flag
					o_BUSY			:		out		std_logic;						-- High while a reception is in progress
					o_VALID			:		out		std_logic := '0';				-- One-clock pulse: a good byte was just received
					o_BYTE			:		out		std_logic_vector (7 downto 0) := (others => '0')	-- Last good byte, held until the next one
					);
	end component;

	-- penerima frame permintaan generik selebar W bit
	component frameRxNbit is
		generic	(
					W		:				positive := 128						-- lebar kata dalam bit (16 sampai 128, kelipatan 8)
					);
		port	(
					Res		:		in		std_logic;							-- sinyal reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;							-- sinyal clock
					RxValid	:		in		std_logic;							-- pulsa 1 clock: byte baru dari uart_rx
					RxByte	:		in		std_logic_vector (7 downto 0);		-- byte yang diterima uart_rx
					X0		:		out		std_logic_vector (W - 1 downto 0);	-- nilai awal x dari frame valid terakhir
					Y0		:		out		std_logic_vector (W - 1 downto 0);	-- nilai awal y dari frame valid terakhir
					Z0		:		out		std_logic_vector (W - 1 downto 0);	-- nilai awal z dari frame valid terakhir
					Mode	:		out		std_logic;							-- 0 = rotasi (HDR_ROTATION), 1 = vektor (HDR_VECTORING)
					Start	:		out		std_logic;							-- pulsa 1 clock: frame valid lengkap diterima
					Bad		:		out		std_logic;							-- pulsa 1 clock: frame lengkap, checksum salah
					Active	:		out		std_logic							-- 1 selama frame sedang diterima
					);
	end component;

	-- pemancar UART 115200 8N1
	component uart_tx is
		port	(
					i_CLOCK		:		in		std_logic;						-- Clock input
					i_START		:		in		std_logic;						-- Signal from TOP to begin transmission
					o_BUSY		:		out		std_logic;						-- Signal to TOP to wait until transmission has finished
					i_DATA		:		in		std_logic_vector (7 downto 0);	-- Data vector from TOP
					o_TX_LINE	:		out		std_logic := '1'				-- Uart output to TOP
					);
	end component;

	-- pengirim frame balasan generik selebar W bit
	component frameTxNbit is
		generic	(
					W		:				positive := 128						-- lebar kata dalam bit (16 sampai 128, kelipatan 8)
					);
		port	(
					Res		:		in		std_logic;							-- sinyal reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;							-- sinyal clock
					Send	:		in		std_logic;							-- pulsa 1 clock: kirim satu frame balasan (diabaikan saat Busy)
					Ok		:		in		std_logic;							-- 1 = HDR_OK dengan Xn, Yn, Zn; 0 = HDR_BAD dengan data nol
					Xn		:		in		std_logic_vector (W - 1 downto 0);	-- hasil x_N, diambil saat Send
					Yn		:		in		std_logic_vector (W - 1 downto 0);	-- hasil y_N, diambil saat Send
					Zn		:		in		std_logic_vector (W - 1 downto 0);	-- hasil z_N, diambil saat Send
					TxBusy	:		in		std_logic;							-- o_BUSY dari uart_tx
					TxStart	:		out		std_logic;							-- ke i_START uart_tx: pulsa 1 clock per byte
					TxData	:		out		std_logic_vector (7 downto 0);		-- ke i_DATA uart_tx: byte yang dikirim
					Busy	:		out		std_logic;							-- 1 selama frame dikirim
					ZDone	:		out		std_logic							-- pulsa 1 clock: byte data terakhir Zn selesai dikirim
					);
	end component;

	-- pengirim frame waktu 10 byte (T1 dan T2 32 bit)
	component timeTx is
		port	(
					Res		:		in		std_logic;							-- sinyal reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;							-- sinyal clock
					Send	:		in		std_logic;							-- pulsa 1 clock: kirim satu frame waktu (diabaikan saat Busy)
					T1		:		in		std_logic_vector (31 downto 0);		-- hitungan clock T1, diambil saat Send
					T2		:		in		std_logic_vector (31 downto 0);		-- hitungan clock T2, diambil saat Send
					TxBusy	:		in		std_logic;							-- o_BUSY dari uart_tx
					TxStart	:		out		std_logic;							-- ke i_START uart_tx: pulsa 1 clock per byte
					TxData	:		out		std_logic_vector (7 downto 0);		-- ke i_DATA uart_tx: byte yang dikirim
					Busy	:		out		std_logic							-- 1 selama frame dikirim
					);
	end component;

	-- penghitung biner sinkron generik (dipakai untuk k 7 bit dan pewaktu T1/T2 32 bit)
	component counterNbit is
		generic	(
					W		:				positive := 5						-- lebar penghitung dalam bit
					);
		port	(
					En		:		in		std_logic;							-- sinyal enable
					Res		:		in		std_logic;							-- sinyal reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;							-- sinyal clock
					Count	:		out		std_logic_vector (W - 1 downto 0)	-- hasil penghitungan
					);
	end component;

	-- pengendali FSM CORDIC 2 siklus per iterasi untuk W langkah
	component cordicFsmNbit is
		generic	(
					W		:				positive := 16						-- lebar kata dalam bit (4 sampai 128)
					);
		port	(
					Start	:		in		std_logic;							-- sinyal mulai (start)
					K		:		in		std_logic_vector (6 downto 0);		-- sinyal k = count dari counter (0 sampai W-1)
					Res		:		in		std_logic;							-- sinyal reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;							-- sinyal clock
					Load	:		out		std_logic;							-- pemilih mux datapath: 1 = ambil X0, Y0, Z0
					En		:		out		std_logic;							-- enable register X, Y, Z datapath
					KClr	:		out		std_logic;							-- reset counter k
					KInc	:		out		std_logic;							-- enable counter k (k <= k + 1)
					Done	:		out		std_logic							-- sinyal selesai, hasil x_N, y_N, z_N siap
					);
	end component;

	-- datapath CORDIC hiperbolik iteratif selebar W bit
	component cordicDatapathNbit is
		generic	(
					W		:				positive := 128						-- lebar kata dalam bit (16 sampai 128, kelipatan 8)
					);
		port	(
					En		:		in		std_logic;							-- sinyal enable register (aktif saat load dan ITER)
					Res		:		in		std_logic;							-- sinyal reset (sinkron, aktif tinggi)
					Clk		:		in		std_logic;							-- sinyal clock
					Load	:		in		std_logic;							-- pemilih mux: 1 = ambil X0, Y0, Z0
					Mode	:		in		std_logic;							-- 0 = rotasi, 1 = vektor
					K		:		in		std_logic_vector (6 downto 0);		-- langkah iterasi k (0 sampai W-1), dari counter
					X0		:		in		std_logic_vector (W - 1 downto 0);	-- nilai awal x (Q2.(W-2))
					Y0		:		in		std_logic_vector (W - 1 downto 0);	-- nilai awal y (Q2.(W-2))
					Z0		:		in		std_logic_vector (W - 1 downto 0);	-- nilai awal z (Q2.(W-2))
					Xn		:		out		std_logic_vector (W - 1 downto 0);	-- luaran x_N (Q2.(W-2))
					Yn		:		out		std_logic_vector (W - 1 downto 0);	-- luaran y_N (Q2.(W-2))
					Zn		:		out		std_logic_vector (W - 1 downto 0)	-- luaran z_N (Q2.(W-2))
					);
	end component;

	-- sinyal antarmuka UART RX dan frameRxNbit
	signal v_rx_valid	:	std_logic;
	signal v_rx_byte	:	std_logic_vector (7 downto 0);
	-- nilai awal dan hasil datapath W bit
	signal v_x0			:	std_logic_vector (W - 1 downto 0);
	signal v_y0			:	std_logic_vector (W - 1 downto 0);
	signal v_z0			:	std_logic_vector (W - 1 downto 0);
	signal v_xn			:	std_logic_vector (W - 1 downto 0);
	signal v_yn			:	std_logic_vector (W - 1 downto 0);
	signal v_zn			:	std_logic_vector (W - 1 downto 0);
	-- sinyal kendali frame dan inti CORDIC
	signal v_mode		:	std_logic;
	signal v_rx_start	:	std_logic;
	signal v_bad		:	std_logic;
	signal v_send		:	std_logic;
	signal v_done		:	std_logic;
	signal v_ok			:	std_logic;
	-- sinyal penggabungan TX antara frameTxNbit dan timeTx
	signal v_tx_start	:	std_logic;
	signal v_tx_data	:	std_logic_vector (7 downto 0);
	signal v_tx_busy	:	std_logic;
	signal v_ftx_start	:	std_logic;
	signal v_ftx_data	:	std_logic_vector (7 downto 0);
	signal v_ttx_start	:	std_logic;
	signal v_ttx_data	:	std_logic_vector (7 downto 0);
	-- penanda sibuk dan akhir data untuk pewaktu T1/T2
	signal v_rx_busy	:	std_logic;
	signal v_active		:	std_logic;
	signal v_zdone		:	std_logic;
	signal v_frame_busy	:	std_logic;
	signal v_time_busy	:	std_logic;
	signal v_time_send	:	std_logic;
	signal v_t1			:	std_logic_vector (31 downto 0);
	signal v_t2			:	std_logic_vector (31 downto 0);
	signal v_t1_begin	:	std_logic;
	signal v_t1_res		:	std_logic;
	signal v_t2_res		:	std_logic;
	-- register deteksi sisi dan status pewaktu
	signal r_busy_prev	:	std_logic := '0';
	signal r_fbusy_prev	:	std_logic := '0';
	signal r_t1_run		:	std_logic := '0';
	signal r_t2_run		:	std_logic := '0';
	signal r_ok_frame	:	std_logic := '0';
	-- sinyal penghitung iterasi 7 bit dan keluaran FSM
	signal v_k_counter	:	std_logic_vector (6 downto 0) := (others => '0');
	signal v_load		:	std_logic;
	signal v_en			:	std_logic;
	signal v_kinc		:	std_logic;
	signal v_kclr		:	std_logic;
	-- sinyal reset internal aktif tinggi hasil sinkronisasi 2 FF
	signal v_res		:	std_logic;
	signal v_cnt_res	:	std_logic;
	-- penahan status LED (aktif rendah saat reset, pulsa 1 clock ditahan)
	signal r_led_ok		:	std_logic := '0';
	signal r_led_done	:	std_logic := '0';
	signal r_led_bad	:	std_logic := '0';
	signal r_res_meta	:	std_logic := '1';
	signal r_res_sync	:	std_logic := '1';
begin
	-- pastikan lebar kata 16 sampai 128 bit kelipatan 8 (sesuai framing byte dan LUT Q2.126).
	assert (W >= 16 and W <= 128 and (W mod 8) = 0)
		report "cordicNbit: W harus 16 sampai 128, kelipatan 8"
		severity failure;

	-- sinkronisasi 2 FF: tombol Res asinkron terhadap Clk.
	p_res_sync : process (Clk)
	begin
		-- pada sisi naik clock, geser nilai Res melalui 2 flip-flop.
		if (rising_edge(Clk)) then
			r_res_meta <= Res;
			r_res_sync <= r_res_meta;
		end if;
	end process;

	-- Res internal (sinkron, aktif tinggi) untuk semua blok: KEY0 aktif rendah, dibalik.
	v_res <= not r_res_sync;

	-- penerima UART dari laptop
	u_uart_rx : uart_rx
		port map (
			i_CLOCK			=> Clk,
			i_RX			=> Rx,
			o_DATA			=> open,
			i_log_ADDR		=> x"00",
			o_sig_CRRP_DATA	=> LedCrrp,
			o_BUSY			=> v_rx_busy,
			o_VALID			=> v_rx_valid,
			o_BYTE			=> v_rx_byte
		);

	-- penyusun frame permintaan selebar W bit
	u_frame_rx : frameRxNbit
		generic map (W => W)
		port map (
			Res		=> v_res,
			Clk		=> Clk,
			RxValid	=> v_rx_valid,
			RxByte	=> v_rx_byte,
			X0		=> v_x0,
			Y0		=> v_y0,
			Z0		=> v_z0,
			Mode	=> v_mode,
			Start	=> v_rx_start,
			Bad		=> v_bad,
			Active	=> v_active
		);

	-- pemancar UART ke laptop
	u_uart_tx : uart_tx
		port map (
			i_CLOCK		=> Clk,
			i_START		=> v_tx_start,
			o_BUSY		=> v_tx_busy,
			i_DATA		=> v_tx_data,
			o_TX_LINE	=> Tx
		);

	-- pengirim frame balasan selebar W bit
	u_frame_tx : frameTxNbit
		generic map (W => W)
		port map (
			Res		=> v_res,
			Clk		=> Clk,
			Send	=> v_send,
			Ok		=> v_ok,
			Xn		=> v_xn,
			Yn		=> v_yn,
			Zn		=> v_zn,
			TxBusy	=> v_tx_busy,
			TxStart	=> v_ftx_start,
			TxData	=> v_ftx_data,
			Busy	=> v_frame_busy,
			ZDone	=> v_zdone
		);

	-- pengirim frame waktu 10 byte (T1 dan T2)
	u_time_tx : timeTx
		port map (
			Res		=> v_res,
			Clk		=> Clk,
			Send	=> v_time_send,
			T1		=> v_t1,
			T2		=> v_t2,
			TxBusy	=> v_tx_busy,
			TxStart	=> v_ttx_start,
			TxData	=> v_ttx_data,
			Busy	=> v_time_busy
		);

	-- penghitung pewaktu T1 (32 bit, clock 50 MHz)
	u_t1_counter : counterNbit
		generic map (W => 32)
		port map (En => r_t1_run, Res => v_t1_res, Clk => Clk, Count => v_t1);

	-- penghitung pewaktu T2 (32 bit, clock 50 MHz)
	u_t2_counter : counterNbit
		generic map (W => 32)
		port map (En => r_t2_run, Res => v_t2_res, Clk => Clk, Count => v_t2);

	-- pengendali FSM CORDIC 2 siklus per iterasi untuk W iterasi
	u_FSM : cordicFsmNbit
		generic map (W => W)
		port map (
			Start	=> v_rx_start,
			K		=> v_k_counter,
			Res		=> v_res,
			Clk		=> Clk,
			Load	=> v_load,
			En		=> v_en,
			KClr	=> v_kclr,
			KInc	=> v_kinc,
			Done	=> v_done
		);

	-- penghitung langkah iterasi k (7 bit, 0 sampai W-1)
	u_counter : counterNbit
		generic map (W => 7)
		port map (En => v_kinc, Res => v_cnt_res, Clk => Clk, Count => v_k_counter);

	-- datapath CORDIC hiperbolik selebar W bit
	u_datapath : cordicDatapathNbit
		generic map (W => W)
		port map (
			En		=> v_en,
			Res		=> v_res,
			Clk		=> Clk,
			Load	=> v_load,
			Mode	=> v_mode,
			K		=> v_k_counter,
			X0		=> v_x0,
			Y0		=> v_y0,
			Z0		=> v_z0,
			Xn		=> v_xn,
			Yn		=> v_yn,
			Zn		=> v_zn
		);

	-- reset counter k: reset global atau KClr dari FSM (state IDLE).
	v_cnt_res <= v_res or v_kclr;

	-- kirim balasan saat FSM selesai (frame OK) atau saat frame rusak (FSM tidak jalan).
	v_send <= v_done or v_bad;

	-- Ok = 0 hanya pada pulsa Bad; saat Done, v_bad = 0 sehingga Ok = 1.
	v_ok <= not v_bad;

	-- penahan LED: pulsa Done, Start, Bad hanya 1 clock, jadi disimpan agar terlihat.
	p_led : process (Clk)
	begin
		-- pada sisi naik clock, perbarui penahan.
		if (rising_edge(Clk)) then
			-- reset: semua LED padam.
			if (v_res = '1') then
				r_led_ok <= '0';
				r_led_done <= '0';
				r_led_bad <= '0';
			-- tidak reset: perbarui flag LED sesuai pulsa status.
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

	-- uart_tx dipakai bergantian oleh frameTxNbit dan timeTx: pulsa start digabung.
	v_tx_start <= v_ftx_start or v_ttx_start;

	-- data uart_tx: dari timeTx saat frame waktu dikirim, selain itu dari frameTxNbit.
	v_tx_data <= v_ttx_data when (v_time_busy = '1') else v_ftx_data;

	-- T1 mulai di bit pertama frame permintaan: uart_rx mulai menerima byte saat frameRxNbit diam.
	v_t1_begin <= '1' when (v_rx_busy = '1' and r_busy_prev /= '1' and v_active = '0') else '0';

	-- reset counter T1: reset global atau awal frame permintaan baru.
	v_t1_res <= v_res or v_t1_begin;

	-- reset counter T2: reset global atau Start dari frameRxNbit (awal kerja FSM).
	v_t2_res <= v_res or v_rx_start;

	-- frame waktu dikirim saat frameTxNbit selesai mengirim frame hasil OK (Busy turun).
	v_time_send <= '1' when (r_fbusy_prev = '1' and v_frame_busy = '0' and r_ok_frame = '1') else '0';

	-- kendali T1 dan T2: T1 jalan dari awal frame sampai ZDone, T2 jalan dari Start sampai Done.
	p_time : process (Clk)
	begin
		-- pada sisi naik clock, perbarui penanda pewaktu.
		if (rising_edge(Clk)) then
			-- simpan v_rx_busy dan v_frame_busy untuk deteksi sisi.
			r_busy_prev <= v_rx_busy;
			r_fbusy_prev <= v_frame_busy;
			-- reset: semua berhenti.
			if (v_res = '1') then
				r_t1_run <= '0';
				r_t2_run <= '0';
				r_ok_frame <= '0';
			-- tidak reset: kendalikan penanda T1, T2, dan r_ok_frame.
			else
				-- awal frame permintaan: T1 mulai menghitung. Byte data terakhir selesai: T1 berhenti.
				if (v_t1_begin = '1') then
					r_t1_run <= '1';
				elsif (v_zdone = '1') then
					r_t1_run <= '0';
				end if;
				-- Start dari frameRxNbit: T2 mulai menghitung. Done dari FSM: T2 berhenti.
				if (v_rx_start = '1') then
					r_t2_run <= '1';
				elsif (v_done = '1') then
					r_t2_run <= '0';
				end if;
				-- Send ke frameTxNbit: ingat apakah frame hasil yang dikirim adalah OK.
				if (v_send = '1') then
					r_ok_frame <= v_ok;
				end if;
			end if;
		end if;
	end process;

	-- hubungkan penahan LED OK ke luaran.
	LedOk <= r_led_ok;
	-- hubungkan penahan LED Done ke luaran.
	LedDone <= r_led_done;
	-- hubungkan penahan LED Bad ke luaran.
	LedBad <= r_led_bad;
end rtl;
