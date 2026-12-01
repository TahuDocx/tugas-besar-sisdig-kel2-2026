-- Library
library ieee;
use ieee.std_logic_1164.all;
use work.frameConst.all;

-- Define entity
entity frameTxNbit is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit (16 sampai 128, kelipatan 8)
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
				Busy	:		out		std_logic;							-- 1 selama frame dikirim (dari Send sampai byte terakhir selesai)
				ZDone	:		out		std_logic							-- pulsa 1 clock: byte data terakhir (byte rendah Zn) selesai dikirim
				);
end frameTxNbit;

-- Define architecture
architecture rtl of frameTxNbit is
	-- jumlah byte per kata data.
	constant W_BYTES	:	integer := W / 8;
	-- panjang frame balasan: header + 3 kata W-bit + checksum.
	constant FRAME_LEN	:	integer := 3 * W_BYTES + 2;
	-- indeks byte data terakhir (byte terendah Zn).
	constant Z_LAST_IDX	:	integer := 3 * W_BYTES;
	-- indeks byte terakhir (byte checksum).
	constant LAST_IDX	:	integer := FRAME_LEN - 1;

	-- keadaan pengirim: diam, beri pulsa start, tunggu TxBusy naik, tunggu TxBusy turun.
	type t_state is (S_IDLE, S_START, S_WAIT_HI, S_WAIT_LO);
	-- tempat FRAME_LEN byte frame balasan yang sudah dikunci saat Send.
	type t_frame is array (0 to LAST_IDX) of std_logic_vector (7 downto 0);
	signal v_state		:	t_state := S_IDLE;
	-- isi byte frame balasan.
	signal v_buf		:	t_frame := (others => (others => '0'));
	-- indeks byte yang sedang dikirim.
	signal v_index		:	integer range 0 to LAST_IDX := 0;
	-- register keluaran ke uart_tx dan penanda sibuk.
	signal v_tx_start	:	std_logic := '0';
	signal v_tx_data	:	std_logic_vector (7 downto 0) := (others => '0');
	signal v_busy		:	std_logic := '0';
	-- pulsa satu clock saat byte data terakhir selesai dikirim.
	signal v_zdone		:	std_logic := '0';
begin
	-- pastikan lebar kata 16 sampai 128 bit kelipatan 8.
	assert (W >= 16 and W <= 128 and (W mod 8) = 0)
		report "frameTxNbit: W harus 16 sampai 128, kelipatan 8"
		severity failure;

	-- pengirim frame: kunci FRAME_LEN byte saat Send, lalu kirim satu per satu dengan handshake ke uart_tx.
	p_frame	:	process (Clk)
		-- variabel bantu untuk menghitung checksum XOR dalam satu clock.
		variable v_xor	:	std_logic_vector (7 downto 0);
		variable v_bx	:	std_logic_vector (7 downto 0);
		variable v_by	:	std_logic_vector (7 downto 0);
		variable v_bz	:	std_logic_vector (7 downto 0);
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
				v_zdone <= '0';
			-- tidak sedang reset: jalankan mesin keadaan pengirim.
			else
				-- pulsa TxStart nol kecuali di-set di keadaan S_START.
				v_tx_start <= '0';
				-- pulsa ZDone nol kecuali di-set di keadaan S_WAIT_LO.
				v_zdone <= '0';
				-- pilih perilaku menurut keadaan.
				case v_state is
					-- diam: Send mengunci frame dan mulai mengirim.
					when S_IDLE =>
						-- Send aktif: bangun FRAME_LEN byte (header, data, checksum XOR).
						if (Send = '1') then
							-- Ok = 1: header HDR_OK dengan Xn, Yn, Zn (byte tinggi dulu).
							if (Ok = '1') then
								v_buf(0) <= HDR_OK;
								v_xor := HDR_OK;
								-- pecah tiap kata menjadi W_BYTES byte dan hitung checksum XOR.
								for i in 0 to W_BYTES - 1 loop
									v_bx := Xn(W - 1 - 8 * i downto W - 8 - 8 * i);
									v_by := Yn(W - 1 - 8 * i downto W - 8 - 8 * i);
									v_bz := Zn(W - 1 - 8 * i downto W - 8 - 8 * i);
									v_buf(1 + i) <= v_bx;
									v_buf(1 + W_BYTES + i) <= v_by;
									v_buf(1 + 2 * W_BYTES + i) <= v_bz;
									v_xor := v_xor xor v_bx xor v_by xor v_bz;
								end loop;
								v_buf(LAST_IDX) <= v_xor;
							-- Ok = 0: header HDR_BAD dengan data nol, checksum sama dengan header.
							else
								v_buf <= (others => (others => '0'));
								v_buf(0) <= HDR_BAD;
								v_buf(LAST_IDX) <= HDR_BAD;
							end if;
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
							-- byte data terakhir (Zn rendah) selesai: pulsakan ZDone.
							if (v_index = Z_LAST_IDX) then
								v_zdone <= '1';
							end if;
							-- byte terakhir selesai: bebaskan Busy dan kembali diam.
							if (v_index = LAST_IDX) then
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
	-- keluarkan pulsa ZDone.
	ZDone <= v_zdone;
end rtl;
