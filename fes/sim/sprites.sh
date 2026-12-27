#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
jt=$(cd "$(dirname "$0")/../.." && pwd)
work=$(realpath "${1:?pass the transfer simulation work directory}")
obj="$work/sprites"
mkdir "$obj"
cp "$work/OWNER" "$obj/"
cd "$jt/fes/ports/mister.jtcps2"
cmp jtcps1_obj_line.v ../mister.jtcps1/jtcps1_obj_line.v
cmp jtcps1_obj_line.v ../mister.jtcps15/jtcps1_obj_line.v

# Only rename the original modules. Both sides use the project's RAM wrappers.
sed 's/^module jtcps1_obj_line/module upstream_line/' \
    "$jt/cores/cps1/hdl/jtcps1_obj_line.v" > "$obj/upstream_line.v"
sed 's/^module jtcps2_objram/module upstream_objram/' \
    "$jt/cores/cps2/hdl/jtcps2_objram.v" > "$obj/upstream_objram.v"
verilator --binary --timing -j 2 --Mdir "$obj" --top-module sprites_tb \
    jtframe_dual{,wr}_ram{,16}.v jtcps1_obj_line.v jtcps2_objram.v jtcps2_obj_frame.v \
    "$obj"/upstream_{line,objram}.v "$jt/fes/sim/sprites_tb.sv" \
    >"$obj/build.log" 2>&1 || { tail -30 "$obj/build.log"; exit 1; }
timeout 30 "$obj/Vsprites_tb"
