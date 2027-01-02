# Capcom CPS and Sega arcade boards on the FES DE25

These experimental projects use JTFRAME's MiSTer target, the upstream game
RTL and its memory and sound generators. No project includes game media.
Use your own arcade ROM sets with matching MRA metadata. DE25 Linux uses
the MRA's RBF name to select the project. FES streams the parts to the
core and reads the controller labels and settings from the MRA.

| RBF | Project | Sound |
| --- | --- | --- |
| JTCPS1 | `mister.jtcps1` | FM and ADPCM |
| JTCPS15 | `mister.jtcps15` | QSound |
| JTCPS2 | `mister.jtcps2` | QSound |
| JTS16 | `mister.jts16` | YM2151 and 7751 PCM |
| JTS16B | `mister.jts16b` | YM2151 and uPD7759 |
| JTS18 | `mister.jts18` | Dual JT12 and PCM |
| JTOUTRUN | `mister.jtoutrun` | YM2151 and Sega PCM |
| JTHARIER | `mister.jtharier` | YM2203 or YM2151 and Sega PCM |
| JTSHANON | `mister.jtshanon` | YM2151 and Sega PCM |

CPS-1.5 uses the CPS-1 video engine with the graphics bank table from
`cores/cps15/hdl/mappers.inc`. The board stores settings in serial EEPROM.
Provide the QSound data named by the MRA for games that require it.

## OutRun, Space Harrier and Super Hang-On controls

In OutRun, steer with the left stick or D-pad. Push the right stick up
to accelerate or down to brake. Buttons 1 and 2 give full throttle and
braking. Button 3 toggles between low and high gear.

Space Harrier uses the left stick for flight and button 1 to fire.
Use JTHARIER for both Space Harrier and original Hang-On. Super Hang-On
uses JTSHANON. On both bikes, steer with the left stick or D-pad and
use buttons 1 and 2 for throttle and brake. In Super Hang-On, button 3
activates the supercharger at top speed.

## System 16A and 16B board status

If the game stays black on DE25 Linux, turn **Board status** on in the
core settings. The top row shows ten startup events from left to right.
Green means the event occurred. A red bar means the board has yet to see
it. This view starts off. Switching views sends no input and does not
reset or pause the game.

| Columns | Signal |
| --- | --- |
| 1 to 4 | At least one SDRAM write acknowledged in each bank, 0 to 3 |
| 5 | The game came out of reset |
| 6 | Main ROM data was ready during a processor request |
| 7 | A work RAM write |
| 8 | A palette write |
| 9 | Display enabled after the first palette write |
| 10 | A nonblack active pixel after display enable |

An acknowledgement proves the request reached the memory controller.
The events can occur out of order. An unused bank can stay red.

The bottom row checks what came back from memory during this boot.
The first six bars turn green only after both bytes were written and
a matching read occurred. A mismatch keeps that bar red even if a later
read matches. Red can also mean the CPU never read the word. The last
four bars show access requests.

| Columns | Signal |
| --- | --- |
| 1 to 4 | The first four program words on the main ROM bus matched the download |
| 5 to 6 | The first and last work RAM words matched the CPU's writes |
| 7 | Work RAM read |
| 8 | Video RAM write |
| 9 | Video RAM read |
| 10 | Character RAM write |

