-- Library
-- paket hanya memakai integer, jadi tidak membutuhkan library ieee.

-- Define package
-- konstanta tabel CORDIC hiperbolik generik lebar W, diindeks langkah k = 0-31.
-- tabel induk ATANH_MASTER dalam Q2.30, dibulatkan ke Q2.(W-2) oleh atanhRound.
-- nilai dibangkitkan dari cordic-sim-py/cordic.py (lihat tools/gen_golden.py).
package lutConstN is
	-- tipe tabel 32 entri bilangan bulat.
	type IntArray is array (0 to 31) of integer;

	-- lebar kata tabel induk (Q2.30 berarti 32 bit).
	constant MASTER_WIDTH	:	integer := 32;

	-- atanh(2^-i) per langkah k dalam Q2.30 (round(atanh(2^-i) * 2^30)),
	-- i mengikuti SHIFT_SCHED pada indeks yang sama.
	constant ATANH_MASTER	:	IntArray := (589812981, 274247419, 134923406, 67196451, 67196451, 33565361, 16778582, 8388779, 4194325, 2097155, 1048576, 524288, 262144, 131072, 131072, 65536, 32768, 16384, 8192, 4096, 2048, 1024, 512, 256, 128, 64, 32, 16, 8, 4, 2, 1);

	-- jadwal geser i per langkah k: 1,2,3,4,4,5,...,13,13,14,...,30 (i = 4 dan 13 diulang
	-- agar CORDIC hiperbolik konvergen).
	constant SHIFT_SCHED	:	IntArray := (1, 2, 3, 4, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30);

	-- membulatkan m (Q2.30, m >= 0) ke Q2.(W-2) dengan pembulatan half up.
	-- mengembalikan m jika W = 32, selain itu (m + 2**(SH - 1)) / 2**SH dengan SH = 32 - W.
	function atanhRound (m : integer; W : positive) return integer;
end lutConstN;

-- Define package body
package body lutConstN is
	-- membulatkan m (Q2.30, m >= 0) ke Q2.(W-2) dengan pembulatan half up.
	-- mengembalikan m jika W = 32, selain itu (m + 2**(SH - 1)) / 2**SH dengan SH = 32 - W.
	function atanhRound (m : integer; W : positive) return integer is
		-- jumlah bit pecahan yang dibuang (konstanta, Quartus memberi peringatan bila variabel)
		constant SH	:	integer := MASTER_WIDTH - W;
	begin
		-- W = 32: tidak perlu dibulatkan.
		if (SH = 0) then
			return m;
		end if;
		-- m >= 0, jadi pembagian integer setara floor.
		return (m + 2 ** (SH - 1)) / 2 ** SH;
	end atanhRound;
end lutConstN;
