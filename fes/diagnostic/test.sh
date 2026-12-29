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
python3 -B "$jt/fes/diagnostic/make_audio.py" "$work"
for mra in "FES CPS-1 Diagnostic.mra" "FES CPS-1.5 Diagnostic.mra" "FES FM Check.mra" "FES OKI Check.mra"; do
    cmp "$jt/fes/diagnostic/$mra" "$work/$mra"
done
python3 -B "$jt/fes/diagnostic/make_s16b.py" "$work" --hex
cmp "$jt/fes/diagnostic/FES System 16B RAM Check.mra" "$work/FES System 16B RAM Check.mra"

for n in 1 15; do
    cd "$jt/fes/ports/mister.jtcps$n"
    obj="$work/cps$n"
    mkdir "$obj"
    cp "$work/OWNER" "$obj/"
    rom=diagnostic.hex
    if [[ $n == 15 ]]; then rom=diagnostic15.hex; fi
    echo "JTCPS$n controller diagnostic"
    bash "$jt/fes/sim/build.sh" "$sys" "$obj" "$jt/fes/diagnostic/diagnostic_tb.sv" \
        "$fes/sources/misteross/cores/fes-common/sim/sdram/fes_sdram_chip.v"
    timeout 600 stdbuf -oL "$obj/Vdiagnostic_tb" +ROM="$work/$rom" "${@:3}"
done

echo 'System 16B work RAM test'
cd "$jt/fes/ports/mister.jts16b"
obj="$work/s16b"
mkdir "$obj"
cp "$work/OWNER" "$obj/"
bash "$jt/fes/sim/build.sh" "$sys" "$obj" "$jt/fes/diagnostic/ramcheck_tb.sv" \
    "$fes/sources/misteross/cores/fes-common/sim/sdram/fes_sdram_chip.v"
timeout 300 stdbuf -oL "$obj/Vramcheck_tb" +ROM="$work/ramcheck.hex"
