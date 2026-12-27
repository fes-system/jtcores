#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
jt=$(cd "$(dirname "$0")/../.." && pwd)
sys=$(cd "${1:?pass the FES checkout}/sources/misteross/boards/de25nano/mister_shell" && pwd)
work=$(realpath "$(mktemp -d "${2:-/tmp}/jtframe-transfer.XXXXXX")")
printf 'owner: FES JTFRAME / transfer simulation\npurpose: Verilator build\nexpires: %s\n' "$(date -u +%F)" > "$work/OWNER"
echo "Transfer simulation in $work"
for n in 1 2; do
    cd "$jt/fes/ports/mister.jtcps$n"
    obj="$work/cps$n"
    mkdir "$obj"
    cp "$work/OWNER" "$obj/"
    mapfile -t defines < <(cut -d'"' -f2 jtframe_emu.qsf | sed 's/^/-D/')
    # Use upstream's simulation models for the mixed-language Z80 and FX68K.
    mapfile -t files < <(awk '$3=="VERILOG_FILE"||$3=="SYSTEMVERILOG_FILE"{print $4}' files.qip | grep -vE '^(fx68k|uaddrPla)')
    verilator --binary --timing -j 4 -UVERILATOR --timescale 1ps/1ps -Wno-fatal \
        --Mdir "$obj" --top-module transfer_tb -I. -I"$sys" "${defines[@]}" "${files[@]}" \
        "$sys"/sys/{altddio_out_cell.v,fes_sdram_capture.v,arcade_video.v,hps_io.sv} \
        "$sys"/{fes_mister_file_burst,fes_mister_hps_link}.v \
        "$jt"/modules/fx68k/hdl/verilator/*.sv "$jt"/modules/jtframe/hdl/cpu/t80/T80s.v \
        "$jt"/fes/sim/{pll,transfer_tb}.sv >"$obj/build.log" 2>&1 || { tail -30 "$obj/build.log"; exit 1; }
    echo "CPS-$n"
    timeout 180 stdbuf -oL "$obj/Vtransfer_tb"
done
