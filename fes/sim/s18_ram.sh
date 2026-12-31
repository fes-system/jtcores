#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
jt=$(cd "$(dirname "$0")/../.." && pwd)
work=$(realpath "${1:?pass the transfer simulation work directory}")
obj="$work/s18-ram"
mkdir "$obj"
cp "$work/OWNER" "$obj/"
cd "$jt/fes/ports/mister.jts18"
verilator --binary --timing -DFES_JTFRAME_SIM -j 2 --Mdir "$obj" --top-module s18_ram_tb \
    jtframe_dual_ram{,16}.v s16b-ram.v "$jt/fes/sim/s18_ram_tb.sv" \
    >"$obj/build.log" 2>&1 || { tail -30 "$obj/build.log"; exit 1; }
timeout 30 "$obj/Vs18_ram_tb"
