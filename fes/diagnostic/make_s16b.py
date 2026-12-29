#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build a standalone System 16B work RAM test for the native shell."""

import argparse
from hashlib import md5
from pathlib import Path
import struct


def program():
    words = [
        0x13fc, 0x0040, 0x00e0, 0x003b,  # MOVE.B #$40,$E0003B  palette base
        0x13fc, 0x00a0, 0x00e0, 0x002f,  # MOVE.B #$A0,$E0002F  work RAM base
        0x207c, 0x00a0, 0,  # MOVEA.L #$A00000,A0
        0x303c, 0x1fff,  # MOVE.W #8191,D0
        0x30c0, 0x51c8, 0xfffc,  # MOVE.W D0,(A0)+ / DBRA D0,fill
        0x207c, 0x00a0, 0,  # MOVEA.L #$A00000,A0
        0x303c, 0x1fff,  # MOVE.W #8191,D0
        0xb058, 0x66fe,  # CMP.W (A0)+,D0 / BNE.S * (fail stop)
        0x51c8, 0xfffa,  # DBRA D0,check
        0x207c, 0x0040, 0,  # MOVEA.L #$400000,A0
        0x303c, 0x07ff,  # MOVE.W #2047,D0
        0x30fc, 0x00f0, 0x51c8, 0xfffa,  # MOVE.W #$F0,(A0)+ / DBRA D0,paint
        0x60fe,  # BRA.S * (complete)
    ]
    rom = bytearray(2048)
    rom[24] = 0x40  # System 16B synthetic board configuration
    struct.pack_into('<2H2H', rom, 32, 0xff, 0xfffc, 0, 0x100)
    struct.pack_into(f'<{len(words)}H', rom, 32 + 0x100, *words)
    return rom


def build(dest, sim):
    rom = program()
    rows = "\n".join("      " + rom[n:n + 32].hex(" ") for n in range(0, len(rom), 32))
    xml = f"""<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
<!-- Original work RAM probe. Source: fes/diagnostic/make_s16b.py -->
<misterromdescription>
  <name>FES System 16B RAM Check</name>
  <setname>fesram16</setname>
  <rbf>JTS16B</rbf>
  <rotation>horizontal</rotation>
  <rom index="0" asm_md5="{md5(rom, usedforsecurity=False).hexdigest()}">
    <part>
{rows}
    </part>
  </rom>
  <rom index="1"><part>00 5e</part></rom>
  <rom index="254"><part>ff fd</part></rom>
</misterromdescription>
"""
    (dest / "FES System 16B RAM Check.mra").write_text(xml, encoding="ascii", newline="\n")
    if sim:
        (dest / "ramcheck.hex").write_text(rom.hex("\n") + "\n", encoding="ascii", newline="\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="existing output directory")
    parser.add_argument("--hex", action="store_true", help="also save the simulated index 0 bytes")
    args = parser.parse_args()
    build(args.directory, args.hex)
