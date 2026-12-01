-- Library
library ieee;
use ieee.std_logic_1164.all;
use work.uartConst.all;

-- Define package
-- konstanta format frame UART laptop <-> DE1 untuk lebar kata generik W bit.
-- kompilasi setelah uartConst.vhd dan sebelum frameRxNbit.vhd / frameTxNbit.vhd / timeTx.vhd.
package frameConst is
	-- panjang frame baku 16-bit (8 byte); untuk lebar generik W bit, panjang frame = 3 * (W / 8) + 2.
	constant FRAME_LEN		:	integer := 8;
	-- header permintaan: mode rotasi (Mode = 0).
	constant HDR_ROTATION	:	std_logic_vector (7 downto 0) := x"A0";
	-- header permintaan: mode vektor (Mode = 1).
	constant HDR_VECTORING	:	std_logic_vector (7 downto 0) := x"A1";
	-- header balasan: hasil Xn, Yn, Zn valid.
	constant HDR_OK			:	std_logic_vector (7 downto 0) := x"B0";
	-- header balasan: checksum permintaan salah, isi data nol.
	constant HDR_BAD		:	std_logic_vector (7 downto 0) := x"BE";
	-- header frame waktu: T1 dan T2 (32 bit tiap satu, dalam clock 50 MHz), dikirim setelah balasan OK.
	constant HDR_TIME		:	std_logic_vector (7 downto 0) := x"B1";
	-- panjang frame waktu: header + T1 (4 byte) + T2 (4 byte) + checksum.
	constant TIME_FRAME_LEN	:	integer := 10;
	-- batas diam: frame belum lengkap dibuang setelah 2 byte tanpa data (2 x 10 bit 8N1).
	constant TIMEOUT_CLKS	:	integer := 2 * 10 * CLKS_PER_BIT;
end frameConst;
