#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
jt=$(cd "$(dirname "$0")/../.." && pwd)
work=$(realpath "${1:?pass the transfer simulation work directory}")
obj="$work/pole"
mkdir "$obj"
cp "$work/OWNER" "$obj/"
cd "$jt/fes/ports/mister.jtcps1"
cmp jtframe_pole.v ../mister.jtcps2/jtframe_pole.v
cmp jtframe_pole.v ../mister.jtcps15/jtframe_pole.v
sed 's/^module jtframe_pole/module upstream_pole/' \
    "$jt/modules/jtframe/hdl/sound/jtframe_pole.v" > "$obj/upstream_pole.v"
verilator --binary --timing -j 2 --Mdir "$obj" --top-module pole_tb \
    jtframe_pole.v "$obj/upstream_pole.v" "$jt/fes/sim/pole_tb.sv" \
    >"$obj/build.log" 2>&1 || { tail -30 "$obj/build.log"; exit 1; }
timeout 30 "$obj/Vpole_tb"
