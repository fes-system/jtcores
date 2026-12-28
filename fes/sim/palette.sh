#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
jt=$(cd "$(dirname "$0")/../.." && pwd)
work=$(realpath "${1:?pass the transfer simulation work directory}")
obj="$work/palette"
mkdir "$obj"
cp "$work/OWNER" "$obj/"
cd "$jt/fes/ports/mister.jtcps15"
# The two modules use the same exported RAM, palette ROM and blanking delay.
sed 's/^module jtcps1_pal(/module upstream_pal(/' \
    "$jt/cores/cps1/hdl/jtcps1_pal.v" > "$obj/upstream_pal.v"
verilator --binary --timing -j 2 --Mdir "$obj" --top-module palette_tb \
    jtframe_ram.v jtframe_sh.v jtcps1_pal.v "$obj/upstream_pal.v" "$jt/fes/sim/palette_tb.sv" \
    >"$obj/build.log" 2>&1 || { tail -30 "$obj/build.log"; exit 1; }
timeout 30 "$obj/Vpalette_tb"
