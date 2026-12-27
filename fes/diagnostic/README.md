# CPS controller and audio diagnostics

## CPS-1 and CPS-1.5 controller diagnostics

Open the MRA for the installed core from the DE25 arcade library.
Both include all required data and need no ZIP files.

| Core | Standalone MRA |
| --- | --- |
| `mister.jtcps1` | [FES CPS-1 Diagnostic](FES%20CPS-1%20Diagnostic.mra) |
| `mister.jtcps15` | [FES CPS-1.5 Diagnostic](FES%20CPS-1.5%20Diagnostic.mra) |

After startup, hold one control at a time on either pad. Release it to
return to green.

| Control | Screen |
| --- | --- |
| None | Green |
| D-pad or A | Blue |
| Select (coin) | Yellow |
| Start | Magenta |

The 68000 writes `$C15A` to work RAM at `$FF0010` and checks the value.
It then reads both controllers and sets the CPS-1 backdrop colour through
video RAM and palette DMA. A failed RAM check stops before the first colour.
On CPS-1 the sound CPU runs only DI and HALT. The CPS-1.5 download uses
the board's four region offsets to place all payload bytes in main CPU ROM.
It needs no QSound data. These tests cover boot, inputs and the palette
path. They do not evaluate game compatibility, EEPROM or audio.

### Reproduce both controller diagnostics

From the fork root, use Python 3.11 or later to regenerate both MRAs.
Add `--bin` for the 2,048-byte index 0 downloads in `diagnostic.bin`
and `diagnostic15.bin`.

```sh
python3 fes/diagnostic/make_rom.py fes/diagnostic
```

With a sibling FES checkout, Verilator 5 and a C++ compiler, run both
simulations from the same directory. On shared FES build hosts submit
the test script through the [Verilator queue](https://github.com/fes-system/fes/blob/main/docs/design/verilator-hosts.md).

```sh
git submodule update --init modules/fx68k
bash fes/diagnostic/test.sh ../fes
```

The test compares each checked-in MRA with a fresh build. It sends its
bytes through the MiSTer file interface to the DE25 SDRAM model and
waits for the normal memory clear. It checks the 68000 reset vectors,
RAM write and read, and 100 consecutive active pixels for each colour
change using P1 A, P2 Right, P1 Coin and P2 Start. Pass a scratch parent
and `+trace` after the FES path to print the first 80 CPU transfers.

The original diagnostic programs, generator, MRAs and test are released
under [GNU GPL version 3](../../LICENSE) or any later version. The
commented instruction words in [make_rom.py](make_rom.py) are the source.

## CPS-1 audio diagnostics

Use [FES FM Check](FES%20FM%20Check.mra) or [FES OKI Check](FES%20OKI%20Check.mra)
with the CPS-1 core. Both include the controller diagnostic and a Z80 program.
They need no external files. Start with low listening volume. For measurement
use the signed stereo output from the FPGA FIFO at 48 kHz, before playback
volume. Keep the default core volume, **FX volume** at High and **OKI filter**
at Revised. Measure each channel from 3 to 7 seconds after startup.

| Signal | RMS per channel | Absolute peak | Maximum adjacent step |
| --- | ---: | ---: | ---: |
| FM, single 440 Hz carrier | 1,261 | 1,785 | 118 |
| OKI, repeating 60.61 Hz triangle | 532 | 912 | 10 |
| OKI with FX volume at Lowest | 264 | 454 | 6 |

These are simulation references in signed 16-bit units. Sample phase can
move the exact peaks and steps. On hardware check for RMS within 3%,
frequency within 1 Hz and steps below 160 for FM or 20 for OKI. The OKI
signal repeats every 792 output frames. Avoid the sample retrigger at
16.896 seconds. Changing FX volume should leave FM unchanged. Restore the
default FX setting when finished.

A DE25 build with faulty filter gain produced about 4,451 RMS for FM and
12,688 RMS for OKI at High, with dozens of extra zero crossings per OKI
period. A check for non-silent output alone missed the fault.

Regenerate both MRAs with `python3 fes/diagnostic/make_audio.py fes/diagnostic`
from the fork root.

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
