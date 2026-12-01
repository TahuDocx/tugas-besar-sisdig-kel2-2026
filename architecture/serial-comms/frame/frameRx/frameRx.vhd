-- Library
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.frameConst.all;

-- Define entity
entity frameRx is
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
end frameRx;

-- Define architecture
architecture rtl of frameRx is
	-- indeks byte frame yang sedang diterima (0 = diam, menunggu header).
	signal v_index		:	integer range 0 to 7 := 0;
	-- XOR berjalan dari byte 0 sampai byte yang terakhir diterima.
	signal v_xor		:	std_logic_vector (7 downto 0) := (others => '0');
	-- hitungan clock sejak byte terakhir, untuk batas diam.
	signal v_timeout	:	integer range 0 to TIMEOUT_CLKS := 0;
	-- mode dari header frame yang sedang diterima (belum dipublikasikan).
	signal v_mode_sh	:	std_logic := '0';
	-- register bayangan X0, Y0, Z0 untuk frame yang sedang diterima.
	signal v_x_sh		:	std_logic_vector (15 downto 0) := (others => '0');
	signal v_y_sh		:	std_logic_vector (15 downto 0) := (others => '0');
	signal v_z_sh		:	std_logic_vector (15 downto 0) := (others => '0');
	-- register keluaran, berubah hanya saat frame valid.
	signal v_x0			:	std_logic_vector (15 downto 0) := (others => '0');
	signal v_y0			:	std_logic_vector (15 downto 0) := (others => '0');
	signal v_z0			:	std_logic_vector (15 downto 0) := (others => '0');
	signal v_mode		:	std_logic := '0';
	-- pulsa satu clock untuk Start dan Bad.
	signal v_start		:	std_logic := '0';
	signal v_bad		:	std_logic := '0';
begin
	-- penerima frame: menyusun 8 byte dari uart_rx, memeriksa checksum, lalu mengeluarkan Start atau Bad.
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
					-- indeks 7: byte checksum, bandingkan dengan XOR berjalan.
					elsif (v_index = 7) then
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
					-- indeks 1 sampai 6: simpan byte data ke register bayangan dan XOR-kan.
					else
						v_xor <= v_xor xor RxByte;
						v_index <= v_index + 1;
						-- pilih register bayangan menurut indeks.
						case v_index is
							-- byte 1: X0 tinggi.
							when 1 => v_x_sh (15 downto 8) <= RxByte;
							-- byte 2: X0 rendah.
							when 2 => v_x_sh (7 downto 0) <= RxByte;
							-- byte 3: Y0 tinggi.
							when 3 => v_y_sh (15 downto 8) <= RxByte;
							-- byte 4: Y0 rendah.
							when 4 => v_y_sh (7 downto 0) <= RxByte;
							-- byte 5: Z0 tinggi.
							when 5 => v_z_sh (15 downto 8) <= RxByte;
							-- byte 6: Z0 rendah.
							when others => v_z_sh (7 downto 0) <= RxByte;
						end case;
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
