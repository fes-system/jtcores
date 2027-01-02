#!/usr/bin/env python3
"""Regenerate the self-contained DE25 projects using upstream JTFRAME."""
from pathlib import Path
import argparse
from datetime import date
import os
import re
import shutil
import subprocess
import tempfile

FES = Path(__file__).resolve().parent
ROOT = FES.parent
JT = ROOT / "modules/jtframe"
ROAD = ("outrun", "harier", "shanon")
SEGA = ("s16", "s16b", "s18", *ROAD)
CORES = ("cps1", "cps15", "cps2", *SEGA)
MODULES = ("fx68k", "jt51", "jt6295", "jtdsp16", "jt7759", "jt8255", "jt12")
# The shell owns the framebuffer, presentation and capture. The kit sends
# byte-wide downloads to hps_io instead of notifying a DDR staging address.
OMIT = {"JTFRAME_MR_DDRLOAD", "JTFRAME_VERTICAL", "MISTER_FB", "JTFRAME_REGRESSION",
        "JTFRAME_TIMESTAMP", "DATE", "JTFRAME_COMMIT", "JTFRAME_COMMIT_DEC",
        "CORE_OSD", "SEPARATOR"}
KINDS = {".v": "VERILOG", ".sv": "SYSTEMVERILOG", ".vhd": "VHDL",
         ".vh": "VERILOG_INCLUDE", ".inc": "VERILOG_INCLUDE",
         ".hex": "HEX", ".mem": "MIF"}


def run(*cmd, cwd=ROOT):
    return subprocess.run(cmd, check=True, cwd=cwd, text=True, stdout=subprocess.PIPE).stdout


def macros(lines, core):
    # Select JTFRAME’s M20K RAM inference path for the DE25.
    result = {"JTFRAME_NO_DB15": "1", "FAMILY_AGILEX5": "1"}
    for line in lines.splitlines():
        match = re.fullmatch(r'set_global_assignment -name VERILOG_MACRO "(\w+)=(.*)"', line)
        if not match:
            raise ValueError(f"unrecognised JTFRAME macro {line!r}")
        name, value = match.groups()
        if name not in OMIT:
            result[name] = value or "1"
    expected = {
        "FAMILY_AGILEX5": "1", "JTFRAME_SDRAM96": "1", "JTFRAME_180SHIFT": "1",
        "JTFRAME_MR_FASTIO": "0", "JTFRAME_BUTTONS": "6",
        "JTFRAME_MCLK": "96000000", "JTFRAME_HEADER": "64",
    }
    if core in ("s16", "s16b", *ROAD):
        expected.update(JTFRAME_180SHIFT="0", JTFRAME_BUTTONS="5", JTFRAME_MCLK="50347216",
                        JTFRAME_HEADER="32", JTFRAME_CLK24="1", JTFRAME_PLL6293="1",
                        JTFRAME_RFSH_N="11'd1", JTFRAME_RFSH_M="11'd1611")
        expected["JTFRAME_SDRAM96"] = None
    if core in ROAD:
        result["FES_NATIVE_STICKS"] = "1"
        expected.update(JTFRAME_CLK24=None, JTFRAME_CLK48="1",
                        JTFRAME_HEADER="16" if core != "harier" else "8",
                        JTFRAME_BUTTONS="4" if core != "harier" else "3")
    if core == "shanon":
        expected.update(SHANON="1", JTFRAME_COLORW="6", JTFRAME_LEVER=None,
                        JTFRAME_LF_BUFFER=None)
    if core == "outrun":
        expected["JTFRAME_LF_BUFFER"] = "1"
        # Use JTFRAME's on-chip sprite frame buffer. The shell owns DDR.
        result["JTFRAME_MR_LF_BRAM"] = "1"
    if core == "s18":
        expected.update(JTFRAME_180SHIFT="0", JTFRAME_BUTTONS="4", JTFRAME_MCLK="48000000",
                        JTFRAME_HEADER="32", JTFRAME_PLL6000="1", JTFRAME_SDRAM96=None,
                        JTFRAME_RFSH_N="11'd1", JTFRAME_RFSH_M="11'd1536")
    for name, value in expected.items():
        if result.get(name) != value:
            raise ValueError(f"review DE25 adapter for {name}")
    if core in SEGA:
        # Spread six single refreshes over the same period. A batch of six
        # can block a character fetch past the 64-clock shifter reload.
        result["JTFRAME_RFSH_N"] = "11'd6"
    return "".join(f'set_global_assignment -name VERILOG_MACRO "{k}={v}"\n'
                   for k, v in sorted(result.items()))


