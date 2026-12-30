#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Exercise the CPS and System 16B controllers against the FES board model.
set -euo pipefail
sdram=$(cd "$(dirname "$0")" && pwd)
jt=$(cd "$sdram/../.." && pwd)
oss=$(cd "${1:?pass the FES checkout}/sources/misteross" && pwd)
work=$(mktemp -d "${2:-/tmp}/jtframe-sdram.XXXXXX")
printf 'owner: JTFRAME / FES SDRAM test\npurpose: Verilator build\nexpires: %s\n' "$(date -u +%F)" > "$work/OWNER"
echo "SDRAM simulation in $work"
cd "$work"
hdl=modules/jtframe/hdl
mkdir -p "$hdl/sdram"
cp "$jt/$hdl/sdram"/jtframe_sdram64*.v "$hdl/sdram/"
patch -p1 < "$sdram/de25.patch"
for width in 22 23; do
    mkdir "obj-$width"
    cp OWNER "obj-$width/"
    verilator --binary --timing -j 4 -UVERILATOR --timescale 1ps/1ps \
        --Mdir "obj-$width" --top-module sdram_tb -GAW="$width" \
        -DJTFRAME_SDRAM96 -DJTFRAME_180SHIFT=1 -DJTFRAME_SHIFT=1 \
        -DJTFRAME_BA0_AUTOPRECH=1 -DJTFRAME_BA0_LEN=64 \
        -DJTFRAME_BA2_LEN=64 -DJTFRAME_BA3_LEN=64 \
        "$oss/cores/fes-common/sim/sdram/fes_sdram_chip.v" \
        "$oss/boards/de25nano/mister_shell/sys/fes_sdram_capture.v" \
        "$jt/$hdl/jtframe_board_sdram.v" "$hdl/sdram"/jtframe_sdram64*.v \
        "$sdram/sdram_tb.sv"
    timeout 90 "obj-$width/Vsdram_tb"
done

# System 16B runs at 50.347 MHz
# and requests 32-bit bursts from all four banks.
project="$jt/fes/ports/mister.jts16b"
mapfile -t refresh < <(awk -F'"' '$2 ~ /^JTFRAME_RFSH_[MN]=/ {print "-D" $2}' "$project/jtframe_emu.qsf")
test "${#refresh[@]}" = 2
mkdir obj-s16b
cp OWNER obj-s16b/
verilator --binary --timing -j 4 -UVERILATOR --timescale 1ps/1ps \
    --Mdir obj-s16b --top-module sdram_tb -GAW=22 -DS16B \
    "${refresh[@]}" -DJTFRAME_SHIFT=1 -DJTFRAME_180SHIFT=0 \
    "$oss/cores/fes-common/sim/sdram/fes_sdram_chip.v" \
    "$oss/boards/de25nano/mister_shell/sys/fes_sdram_capture.v" \
    -I"$project" "$sdram/s16b_raster.sv" \
    "$project"/{jts16_char,jtframe_dual_ram16,jtframe_dual_ram,jtframe_blank,jtframe_sh}.v \
    "$project"/{jtframe_rom_3slots,jtframe_ramslot_ctrl,jtframe_romrq,jtframe_romrq_bcache}.v \
    "$project/jtframe_board_sdram.v" "$project"/jtframe_sdram64*.v "$sdram/sdram_tb.sv"
timeout 90 obj-s16b/Vsdram_tb
timeout 90 obj-s16b/Vsdram_tb +late
