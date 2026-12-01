-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.frameConst.all;

-- Define entity
entity timeTx is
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
end timeTx;

-- Define architecture
architecture rtl of timeTx is
	-- keadaan pengirim: diam, beri pulsa start, tunggu TxBusy naik, tunggu TxBusy turun.
	type t_state is (S_IDLE, S_START, S_WAIT_HI, S_WAIT_LO);
	-- tempat 10 byte frame waktu yang sudah dikunci saat Send.
	type t_frame is array (0 to TIME_FRAME_LEN - 1) of std_logic_vector (7 downto 0);
	signal v_state		:	t_state := S_IDLE;
	-- 10 byte frame waktu.
	signal v_buf		:	t_frame := (others => (others => '0'));
	-- indeks byte yang sedang dikirim.
	signal v_index		:	integer range 0 to TIME_FRAME_LEN - 1 := 0;
	-- register keluaran ke uart_tx dan penanda sibuk.
	signal v_tx_start	:	std_logic := '0';
	signal v_tx_data	:	std_logic_vector (7 downto 0) := (others => '0');
	signal v_busy		:	std_logic := '0';
begin
	-- pengirim frame: kunci 10 byte saat Send, lalu kirim satu per satu dengan handshake ke uart_tx.
	p_frame	:	process (Clk)
	begin
		-- pada sisi naik clock, perbarui keadaan.
		if (rising_edge(Clk)) then
			-- reset sinkron: diam, tidak sibuk, tanpa pulsa start.
			if (Res = '1') then
				v_state <= S_IDLE;
				v_buf <= (others => (others => '0'));
				v_index <= 0;
				v_tx_start <= '0';
				v_tx_data <= (others => '0');
				v_busy <= '0';
			else
				-- pulsa TxStart nol kecuali di-set di keadaan S_START.
				v_tx_start <= '0';
				-- pilih perilaku menurut keadaan.
				case v_state is
					-- diam: Send mengunci frame dan mulai mengirim.
					when S_IDLE =>
						-- Send aktif: bangun 10 byte (header, T1, T2, checksum XOR byte 0..8).
						if (Send = '1') then
							v_buf(0) <= HDR_TIME;
							v_buf(1) <= T1 (31 downto 24);
							v_buf(2) <= T1 (23 downto 16);
							v_buf(3) <= T1 (15 downto 8);
							v_buf(4) <= T1 (7 downto 0);
							v_buf(5) <= T2 (31 downto 24);
							v_buf(6) <= T2 (23 downto 16);
							v_buf(7) <= T2 (15 downto 8);
							v_buf(8) <= T2 (7 downto 0);
							v_buf(9) <= HDR_TIME xor T1 (31 downto 24) xor T1 (23 downto 16)
										xor T1 (15 downto 8) xor T1 (7 downto 0)
										xor T2 (31 downto 24) xor T2 (23 downto 16)
										xor T2 (15 downto 8) xor T2 (7 downto 0);
							v_index <= 0;
							v_busy <= '1';
							v_state <= S_START;
						end if;
					-- pasang byte ke TxData dan beri pulsa TxStart satu clock.
					when S_START =>
						v_tx_data <= v_buf(v_index);
						v_tx_start <= '1';
						v_state <= S_WAIT_HI;
					-- tunggu uart_tx menaikkan TxBusy (tanda byte diterima).
					when S_WAIT_HI =>
						-- TxBusy sudah '1': pindah menunggu byte selesai.
						if (TxBusy = '1') then
							v_state <= S_WAIT_LO;
						end if;
					-- tunggu TxBusy turun (byte selesai dikirim).
					when S_WAIT_LO =>
						-- TxBusy sudah '0': kirim byte berikutnya atau selesai.
						if (TxBusy = '0') then
							-- byte terakhir selesai: bebaskan Busy dan kembali diam.
							if (v_index = TIME_FRAME_LEN - 1) then
								v_busy <= '0';
								v_state <= S_IDLE;
							-- masih ada byte: lanjut ke indeks berikutnya.
							else
								v_index <= v_index + 1;
								v_state <= S_START;
							end if;
						end if;
				end case;
			end if;
		end if;
	end process;

	-- keluarkan pulsa TxStart ke uart_tx.
	TxStart <= v_tx_start;
	-- keluarkan byte yang dikirim ke uart_tx.
	TxData <= v_tx_data;
	-- keluarkan penanda sibuk.
	Busy <= v_busy;
end rtl;
