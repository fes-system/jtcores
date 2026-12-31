#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build from a generated project, with upstream's simulation models for the
# mixed-language Z80 and FX68K. The caller runs the test in that same project.
set -euo pipefail
jt=$(cd "$(dirname "$0")/../.." && pwd)
sys=$1
obj=$2
bench=$3
top=$(basename "$bench" .sv)
shift 3
mapfile -t defines < <(cut -d'"' -f2 jtframe_emu.qsf | sed 's/^/-D/')
mapfile -t files < <(awk '$3=="VERILOG_FILE"||$3=="SYSTEMVERILOG_FILE"{print $4}' files.qip | grep -vE '^(fx68k|uaddrPla)')
if grep -q '"S16=1"' jtframe_emu.qsf; then
    files+=("$jt/modules/jtframe/hdl/cpu/t48/t48_core.v" "$jt/modules/jtframe/hdl/cpu/t8243/t8243_sync_notri.v")
fi
verilator --binary --timing -DFES_JTFRAME_SIM -j 4 -UVERILATOR --timescale 1ps/1ps -Wno-fatal \
    --Mdir "$obj" --top-module "$top" -I. -I"$sys" -I"$jt/fes/sim" "${defines[@]}" "${files[@]}" \
    "$sys"/sys/{altddio_out_cell.v,fes_sdram_capture.v,arcade_video.v,hps_io.sv} \
    "$sys"/{fes_mister_file_burst,fes_mister_hps_link}.v \
    "$jt"/modules/fx68k/hdl/verilator/*.sv "$jt"/modules/jtframe/hdl/cpu/t80/T80s.v \
    "$jt"/fes/sim/pll.sv "$@" "$bench" >"$obj/build.log" 2>&1 || { tail -30 "$obj/build.log"; exit 1; }
