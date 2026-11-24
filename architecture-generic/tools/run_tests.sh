#!/usr/bin/env bash
# Compiles architecture-generic/datapath with Questa FSE (VHDL-93) and runs every testbench at
# W = 16, 24, 32. Usage: bash run_tests.sh <empty scratch dir> [<original architecture/ dir>].
# With the second argument it also runs regression16_tb (original 16-bit cordicDatapath vs
# cordicDatapathNbit at W = 16, cycle by cycle). Prints one line per run and a summary;
# exit code 1 if any run lacks PASS or vcom reports a warning/error.
set -u
Q=/c/altera_lite/25.1std/questa_fse/win64
HERE="$(cd "$(dirname "$0")" && pwd)"
D="$HERE/../datapath"
RUN="${1:?give a scratch dir}"
ORIG="${2:-}"
[ -n "$ORIG" ] && ORIG="$(cd "$ORIG" && pwd)"
mkdir -p "$RUN" && cd "$RUN" || exit 1
cp "$D"/golden/golden_W*.txt .
rm -rf work && "$Q/vlib.exe" work > /dev/null

# compile order: package, leaves, top, testbenches
SRC=("$D/lutNbit/lutConstN.vhd" "$D/lutNbit/atanhLutNbit.vhd" "$D/lutNbit/shiftLut.vhd"
     "$D/registerNbit/registerNbit.vhd" "$D/muxNbit2to1/muxNbit2to1.vhd"
     "$D/fullAdderNbit/fullAdderNbit.vhd" "$D/shifterNbit/shifterNbit.vhd"
     "$D/cordicDatapathNbit/cordicDatapathNbit.vhd")
TBS=(registerNbit muxNbit2to1 fullAdderNbit shifterNbit atanhLutNbit shiftLut cordicDatapathNbit)
TBF=("$D/registerNbit/registerNbit_tb.vhd" "$D/muxNbit2to1/muxNbit2to1_tb.vhd"
     "$D/fullAdderNbit/fullAdderNbit_tb.vhd" "$D/shifterNbit/shifterNbit_tb.vhd"
     "$D/lutNbit/atanhLutNbit_tb.vhd" "$D/lutNbit/shiftLut_tb.vhd"
     "$D/cordicDatapathNbit/cordicDatapathNbit_tb.vhd")
out=$("$Q/vcom.exe" -93 -quiet "${SRC[@]}" "${TBF[@]}" 2>&1 | grep -v "vcom-220")
fail=0
if [ -n "$out" ]; then echo "vcom: $out"; fail=1; fi
for tb in "${TBS[@]}"; do
  for w in 16 24 32; do
    res=$("$Q/vsim.exe" -c -gW=$w "work.${tb}_tb" -do "run -all; quit -f" 2>&1 \
          | grep -E "PASS|FAIL|\*\* (Warning|Error)" | head -3 | tr '\n' ' ')
    echo "$tb W=$w: $res"
    case "$res" in *PASS*) case "$res" in *"** Warning"*|*"** Error"*|*FAIL*) fail=1 ;; esac ;;
                   *) fail=1 ;; esac
  done
done

# optional: W = 16 regression against the original 16-bit tree (cordicDatapath vs generic)
if [ -n "$ORIG" ]; then
  O="$ORIG/datapath"
  out=$("$Q/vcom.exe" -93 -quiet "$O/lut16bit4sel/lutConst.vhd" "$O/lut16bit4sel/lut16bit4sel.vhd" \
        "$O/register16bit/register16bit.vhd" "$O/mux16bit2to1/mux16bit2to1.vhd" \
        "$O/fullAdder16bit/fullAdder16bit.vhd" "$O/shifter16bit/shifter16bit.vhd" \
        "$O/cordic_datapath.vhd" "$D/cordicDatapathNbit/regression16_tb.vhd" 2>&1 | grep -v "vcom-220")
  if [ -n "$out" ]; then echo "vcom (regression): $out"; fail=1; fi
  res=$("$Q/vsim.exe" -c work.regression16_tb -do "run -all; quit -f" 2>&1 \
        | grep -E "PASS|FAIL|\*\* (Warning|Error)" | head -3 | tr '\n' ' ')
  echo "regression16 W=16: $res"
  case "$res" in *PASS*) case "$res" in *"** Warning"*|*"** Error"*|*FAIL*) fail=1 ;; esac ;;
                 *) fail=1 ;; esac
fi
[ $fail -eq 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit $fail
