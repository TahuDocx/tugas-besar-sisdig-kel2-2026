-- Library
library ieee;
use ieee.std_logic_1164.all;
use work.frameConst.all;

-- Define entity
entity frameRxNbit is
	generic	(
				W		:				positive := 16						-- lebar kata dalam bit (16 sampai 128, kelipatan 8)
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
				Active	:		out		std_logic							-- 1 selama frame sedang diterima (header sudah diterima, belum selesai atau timeout)
				);
end frameRxNbit;

-- Define architecture
architecture rtl of frameRxNbit is
	-- jumlah byte per kata data.
	constant W_BYTES	:	integer := W / 8;
	-- panjang frame permintaan: header + 3 kata W-bit + checksum.
	constant FRAME_LEN	:	integer := 3 * W_BYTES + 2;
	-- indeks byte terakhir (byte checksum).
	constant LAST_IDX	:	integer := FRAME_LEN - 1;

	-- indeks byte frame yang sedang diterima (0 = diam, menunggu header).
	signal v_index		:	integer range 0 to LAST_IDX := 0;
	-- XOR berjalan dari byte 0 sampai byte yang terakhir diterima.
	signal v_xor		:	std_logic_vector (7 downto 0) := (others => '0');
	-- hitungan clock sejak byte terakhir, untuk batas diam.
	signal v_timeout	:	integer range 0 to TIMEOUT_CLKS := 0;
	-- mode dari header frame yang sedang diterima (belum dipublikasikan).
	signal v_mode_sh	:	std_logic := '0';
	-- register bayangan X0, Y0, Z0 untuk frame yang sedang diterima.
	signal v_x_sh		:	std_logic_vector (W - 1 downto 0) := (others => '0');
	signal v_y_sh		:	std_logic_vector (W - 1 downto 0) := (others => '0');
	signal v_z_sh		:	std_logic_vector (W - 1 downto 0) := (others => '0');
	-- register keluaran, berubah hanya saat frame valid.
	signal v_x0			:	std_logic_vector (W - 1 downto 0) := (others => '0');
	signal v_y0			:	std_logic_vector (W - 1 downto 0) := (others => '0');
	signal v_z0			:	std_logic_vector (W - 1 downto 0) := (others => '0');
	signal v_mode		:	std_logic := '0';
	-- pulsa satu clock untuk Start dan Bad.
	signal v_start		:	std_logic := '0';
	signal v_bad		:	std_logic := '0';
begin
	-- pastikan lebar kata 16 sampai 128 bit kelipatan 8.
	assert (W >= 16 and W <= 128 and (W mod 8) = 0)
		report "frameRxNbit: W harus 16 sampai 128, kelipatan 8"
		severity failure;

	-- penerima frame: menyusun FRAME_LEN byte dari uart_rx, memeriksa checksum, lalu mengeluarkan Start atau Bad.
	p_frame	:	process (Clk)
	begin
		-- pada sisi naik clock, perbarui keadaan.
		if (rising_edge(Clk)) then
			-- reset sinkron: semua kembali ke keadaan awal tanpa pulsa.
			if (Res = '1') then
				v_index <= 0;
				v_xor <= (others => '0');
				v_timeout <= 0;
				v_mode_sh <= '0';
				v_x_sh <= (others => '0');
				v_y_sh <= (others => '0');
				v_z_sh <= (others => '0');
				v_x0 <= (others => '0');
				v_y0 <= (others => '0');
				v_z0 <= (others => '0');
				v_mode <= '0';
				v_start <= '0';
				v_bad <= '0';
			-- tidak sedang reset: proses byte masuk atau hitung batas diam.
			else
				-- pulsa Start dan Bad nol kecuali di-set di bawah.
				v_start <= '0';
				v_bad <= '0';
				-- ada byte baru dari uart_rx: proses menurut indeks, hitungan diam dikosongkan.
				if (RxValid = '1') then
					v_timeout <= 0;
					-- indeks 0 (diam): terima hanya header yang dikenal.
					if (v_index = 0) then
						-- header rotasi: mode 0, mulai XOR, lanjut ke byte 1.
						if (RxByte = HDR_ROTATION) then
							v_mode_sh <= '0';
							v_xor <= RxByte;
							v_index <= 1;
						-- header vektor: mode 1, mulai XOR, lanjut ke byte 1.
						elsif (RxByte = HDR_VECTORING) then
							v_mode_sh <= '1';
							v_xor <= RxByte;
							v_index <= 1;
						end if;
					-- indeks terakhir: byte checksum, bandingkan dengan XOR berjalan.
					elsif (v_index = LAST_IDX) then
						-- checksum benar: salin bayangan ke keluaran dan pulsakan Start.
						if (RxByte = v_xor) then
							v_x0 <= v_x_sh;
							v_y0 <= v_y_sh;
							v_z0 <= v_z_sh;
							v_mode <= v_mode_sh;
							v_start <= '1';
						-- checksum salah: pulsakan Bad, keluaran tidak berubah.
						else
							v_bad <= '1';
						end if;
						v_index <= 0;
					-- indeks data: geser byte masuk ke register bayangan (byte tinggi dulu) dan XOR-kan.
					else
						v_xor <= v_xor xor RxByte;
						v_index <= v_index + 1;
						-- indeks 1 .. W_BYTES: isi byte X0 dari tinggi ke rendah.
						if (v_index <= W_BYTES) then
							v_x_sh <= v_x_sh(W - 9 downto 0) & RxByte;
						-- indeks W_BYTES + 1 .. 2 * W_BYTES: isi byte Y0 dari tinggi ke rendah.
						elsif (v_index <= 2 * W_BYTES) then
							v_y_sh <= v_y_sh(W - 9 downto 0) & RxByte;
						-- indeks 2 * W_BYTES + 1 .. 3 * W_BYTES: isi byte Z0 dari tinggi ke rendah.
						else
							v_z_sh <= v_z_sh(W - 9 downto 0) & RxByte;
						end if;
					end if;
				-- tidak ada byte baru dan frame belum selesai: hitung waktu diam.
				elsif (v_index /= 0) then
					-- batas diam tercapai: buang frame sebagian tanpa pulsa Bad.
					if (v_timeout = TIMEOUT_CLKS) then
						v_index <= 0;
						v_timeout <= 0;
					-- belum mencapai batas: tambah hitungan.
					else
						v_timeout <= v_timeout + 1;
					end if;
				end if;
			end if;
		end if;
	end process;

	-- keluarkan X0 dari register keluaran.
	X0 <= v_x0;
	-- keluarkan Y0 dari register keluaran.
	Y0 <= v_y0;
	-- keluarkan Z0 dari register keluaran.
	Z0 <= v_z0;
	-- keluarkan Mode dari register keluaran.
	Mode <= v_mode;
	-- keluarkan pulsa Start.
	Start <= v_start;
	-- keluarkan pulsa Bad.
	Bad <= v_bad;
	-- Active: 1 bila indeks byte bukan 0 (frame sedang diterima).
	Active <= '1' when (v_index /= 0) else '0';
end rtl;
