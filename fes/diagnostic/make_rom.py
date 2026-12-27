#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build self-contained JTFRAME CPS-1 and CPS-1.5 I/O tests."""

import argparse
from hashlib import md5
from pathlib import Path
import struct


def program():
    # 68000 reset SSP and PC. Start at $100 past the exception vectors.
    words = [0x00FF, 0xFFFC, 0x0000, 0x0100] + [0] * 124
    words += [
        0x33FC, 0xC15A, 0x00FF, 0x0010,  # MOVE.W #$C15A,$FF0010
        0x0C79, 0xC15A, 0x00FF, 0x0010,  # CMPI.W #$C15A,$FF0010
        0x66FE,                          # BNE.S * (fail)
        0x33FC, 0x0000, 0x0080, 0x0030,  # MOVE.W #0,$800030 (release PPU)
        0x7400,                          # MOVEQ #0,D2 (last colour)
    ]
    loop = len(words)

    def back(op):
        delta = (loop - len(words) - 1) * 2
        assert -128 <= delta < 0
        words.append(op | (delta & 0xFF))

    words += [
        0x3039, 0x0080, 0x0000,          # MOVE.W $800000,D0 (both joysticks)
        0x323C, 0xF0F0,                  # MOVE.W #$F0F0,D1 (green)
        0x0C40, 0xFFFF,                  # CMPI.W #$FFFF,D0 (all released)
        0x6704,                          # BEQ.S system
        0x323C, 0xF00F,                  # MOVE.W #$F00F,D1 (blue)
        0x3039, 0x0080, 0x0018,          # system: MOVE.W $800018,D0
        0x3600,                          # MOVE.W D0,D3
        0x0240, 0x0300,                  # ANDI.W #$0300,D0 (coin 1/2)
        0x0C40, 0x0300,                  # CMPI.W #$0300,D0
        0x6704,                          # BEQ.S start
        0x323C, 0xFFF0,                  # MOVE.W #$FFF0,D1 (yellow)
        0x0243, 0x3000,                  # start: ANDI.W #$3000,D3 (start 1/2)
        0x0C43, 0x3000,                  # CMPI.W #$3000,D3
        0x6704,                          # BEQ.S compare
        0x323C, 0xFF0F,                  # MOVE.W #$FF0F,D1 (magenta)
        0xB441,                          # compare: CMP.W D1,D2
    ]
    back(0x6700)                         # BEQ.S loop
    words += [
        0x3401,                          # MOVE.W D1,D2
        0x33C1, 0x0090, 0x17FE,          # MOVE.W D1,$9017FE (backdrop)
        0x33FC, 0x9000, 0x0080, 0x010A,  # MOVE.W #$9000,$80010A (copy palette)
    ]
    back(0x6000)                         # BRA.S loop
    # Download sends the low byte of each 68000 word first.
    return struct.pack(f"<{len(words)}H", *words).ljust(1024, b"\0")


def build(dest, raw, sim, *, cps15):
    # JTFRAME region offsets are in KiB from the end of the 64-byte header.
    if cps15:
        # All four regions (audio CPU, samples, graphics, firmware) start
        # beyond the download. Only the main CPU needs a program here.
        model, label, stem = "15", "CPS-1.5", "diagnostic15"
        offsets = struct.pack("<4H", 2, 2, 2, 2)
        payload = program()
    else:
        model, label, stem = "1", "CPS-1", "diagnostic"
        offsets = struct.pack("<3H", 1, 2, 2)
        payload = program() + b"\xf3\x76"  # Z80 DI / HALT
    rom = (offsets.ljust(64, b"\0") + payload).ljust(2048, b"\0")
    title = f"FES {label} Diagnostic"
    lines = "\n".join("      " + rom[n:n + 32].hex(" ") for n in range(0, len(rom), 32))
    xml = f"""<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
<!-- Original test ROMs included. Source: fes/diagnostic/make_rom.py -->
<misterromdescription>
  <name>{title}</name>
  <setname>fescps{model}</setname>
  <rbf>JTCPS{model}</rbf>
  <rotation>horizontal</rotation>
  <buttons names="Action,-,-,-,-,-,Start,Coin" default="A,Start,Select"/>
  <rom index="0" asm_md5="{md5(rom, usedforsecurity=False).hexdigest()}">
    <part>
{lines}
    </part>
  </rom>
  <rom index="1"><part>00 72</part></rom>
</misterromdescription>
"""
    (dest / f"{title}.mra").write_text(xml, encoding="ascii", newline="\n")
    if raw:
        (dest / f"{stem}.bin").write_bytes(rom)
    if sim:
        (dest / f"{stem}.hex").write_text(rom.hex("\n") + "\n", encoding="ascii", newline="\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="existing output directory")
    parser.add_argument("--bin", action="store_true", help="also save the raw index 0 download")
    parser.add_argument("--hex", action="store_true", help="also write the simulator's byte stream")
    args = parser.parse_args()
    for cps15 in (False, True):
        build(args.directory, args.bin, args.hex, cps15=cps15)
