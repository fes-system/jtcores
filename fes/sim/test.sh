#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
jt=$(cd "$(dirname "$0")/../.." && pwd)
sys=$(cd "${1:?pass the FES checkout}/sources/misteross/boards/de25nano/mister_shell" && pwd)
work=$(realpath "$(mktemp -d "${2:-/tmp}/jtframe-transfer.XXXXXX")")
printf 'owner: FES JTFRAME / transfer simulation\npurpose: Verilator build\nexpires: %s\n' "$(date -u +%F)" > "$work/OWNER"
echo "Transfer simulation in $work"
# CPS-1.5 uses the CPS-1 video engine with its own graphics banking table.
cmp "$jt/cores/cps15/hdl/mappers.inc" "$jt/fes/ports/mister.jtcps15/mappers.inc"
for n in cps1 cps15 cps2 s16 s16b s18 outrun harier shanon; do
    cd "$jt/fes/ports/mister.jt$n"
    obj="$work/$n"
    mkdir "$obj"
    cp "$work/OWNER" "$obj/"
    bash "$jt/fes/sim/build.sh" "$sys" "$obj" "$jt/fes/sim/transfer_tb.sv"
    echo "$n"
    timeout 180 stdbuf -oL "$obj/Vtransfer_tb"
done

# All exports carry the same CPU RTL. Check the actual synthesis ROM once.
for file in fx68k.sv nanorom.mem; do
    for n in cps15 cps2 s16 s16b s18 outrun harier shanon; do
        cmp "$jt/fes/ports/mister.jtcps1/$file" "$jt/fes/ports/mister.jt$n/$file"
    done
done
cd "$jt/fes/ports/mister.jtcps1"
obj="$work/nano"
mkdir "$obj"
cp "$work/OWNER" "$obj/"
verilator --binary --timing -j 4 --Mdir "$obj" --top-module nano_tb fx68k.sv "$jt/fes/sim/nano_tb.sv" \
    >"$obj/build.log" 2>&1 || { tail -30 "$obj/build.log"; exit 1; }
timeout 30 "$obj/Vnano_tb"

# The DE25 OutRun store packs 14-bit pixels differently from upstream.
cd "$jt/fes/ports/mister.jtoutrun"
obj="$work/packed-sprites"
mkdir "$obj"
cp "$work/OWNER" "$obj/"
sed 's/module jtframe_lfbuf_bram_ctrl/module reference/' \
    "$jt/modules/jtframe/hdl/video/jtframe_lfbuf_bram_ctrl.v" >"$obj/reference.v"
verilator --binary --timing -j 4 -Wno-fatal --Mdir "$obj" --top-module pack_tb \
    jtframe_ram.v jtframe_ram16.v jtframe_lfbuf_bram_ctrl.v \
    "$obj/reference.v" "$jt/fes/sim/pack_tb.sv" \
    >"$obj/build.log" 2>&1 || { tail -30 "$obj/build.log"; exit 1; }
timeout 60 "$obj/Vpack_tb"

# Exercise the early completion case independently of upstream.
obj="$work/short-lines"
mkdir "$obj"
cp "$work/OWNER" "$obj/"
verilator --binary --timing -j 4 -Wno-fatal --Mdir "$obj" --top-module clear_tb \
    jtframe_ram.v jtframe_lfbuf_bram_ctrl.v "$jt/fes/sim/clear_tb.sv" \
    >"$obj/build.log" 2>&1 || { tail -30 "$obj/build.log"; exit 1; }
timeout 30 "$obj/Vclear_tb"

bash "$jt/fes/sim/s16b_ram.sh" "$work"
bash "$jt/fes/sim/s18_ram.sh" "$work"
bash "$jt/fes/sim/sprites.sh" "$work"
bash "$jt/fes/sim/pole.sh" "$work"
bash "$jt/fes/sim/palette.sh" "$work"
