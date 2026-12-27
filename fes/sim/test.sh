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
    bash "$jt/fes/sim/build.sh" "$sys" "$obj" "$jt/fes/sim/transfer_tb.sv"
    echo "CPS-$n"
    timeout 180 stdbuf -oL "$obj/Vtransfer_tb"
done

# Both exports carry the same CPU RTL. Check the actual synthesis ROM once.
for file in fx68k.sv nanorom.mem; do
    cmp "$jt/fes/ports/mister.jtcps1/$file" "$jt/fes/ports/mister.jtcps2/$file"
done
obj="$work/nano"
mkdir "$obj"
cp "$work/OWNER" "$obj/"
verilator --binary --timing -j 4 --Mdir "$obj" --top-module nano_tb fx68k.sv "$jt/fes/sim/nano_tb.sv" \
    >"$obj/build.log" 2>&1 || { tail -30 "$obj/build.log"; exit 1; }
timeout 30 "$obj/Vnano_tb"

bash "$jt/fes/sim/sprites.sh" "$work"
bash "$jt/fes/sim/pole.sh" "$work"
