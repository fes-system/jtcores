#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
jt=$(cd "$(dirname "$0")/../.." && pwd)
fes=$(cd "${1:?pass the FES checkout}" && pwd)
sys="$fes/sources/misteross/boards/de25nano/mister_shell"
work=$(realpath "$(mktemp -d "${2:-/tmp}/jtframe-diagnostic.XXXXXX")")
printf 'owner: FES JTFRAME / diagnostic simulation\npurpose: Verilator build\nexpires: %s\n' "$(date -u +%F)" > "$work/OWNER"
echo "Diagnostic simulation in $work"
python3 "$jt/fes/diagnostic/make_rom.py" "$work" --hex
mra="FES CPS-1 Diagnostic.mra"
cmp "$jt/fes/diagnostic/$mra" "$work/$mra"
python3 -B "$jt/fes/diagnostic/make_audio.py" "$work"
for mra in "FES FM Check.mra" "FES OKI Check.mra"; do
    cmp "$jt/fes/diagnostic/$mra" "$work/$mra"
done
cd "$jt/fes/ports/mister.jtcps1"
obj="$work/cps1"
mkdir "$obj"
cp "$work/OWNER" "$obj/"
bash "$jt/fes/sim/build.sh" "$sys" "$obj" "$jt/fes/diagnostic/diagnostic_tb.sv" \
    "$fes/sources/misteross/cores/fes-common/sim/sdram/fes_sdram_chip.v"
timeout 600 stdbuf -oL "$obj/Vdiagnostic_tb" +ROM="$work/diagnostic.hex" "${@:3}"
