-- Library
library ieee;
use ieee.std_logic_1164.all;
use work.uartConst.all;

-- Define package
-- konstanta format frame UART laptop <-> DE1 (lihat PLAN-frame-format.md dan serial_codec.py).
-- kompilasi setelah uartConst.vhd dan sebelum frameRx.vhd / frameTx.vhd.
package frameConst is
	-- panjang frame: header + X, Y, Z (masing-masing 2 byte, byte tinggi dulu) + checksum.
	constant FRAME_LEN		:	integer := 8;
	-- header permintaan: mode rotasi (Mode = 0).
	constant HDR_ROTATION	:	std_logic_vector (7 downto 0) := x"A0";
	-- header permintaan: mode vektor (Mode = 1).
	constant HDR_VECTORING	:	std_logic_vector (7 downto 0) := x"A1";
	-- header balasan: hasil Xn, Yn, Zn valid.
	constant HDR_OK			:	std_logic_vector (7 downto 0) := x"B0";
	-- header balasan: checksum permintaan salah, isi data nol.
	constant HDR_BAD		:	std_logic_vector (7 downto 0) := x"BE";
	-- batas diam: frame belum lengkap dibuang setelah 2 byte tanpa data (2 x 10 bit 8N1).
	constant TIMEOUT_CLKS	:	integer := 2 * 10 * CLKS_PER_BIT;
end frameConst;
