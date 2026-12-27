# CPS controller diagnostics

## CPS-1 controller diagnostic

Open [FES CPS-1 Diagnostic.mra](FES%20CPS-1%20Diagnostic.mra) from the
arcade library on a DE25 with `mister.jtcps1` installed. It includes all its
data. There are no ZIP files to supply. After startup, hold one control
at a time on either pad, then release it to return to green.

| Control | Screen |
| --- | --- |
| None | Green |
| D-pad or A | Blue |
| Select (coin) | Yellow |
| Start | Magenta |

The 68000 writes `$C15A` to work RAM at `$FF0010` and checks the value.
It then reads both controllers and sets the CPS-1 backdrop colour through
video RAM and palette DMA. A failed RAM check stops before the first colour.
The sound CPU runs only DI and HALT. This test exercises boot, inputs and
the palette path. It does not evaluate game compatibility or audio.

### Reproduce the CPS-1 diagnostic

From the fork root, use Python 3.11 or later to regenerate the MRA.
Add `--bin` for the raw 2,048-byte index 0 download in the same directory.

```sh
python3 fes/diagnostic/make_rom.py fes/diagnostic
```

With a sibling FES checkout, Verilator 5 and a C++ compiler, run the
simulation from the same directory.

```sh
git submodule update --init modules/fx68k
bash fes/diagnostic/test.sh ../fes
```

The test compares the checked-in MRA with a fresh build. It sends its
bytes through the MiSTer file interface to the DE25 SDRAM model and
waits for the normal memory clear. It checks the 68000 reset vectors,
RAM write and read, and 100 consecutive active pixels for each colour
change using P1 A, P2 Right, P1 Coin and P2 Start. Pass a scratch parent
and `+trace` after the FES path to print the first 80 CPU transfers.

The original diagnostic programs, generator, MRA and test are released
under [GNU GPL version 3](../../LICENSE) or any later version. The
commented instruction words in [make_rom.py](make_rom.py) are the source.

## CPS-2 controller and display check

Open [FES CPS-2 I/O Check](FES%20CPS-2%20I-O%20Check.mra) on a DE25 with
`mister.jtcps2` installed. This standalone MRA supplies layout data and a
128-byte test EEPROM. It contains no game data or CPU program and needs no
ZIP files. The check uses JTFRAME's built-in pause credits and maps A on
both pads to pause.

Leave **Show credits in pause** enabled. Start a fresh session. The credits
should be hidden at first. Tap and release each button in order.

| Control | Expected result |
| --- | --- |
| Player 1 A | Credits appear |
| Player 2 Start | Credits disappear |
| Player 1 Start | Credits reappear |
| Player 2 A | Credits disappear |

The text moves. Check visibility on the native 384 × 224 image. These steps
test both pads and the display. They do not check CPU execution, EEPROM
readback, game compatibility or sound.