def stabilise_jt8051_header(path):
    # JTFRAME's ucparam.vh template uses the wall clock. Keep the date of the
    # first DE25 export (6393dde) so the same inputs always give the same file.
    lines = path.read_bytes().split(b"\n", 3)
    if (len(lines) != 4 or not lines[0].startswith(b"/* SPDX-FileCopyrightText: ")
            or not lines[1].startswith(b" * SPDX-License-Identifier: ")
            or not re.fullmatch(rb" \* Date: \d{2}-\d{2}-\d{4} \*/", lines[2])):
        raise ValueError("unexpected JT8051 parameter header")
    lines[2] = b" * Date: 29-12-2026 */"
    path.write_bytes(b"\n".join(lines))


def project(core, scratch, jtframe, out):
    work = scratch / core
    work.mkdir()
    pause_trees = {
        "s18": "00f95038680013367b57f869da8b08b29d61d9d4",
        "shanon": "a1b34b5eb6eb4d1c0aa498f96e5c123e865fc5b8",
        "harier": "f29ef75901621cb7b1a1c409aa7a84bf46eec874",
        "outrun": "2f767eaaa4408443b3b17221b483f4777e62bf31",
    }
    if core in pause_trees:
        # The pause screen embeds the version and date. Name the upstream
        # source, never the commit containing the generated screen itself.
        if run("git", "rev-parse", f"HEAD:cores/{core}").strip() != pause_trees[core]:
            raise ValueError(f"update the {core} pause screen revision with the new upstream tree")
        env = dict(os.environ, JTFRAME_SOURCE_COMMIT="398f033a85659076a3a584b9377943dcc49328a3",
                   SOURCE_DATE_EPOCH="1798384251")
        subprocess.run([jtframe, "msg", core], cwd=work, env=env, check=True)
    else:
        run(jtframe, "msg", core, cwd=work)
    run(jtframe, "mem", core, "-t", "mister", "--local", "--nodbg", cwd=work)
    run(jtframe, "files", "plain", core, "-t", "mister", "--local", cwd=work)
    defines = run(jtframe, "cfgstr", core, "-t", "mister", "--nodbg", "-o", "quartus", cwd=work)
    out.mkdir(parents=True)
    (out / "jtframe_emu.qsf").write_text(macros(defines, core))
    shutil.copyfile(ROOT / "LICENSE", out / "LICENSE")
    shutil.copytree(FES / "sdram/rtl", out / "rtl")
    (out / "fes").mkdir()
    memory = "s16b-sdram.toml" if core in ("s16", "s16b", *ROAD) else "sdram/sdram.toml"
    if core == "s18":
        memory = "s18-sdram.toml"
    shutil.copyfile(FES / memory, out / "fes/sdram.toml")
    shutil.copyfile(FES / f"{core}-signoff.toml", out / "fes/signoff.toml")
    shutil.copyfile(FES / f"{core}.toml", out / "fes/port.toml")
    if core == "s18":
        shutil.copyfile(FES / "s18-pll.v", out / "rtl/pll/pll_0002.v")
    elif core in SEGA:
        shutil.copyfile(FES / "s16b-pll.v", out / "rtl/pll/pll_0002.v")
    paths = []
    for line in (work / "files").read_text().splitlines():
        src = ROOT / line
        if src.suffix in (".sdc", ".qip"):
            # Use only the shell timing constraints. Keep all game paths single-cycle.
            if core in SEGA and line in (
                    "cores/s16/syn/timing.sdc", "cores/s16b/syn/timing.sdc",
                    "modules/jt8051/syn/timing.sdc", "modules/jtframe/target/mister/syn/pll6293.qip",
                    "modules/jtframe/target/mister/syn/sdram_clk48.sdc"):
                continue
            if src.name not in ("sys.qip", "pll.qip", "pll6000.qip", "sdram_clk96.sdc"):
                raise ValueError(f"unexpected board dependency: {src}")
            continue
        # FX68K is selected. Neither J68 nor the optional cheat CPU is in use.
        if any(part in src.parts for part in ("j68", "pauloblaze", "cheat")):
            continue
        if src.name == "joydb15.v":
            continue
        if src.is_relative_to(ROOT) and not src.is_relative_to(work):
            patched = scratch / src.relative_to(ROOT)
            if patched.exists():
                src = patched
        paths.append(src)
    if core == "outrun":
        paths = [src for src in paths if src.name not in ("jtframe_lfbuf_ddr.v", "jtframe_lfbuf_ddr_ctrl.v")]
        paths += [JT / "hdl/video" / f for f in ("jtframe_lfbuf_bram.v", "jtframe_lfbuf_bram_ctrl.v")]
    paths += [JT / "hdl/inc" / f for f in ("jtframe_common_ports.inc", "jtframe_mem_ports.inc",
              "jtframe_game_ports.inc", "jtframe_game_instance.v", "jtframe_debug.vh")]
    paths += [work / "mem_ports.inc", JT / "bin/font0.hex", JT / "hdl/video/logodata.hex",
              JT / "hdl/video/logomap.hex", ROOT / "cores/cps1/hdl/turbo.vh",
              ROOT / "cores/cps1/hdl/pal_lut.hex", ROOT / "modules/fx68k/hdl/microrom.mem",
              ROOT / "modules/fx68k/hdl/nanorom.mem", *sorted(work.glob("msg[0-9]*.hex"))]
    if core in SEGA:
        paths = [src for src in paths if src.name not in ("turbo.vh", "pal_lut.hex")]
    if core in SEGA and core not in ("outrun", "shanon"):
        # JTFRAME emits the controller store as a binary text file with
        # a .uc suffix. Use the shell's supported memory-file extension.
        (work / "jt8051.uc").rename(work / "jt8051.mem")
        ctrl = work / "jt8051.vh"
        assert ctrl.read_text().count('"jt8051.uc"') == 1
        ctrl.write_text(ctrl.read_text().replace('"jt8051.uc"', '"jt8051.mem"'))
        params = work / "jt8051_param.vh"
        stabilise_jt8051_header(params)
        paths += [ctrl, work / "jt8051.mem", params]
    if core in SEGA:
        paths.append(FES / "s16b-ram.v")
    if core in ("s16", "s16b", "s18"):
        fir = "fir_192k_13k.hex" if core == "s18" else "fir_192k_4k.hex"
        paths.append(work / fir)
        if core != "s18":
            paths.append(FES / "s16b-readback.v")
    if core == "cps15":
        paths.append(ROOT / "cores/cps15/hdl/mappers.inc")
    if core == "cps1":
        paths += [ROOT / "cores/cps1/ver/video/mappers.inc",
                  ROOT / "modules/jt6295/hdl/jt6295_up4.hex",
                  ROOT / "modules/jt6295/hdl/jt6295_up4_soft.hex"]
    entries = []
    for src in paths:
        name = src.name
        if (out / name).exists():
            raise ValueError(f"duplicate source {name}")
        kind = "VERILOG_INCLUDE" if name == "jtframe_game_instance.v" else KINDS[src.suffix]
        shutil.copyfile(src, out / name)
        entries.append(f"set_global_assignment -name {kind}_FILE {name}\n")
    if core in SEGA:
        common = (FES / "sega.patch").read_bytes()
        if core != "s18":
            common = common.replace(b"48 or 50.347 MHz", b"50.347 MHz")
        if core in ROAD:
            # Start with the SDRAM controller. These boards have
            # their own sprite engines and different work RAM layouts.
            controller = common.split(b"--- a/jts16b_game_sdram.v", 1)[0]
            if core == "shanon":
                # Super Hang-On uses the System 16 sprite chip.
                start = common.index(b"--- a/jts16_obj_ram.v")
                controller += common[start:common.rindex(b"--- a/jts16b_game_sdram.v")]
            common = controller
        common = common.replace(b"jts16b_game_sdram", f"jt{core}_game_sdram".encode())
        shared = work / "sega.patch"
        shared.write_bytes(common)
        run("patch", "--binary", "--batch", "--fuzz=0", "--no-backup-if-mismatch", "-p1", "-i", shared, cwd=out)
    if core in ROAD:
        run("patch", "--binary", "--batch", "--fuzz=0", "-p1", "-i", FES / "road.patch", cwd=out)
        run("patch", "--binary", "--batch", "--fuzz=0", "-p1", "-i", FES / f"{core}.patch", cwd=out)
    if core == "s18":
        run("patch", "--binary", "--batch", "--fuzz=0", "-p1", "-i", FES / "s18.patch", cwd=out)
    if core in ("s16", "s16b"):
        # Both boards use jts16_game and the same memory wrapper ports.
        patch = FES / "s16b.patch"
        if core == "s16":
            adapter = patch.read_bytes().replace(b"jts16b_game_sdram", b"jts16_game_sdram")
            patch = work / "s16.patch"
            patch.write_bytes(adapter.replace(b"JTS16B;;", b"JTS16;;").replace(b"System 16B", b"System 16A"))
        run("patch", "--binary", "--batch", "--fuzz=0", "-p1", "-i", patch, cwd=out)
    if core == "cps15":
        run("patch", "--binary", "--batch", "--fuzz=0", "-p1", "-i", FES / "cps15-palette.patch", cwd=out)
    (out / "files.qip").write_text("".join(sorted(entries)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fes", type=Path, required=True, help="FES repository root")
    parser.add_argument("--core", choices=CORES, help="export just one board")
    parser.add_argument("--check", action="store_true", help="compare without updating snapshots")
    args = parser.parse_args()
    scanner = args.fes.resolve() / "sources/misteross/scripts/port_licenses.py"
    os.environ.update(JTROOT=str(ROOT), JTFRAME=str(JT), CORES=str(ROOT / "cores"),
                      MODULES=str(ROOT / "modules"))
    for name in MODULES:
        path = ROOT / "modules" / name
        if (run("git", "rev-parse", "HEAD", cwd=path) != run("git", "rev-parse", f"HEAD:modules/{name}")
                or run("git", "status", "--porcelain", cwd=path)):
            raise ValueError(f"need clean pinned modules/{name}")
    jt12 = ROOT / "modules/jt12"
    if (run("git", "rev-parse", "HEAD", cwd=jt12 / "jt49")
            != run("git", "rev-parse", "HEAD:jt49", cwd=jt12)):
        raise ValueError("need pinned modules/jt12/jt49")
    with tempfile.TemporaryDirectory(prefix="de25-jtframe-") as tmp:
        scratch = Path(tmp)
        os.environ["JTBIN"] = str(scratch)
        (scratch / "OWNER").write_text(f"owner: FES JTFRAME exporter\npurpose: port generation\nexpires: {date.today().isoformat()}\nwhen: exporter exits\n")
        jtframe = scratch / "jtframe"
        run("go", "build", "-mod=readonly", "-o", jtframe, ".", cwd=JT / "src/jtframe")
        # Generate the HDL metadata decoders only. No ROM set or MRA output.
        run(jtframe, "mra", "cps1", "cps15", "cps2", "harier", "--skipROM", "--skipMRA", "--skipPocket", "--nodbg",
            "--path", scratch)
        for patch in ("target.patch", "sdram/de25.patch", "sprites.patch", "audio.patch"):
            for name in re.findall(r"^--- a/(.+)$", (FES / patch).read_text(), re.M):
                (scratch / name).parent.mkdir(exist_ok=True, parents=True)
                shutil.copyfile(ROOT / name, scratch / name)
            run("patch", "--binary", "--batch", "--fuzz=0", "-p1", "-i", FES / patch, cwd=scratch)
        for core in ((args.core,) if args.core else CORES):
            dest = FES / "ports" / f"mister.jt{core}"
            out = scratch / "projects" / dest.name
            project(core, scratch, jtframe, out)
            print(run("python3", scanner, "scan", "--tree", out).strip())
            if args.check:
                subprocess.run(["diff", "-qr", out, dest], check=True)
            else:
                shutil.copytree(out, dest, dirs_exist_ok=True)
                subprocess.run(["diff", "-qr", out, dest], check=True)


if __name__ == "__main__":
    main()