A new NVRAM transfer clears the work RAM comparisons. These samples check
six locations. Use the [standalone test](diagnostic/README.md#system-16b-work-ram-test)
to check every word of work RAM.

## Reproduce the projects

Use a clean checkout of this fork and a sibling FES checkout with shared-fork
support. Install Python 3.11+, Go with toolchain selection, Git, patch and diff. The test benches use Verilator 5 and a C++ compiler.

```sh
git submodule update --init modules/fx68k modules/jt51 modules/jt6295 modules/jtdsp16 modules/jt7759 modules/jt8255 modules/jt12
git -C modules/jt12 submodule update --init -- jt49
python3 fes/export.py --fes ../fes --check
bash fes/sdram/test.sh ../fes
bash fes/sim/test.sh ../fes
bash fes/diagnostic/test.sh ../fes
```

Omit `--check` to refresh all nine exports. Review any obsolete file reported
by diff and remove it from the affected snapshot. Commit the generated trees
with their inputs. The build farm reads only the selected directory in
`fes/ports/`. This keeps the original modules at their gitlink commits and
avoids running a fork's build scripts or following symlinks on the farm.
The licence record includes the headers, initialisation files and generated
HDL. The listed submodules and the parent carry GPL version 3 licence texts.

## Adapter

* `target.patch` adapts the MiSTer top to the shell's `emu` ports and
  `hps_io`. Status bit 0 holds the game in reset during file transfers.
  The downloader remains active. A byte in transit and an outstanding
  SDRAM write both stall the next host word, including during refresh.
  The shell receives the native 384 × 224 (CPS) or 320 × 224 (Sega) image with the original sync
  timing. Its CPU HDMI presenter handles scaling and MRA rotation. The shell reports
  signed stereo audio. The alternate DDR address loader and DB15 are unused.
* `sdram/de25.patch` gives the board independent byte masks, CAS 3,
  an extended mode write, a registered output enable and bounded refresh.
  One PLL uses the board's 50 MHz pin. The CPS controller runs at 96 MHz,
  with a separate 96 MHz capture phase and 48 and 24 MHz machine clocks.
  A fifth output at 6 MHz qualifies the IOPLL lock before releasing reset
  at 96 MHz. Both stages assert asynchronously and release on clock edges.
  The shell derives the pin timing from each project's `fes/sdram.toml`.
  JTFRAME uses its Agilex 5 M20K path for internal RAM.
  The exported FX68K nano-ROM matches the nine-bit Quartus MIF depth.
  A separate simulation checks the original 336 words and 176 zero-filled
  entries against the synthesis implementation.
  The model exercises the two address widths on one chip, including
  byte writes, all four banks and a full refresh window.
* OutRun, Space Harrier and Super Hang-On each use two FX68K instances and the
  50.347 MHz System 16 clock plan. They share its SDRAM arbitration and
  refresh schedule. OutRun uses JTFRAME’s BRAM line-frame buffer for
  sprites, leaving DDR to the shell. It stores all 14 sprite bits in
  a 10-bit bank plus one byte per adjacent pair for the upper nibbles.
  The scanner draws into the free bank as soon as the preceding line
  starts copying. A new copy waits for both the transfer and its erase
  to finish. The packed sprite test compares every address in both
  512 × 256 frames against the original controller. The line test checks
  short requests during copying and a 224-line synthetic load.
  Super Hang-On uses the OutRun road circuit with System 16 sprites.
  The Space Harrier header decoder
  comes from the same upstream board description as the MRA generator.
  `road.patch` passes the physical D-pad and signed stick axes separately
  so the digital overrides in the cabinet logic only see real button presses.
* System 18 combines a VDP with the System 16 video layers. It runs the
  controller at 48 MHz, with a 96 MHz RAM clock and a 24 MHz auxiliary
  clock. The same 50 MHz reference drives all outputs of one PLL. Pin
  capture follows the rising controller edge by 20 VCO cycles (8333 ps).
  Refresh is distributed over each 1536 clocks, one command every 256
  cycles. The loader uses the bank offsets in the 32-byte MRA header.
  The PCM and palette memories use the two-phase M20K schedule below at
  96 MHz. The RAM bench compares both ports with JTFRAME over 131,072
  cycles, including 65,536 same-address pairs and masked palette writes.
* System 16A and 16B use a 50.347 MHz controller and a 25.174 MHz auxiliary clock
  from the same 50 MHz reference. The pixel enable divides the controller by
  eight. The SDRAM uses two-word bursts. The controller samples the pins
  at +7862 ps, 19 VCO periods after the controller edge and 17.79 ns
  after the chip launches each word. The SDRAM test exercises both the
  nominal 9.93 ns return delay and a 14.93 ns delay. The registered
  data hand-off is four clocks after READ. The controller spaces six
  refreshes over 1611 clocks, one every 268 or 269 clocks. A single batch
  can delay the next row of eight text pixels past its 64-clock deadline.
  Bank 2 serves the tile layers first. The CPU, sound and sprite banks
  take turns on the remaining cycles. A pending read keeps its request
  while another transfer finishes. The SDRAM test checks the tile data
  at each deadline under both staggered and continuous traffic. It then
  writes a synthetic tile map through the CPU port and compares each pixel
  from the exported timer and character layer across a 320 × 224 frame.
  The lock monitor uses a 144 ns period. Its 348 VCO ticks share a factor
  of 29 with the reference period and 12 with the fast machine period.
  `s16b-ram.v` implements the work RAM, object list and sprite line stores
  in M20Ks. The two ports read together on the game clock edge and commit
  writes on the intervening 100.694 MHz PLL edge. Each port forwards its own
  writes. A simultaneous reader on the other port sees the previous byte.
  The simulation compares this scheduling against JTFRAME for 65,536 cycles,
  including writes to opposite byte lanes.
  The exporter includes the generated JT8051 control store as a binary text
  file named `jt8051.mem`. The game data comes from the user's own set.
* `sprites.patch` splits the sprite line buffer into two opposite banks
  for drawing and erasing. The CPS-2 coordinate RAM uses the frame write
  port during reset. Registered bypasses preserve same-cycle write data
  while allowing Quartus to infer simple dual-port RAMs.
  The sprite bench compares the exports with the unmodified upstream
  memories every cycle, including both flips, three frame transfers and
  short and full resets.
* `cps15-palette.patch` routes the CPS-1.5 palette counter restart through
  the counter's data input. This keeps the pixel enable off the synchronous
  clear pins even when Quartus duplicates a counter bit. The palette bench
  compares the counter, colour and blanking signals with upstream.
* `audio.patch` keeps the RC filter's multiplier coefficient fixed across
  the two phases. It computes the input weight as a full-width shift and
  subtraction. This avoids forming a signed unity constant with zero padding
  bits in the 16-bit filter with 15 fractional bits. The CPS-1 FM and PCM
  paths use these filters, as does the final stereo stage on all three boards.
  The pole bench compares the exports with the unmodified JTFRAME filter
  every clock, including coefficient changes, bypass and both signed limits.
* `sim/transfer_tb.sv` drives the shell HPS link and alternating burst banks
  into each project. It checks controllers, header and payload byte order,
  masked SDRAM writes during refresh, volume, DIP settings, EEPROM readback on CPS,
  reset and the active raster. The simulated PLL and upstream simulation versions of the
  CPUs are only for this test. No gameplay or audio quality can be inferred
  from synthetic input.
* The [original CPS-1 diagnostic](diagnostic/README.md) runs its 68000
  program from SDRAM and changes the backdrop in response to both pads.
  It is a standalone MRA that requires no external ROMs.
* The [System 16B RAM check](diagnostic/README.md#system-16b-work-ram-test)
  boots from a standalone MRA and displays green after comparing all
  8,192 words. The simulation also checks the palette writes and the
  startup indicators.
* Each project uses the same generic MiSTer shell producer. Check the
  metadata, licences, clock plan and reviewed tables separately. A trial fit
  needs Quartus Pro 26.3 through the FES scheduler. Only a pin on the
  protected `fes` branch can produce an installable package. A trial fit
  provides no kit qualification.
