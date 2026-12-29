#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
jt=$(cd "$(dirname "$0")/../.." && pwd)
work=$(realpath "${1:?pass the transfer simulation work directory}")
obj="$work/s16b-ram"
mkdir "$obj"
cp "$work/OWNER" "$obj/"
cd "$jt/fes/ports/mister.jts16b"
verilator --binary --timing -DFES_JTFRAME_SIM -j 2 --Mdir "$obj" --top-module s16b_ram_tb \
    jtframe_dual_ram{,16}.v s16b-ram.v "$jt/fes/sim/s16b_ram_tb.sv" \
    >"$obj/build.log" 2>&1 || { tail -30 "$obj/build.log"; exit 1; }
timeout 30 "$obj/Vs16b_ram_tb"

obj="$work/s16b-readback"
mkdir "$obj"
cp "$work/OWNER" "$obj/"
verilator --binary --timing -j 2 --Mdir "$obj" --top-module s16b_readback_tb \
    s16b-readback.v "$jt/fes/sim/s16b_readback_tb.sv" \
    >"$obj/build.log" 2>&1 || { tail -30 "$obj/build.log"; exit 1; }
timeout 30 "$obj/Vs16b_readback_tb"
