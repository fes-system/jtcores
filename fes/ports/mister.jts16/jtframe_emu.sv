//============================================================================
//  JTFRAME by Jose Tejada Gomez. Twitter: @topapate
//
//  Port to MiSTer
//  Thanks to Sorgelig for his continuous support
//  Original repository: http://github.com/jotego/jt_gng
//
//  This program is free software; you can redistribute it and/or modify it
//  under the terms of the GNU General Public License as published by the Free
//  Software Foundation; either version 2 of the License, or (at your option)
//  any later version.
//
//  This program is distributed in the hope that it will be useful, but WITHOUT
//  ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
//  FITNESS FOR A PARTICULAR PURPOSE.  See the GNU General Public License for
//  more details.
//
//  You should have received a copy of the GNU General Public License along
//  with this program; if not, write to the Free Software Foundation, Inc.,
//  51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
//============================================================================

// FES: use the DE25 shell's 46-bit HPS bus and native video outputs.
module emu (
    `include "sys/emu_ports.vh"
);
wire db15_en, uart_en, gun_border_en, show_osd;
wire [4:0] VGA_HSIZE;
assign ADC_BUS = 'Z;
// FES: no framebuffer or DDR fast-load. The host streams MRA parts via FIO.
assign DDRAM_CLK = 0;
assign DDRAM_BURSTCNT = 0;
assign DDRAM_ADDR = 0;
assign DDRAM_BE = 0;
assign DDRAM_WE = 0;
assign DDRAM_RD = 0;
assign DDRAM_DIN = 0;

`ifdef JTFRAME_SDRAM_XL
    localparam SDRAMW=24; // 128 MB
`elsif JTFRAME_SDRAM_LARGE
    localparam SDRAMW=23; // 64 MB
`else
    localparam SDRAMW=22; // 32 MB
`endif

`ifdef JTFRAME_CRT480I
wire   crt_f1;
assign VGA_F1=crt_f1;
`else
    `ifndef JTFRAME_INTERLACED
    assign VGA_F1=1'b0;
    `else
    wire   field;
    assign VGA_F1=field;
    `endif
`endif

// unused features
assign VGA_SCALER    = 0;
assign VGA_DISABLE   = 0;
assign HDMI_FREEZE   = 0;
assign HDMI_BLACKOUT = 0;
assign HDMI_BOB_DEINT= 0;
assign AUDIO_MIX     = 0;
assign BUTTONS       = 0;
assign {SD_SCK, SD_MOSI, SD_CS} = 'Z;
assign {UART_RTS, UART_TXD, UART_DTR} = 0;

wire [3:0] hoffset, voffset;
wire [1:0] dial_x, dial_y;

////////////////////   CLOCKS   ///////////////////

wire clk_sys, clk_rom, clk96, clk48, clk24, clk_dq, clk_lock;
wire game_rst, game_service, game_tilt, rst, rst_n;
wire clk_pico;
wire pxl2_cen, pxl_cen;
wire rst96, rst48, rst24;
wire pll_locked;
// FES: use PLL lock to reset the board, never hold the PLL in reset
// from a counter running on its own output clock.
wire sys_rst;
jtframe_sync u_sync(
    .clk_in     ( CLK_50M   ),
    .clk_out    ( clk_sys   ),
    .raw        ( RESET     ),
    .sync       ( sys_rst   )
);

// FES: all clocks come directly from one board-referenced PLL.
// The phase-shifted output is exclusively the shell's SDRAM capture clock.
pll pll (
    .refclk(CLK_50M), .rst(1'b0), .locked(pll_locked),
    .outclk_0(clk96), .outclk_1(clk_dq), .outclk_2(clk48), .outclk_3(clk24),
    .outclk_4(clk_lock)
);

// FES: the lock can drop when the PLL clocks stop. Both stages
// assert asynchronously. At a 2416.667 MHz VCO, C4=348 gives 144 ns
// between lock samples. The nearest setup edges are 4 ns from the
// 50 MHz reference and 12 VCO ticks (4.966 ns) to the fast game clock.
(* async_reg = "true", altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
reg [1:0] lock_stable = 0;
always @(posedge clk_lock or negedge pll_locked) begin
    if (!pll_locked) lock_stable <= 0;
    else             lock_stable <= {lock_stable[0], 1'b1};
end
(* async_reg = "true", altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
reg [1:0] lock_ready = 0;
always @(posedge clk96 or negedge lock_stable[1]) begin
    if (!lock_stable[1]) lock_ready <= 0;
    else                 lock_ready <= {lock_ready[0], 1'b1};
end

reg ph24=0;
always @(posedge clk24) ph24 <= ~ph24;

jtframe_rst_sync u_reset96(
    .rst        ( game_rst  ),
    .clk        ( clk96     ),
    .rst_sync   ( rst96     )
);

jtframe_rst_sync u_reset48(
    .rst        ( game_rst  ),
    .clk        ( clk48     ),
    .rst_sync   ( rst48     )
);

jtframe_rst_sync u_reset24(
    .rst        ( game_rst  ),
    .clk        ( clk24     ),
    .rst_sync   ( rst24     )
);

`ifdef JTFRAME_SDRAM96
    assign clk_rom = clk96;
    assign clk_sys = clk96;
`else
    assign clk_rom = clk48;
    assign clk_sys = clk48;
`endif

assign clk_pico = clk48;

// FES: always forward the inverted controller clock.
        altddio_out
        #(
            .extend_oe_disable("OFF"),
            .intended_device_family("Cyclone V"),
            .invert_output("OFF"),
            .lpm_hint("UNUSED"),
            .lpm_type("altddio_out"),
            .oe_reg("UNREGISTERED"),
            .power_up_high("OFF"),
            .width(1)
        )
        sdramclk_ddr
        (
            .datain_h(1'b0),
            .datain_l(1'b1),
            .outclock(clk_rom),
            .dataout(SDRAM_CLK),
            .aclr(1'b0),
            .aset(1'b0),
            .oe(1'b1),
            .outclocken(1'b1),
            .sclr(1'b0),
            .sset(1'b0)
        );
///////////////////////////////////////////////////

wire [63:0] status;
wire [ 1:0] buttons;

`ifdef JTFRAME_PLL_TUNE
pll_cfg_hdmi pll_game_cfg(
    .mgmt_clk        ( CLK_50M            ),
    .mgmt_reset      ( RESET              ),
    .mgmt_waitrequest( pll_cfg_waitrequest ),
    .mgmt_write      ( pll_cfg_write       ),
    .mgmt_address    ( pll_cfg_address     ),
    .mgmt_writedata  ( pll_cfg_writedata   ),
    .reconfig_to_pll ( pll_reconfig_to     ),
    .reconfig_from_pll(pll_reconfig_from   )
);

jtframe_pll_tune pll_tune(
    .clk            ( CLK_50M            ),
    .rst            ( RESET              ),
    .speed          ( status[15:13]      ),
    .pll_locked     ( pll_locked          ),
    .cfg_waitrequest( pll_cfg_waitrequest ),
    .cfg_write      ( pll_cfg_write       ),
    .cfg_address    ( pll_cfg_address     ),
    .cfg_writedata  ( pll_cfg_writedata   ),
    .hold_reset     ( pll_tune_hold       )
);
`endif

wire [ 1:0] dip_fxlevel;
wire        dip_pause, dip_flip, dip_test;
wire [31:0] dipsw;

wire        ioctl_wr;
wire [26:0] ioctl_addr; // up to 128MB
wire [ 7:0] ioctl_dout, ioctl_din;

wire [ 9:0] game_joy1, game_joy2, game_joy3, game_joy4;
wire [ 3:0] game_coin, game_start;
wire [ 3:0] gfx_en;
wire [ 7:0] debug_bus, debug_view;
wire [15:0] joyana_l1, joyana_l2, joyana_l3, joyana_l4,
            joyana_r1, joyana_r2, joyana_r3, joyana_r4;

wire        rst_req   = sys_rst | status[0] | buttons[1]
`ifdef JTFRAME_PLL_TUNE
                        | pll_tune_hold
`endif
                        ;
wire [15:0] snd_left, snd_right;
wire [ 5:0] snd_en, snd_vu;
wire [ 7:0] snd_vol;
wire        snd_peak;

assign LED_DISK  = 2'b0;
assign LED_POWER = 2'b0;

// ROM download
wire          ioctl_rom, ioctl_cart, dwnld_busy;

wire [SDRAMW-1:0] prog_addr;
wire [15:0]   prog_data;
wire [ 1:0]   prog_mask, prog_ba;
wire          prog_we, prog_rd, prog_rdy, prog_ack, prog_dst, prog_dok;

// ROM access from game
wire [SDRAMW-1:0] ba0_addr, ba1_addr, ba2_addr, ba3_addr;
wire [ 3:0] ba_rd, ba_rdy, ba_ack, ba_dst, ba_dok, ba_wr;
wire [15:0] ba0_din, ba1_din, ba2_din, ba3_din;
wire [ 1:0] ba0_dsn, ba1_dsn, ba2_dsn, ba3_dsn;
`ifdef JTFRAME_SDRAM_CACHE
wire [SDRAMW-1:0] burst_addr;
wire [ 1:0] burst_ba;
wire        burst_rd, burst_wr, burst_ack, burst_dst, burst_dok, burst_rdy;
wire [15:0] burst_din;
`endif
wire [15:0] sdram_dout;

wire [ 7:0] st_addr, st_dout;
wire [ 7:0] paddle_1,  paddle_2,  paddle_3,  paddle_4,
            spinner_1, spinner_2, spinner_3, spinner_4;
wire [15:0] mouse_1p, mouse_2p;
wire [ 1:0] mouse_strobe;
wire [ 8:0] gun_1p_x, gun_1p_y, gun_2p_x, gun_2p_y;

localparam COLORW=`JTFRAME_COLORW;

wire [3:0] board_events;
wire [9:0] memory_events;
wire [COLORW-1:0] red, green, blue;
wire              LHBL, LVBL;
wire              hs, vs, sample;
wire              ioctl_ram;
wire              game_rx, game_tx;

`ifndef JTFRAME_UART
    assign game_tx = 1;
`endif

`ifndef JTFRAME_SIGNED_SND
assign AUDIO_S = 1'b1; // Assume signed by default
`else
assign AUDIO_S = `JTFRAME_SIGNED_SND;
`endif

// Line-Frame buffer
wire [`JTFRAME_LF_HW-1:0] game_hdump,   ln_addr;
wire [`JTFRAME_LF_VW-1:0] game_vrender, ln_v;
wire        ln_done, ln_hs, ln_vs, ln_lvbl, ln_we, fb_keep;
wire [15:0] ln_dout, ln_pxl, ln_data;

`ifdef JTFRAME_MR_GAME_DDR
wire [ 7:0] game_ddr_burstcnt, game_ddr_be;
wire [28:0] game_ddr_addr;
wire        game_ddr_rd, game_ddr_we, game_ddr_busy, game_ddr_dout_ready;
wire [63:0] game_ddr_din, game_ddr_dout;
`endif

// FES: declare game signals before either instance uses them.
`include "jtframe_game_instance.v"

// Board status is a read-only service view. Use the native blanking
// signals, not sync polarity or the game's display enable: they run even
// before the CPU turns video on. All taps use the 50 MHz game clock.
reg [3:0] programmed = 0;
reg released = 0, picture = 0;
reg [8:0] board_x = 0;
reg [7:0] board_y = 0;
wire [9:0] milestones = {picture, board_events, released, programmed};
wire [3:0] column = board_x[8:5];
wire [9:0] indicators = board_y[7] ? memory_events : milestones;
wire passed = column < 10 && indicators[column];
wire panel = status[11] && LHBL && LVBL;
wire bar = |board_x[4:1] && board_y != 127 && board_y != 128;

always @(posedge clk_sys) begin
    if (sys_rst || (ioctl_rom && ioctl_wr && ioctl_addr == 0))
        programmed <= 0;
    else if (prog_we && prog_ack)
        programmed[prog_ba] <= 1;
    if (game_rst) begin
        released <= 0;
        picture  <= 0;
    end else begin
        released <= 1;
        if (board_events[3] && pxl_cen && LHBL && LVBL && |{red,green,blue}) picture <= 1;
    end
    if (!LVBL) board_y <= 0;
    else if (LHBL && pxl_cen && board_x == 0) board_y <= board_y + 1'd1;
    if (!LHBL) board_x <= 0;
    else if (pxl_cen) board_x <= board_x + 1'd1;
end

jtframe_mister #(
    .SDRAMW         ( SDRAMW         ),
    .BUTTONS        (`JTFRAME_BUTTONS),
    .COLORW         ( COLORW         ),
    .VIDEO_WIDTH    (`JTFRAME_WIDTH  ),
    .VIDEO_HEIGHT   (`JTFRAME_HEIGHT )
)
u_frame(
    .clk_sys        ( clk_sys        ),
    .clk_rom        ( clk_rom        ),
    .clk_pico       ( clk_pico       ),
    .pll_locked     ( lock_ready[1]  ),
    .ph24           ( ph24           ),
    // interface with microcontroller
    .status         ( status         ),
    .HPS_BUS        ( HPS_BUS        ),
    .buttons        ( buttons        ),
    // Extension port (fake USB3)
    .USER_OUT       ( USER_OUT       ),
    .USER_IN        ( USER_IN        ),
    .db15_en        ( db15_en        ),
    .uart_en        ( uart_en        ),
    .game_rx        ( game_rx        ), // core-specific UART
    .game_tx        ( game_tx        ),
    .show_osd       ( show_osd       ),
    .OSD_STATUS     ( OSD_STATUS     ),
    // Base video
    .game_r         ( panel ? {COLORW{bar && !passed}} : red   ),
    .game_g         ( panel ? {COLORW{bar &&  passed}} : green ),
    .game_b         ( panel ? {COLORW{1'b0}}           : blue  ),
    .LHBL           ( LHBL           ),
    .LVBL           ( LVBL           ),
    .hs             ( hs             ),
    .vs             ( vs             ),
    .pxl_cen        ( pxl_cen        ),
    .pxl2_cen       ( pxl2_cen       ),

    // Audio
    .snd_lin        ( snd_left       ),
    .snd_rin        ( snd_right      ),
    .snd_sample     ( sample         ),
    .snd_rout       ( AUDIO_R        ),
    .snd_lout       ( AUDIO_L        ),
    .snd_en         ( snd_en         ),
    .snd_vu         ( snd_vu         ),
    .snd_vol        ( snd_vol        ),
    .snd_peak       ( snd_peak       ),
    // line-frame buffer
    .game_vrender   ( game_vrender   ),
    .game_hdump     ( game_hdump     ),
    .ln_addr        ( ln_addr        ),
    .ln_data        ( ln_data        ),
    .ln_done        ( ln_done        ),
    .ln_hs          ( ln_hs          ),
    .ln_dout        ( ln_dout        ),
    .ln_pxl         ( ln_pxl         ),
    .ln_v           ( ln_v           ),
    .ln_vs          ( ln_vs          ),
    .ln_lvbl        ( ln_lvbl        ),
    .ln_we          ( ln_we          ),
    .fb_keep        ( fb_keep        ),
`ifdef JTFRAME_LF_ZOOM
    .game_h_step    ( game_h_step    ),
    .game_v_step    ( game_v_step    ),
`endif
`ifdef JTFRAME_MR_GAME_DDR
    .game_ddr_burstcnt  ( game_ddr_burstcnt   ),
    .game_ddr_addr      ( game_ddr_addr       ),
    .game_ddr_rd        ( game_ddr_rd         ),
    .game_ddr_we        ( game_ddr_we         ),
    .game_ddr_be        ( game_ddr_be         ),
    .game_ddr_din       ( game_ddr_din        ),
    .game_ddr_busy      ( game_ddr_busy       ),
    .game_ddr_dout      ( game_ddr_dout       ),
    .game_ddr_dout_ready( game_ddr_dout_ready ),
`endif

    `ifdef JTFRAME_VERTICAL
    // Screen rotation
    .FB_EN          ( FB_EN          ),
    .FB_FORMAT      ( FB_FORMAT      ),
    .FB_WIDTH       ( FB_WIDTH       ),
    .FB_HEIGHT      ( FB_HEIGHT      ),
    .FB_BASE        ( FB_BASE        ),
    .FB_STRIDE      ( FB_STRIDE      ),
    .FB_VBL         ( FB_VBL         ),
    .FB_LL          ( FB_LL          ),
    .FB_FORCE_BLANK ( FB_FORCE_BLANK ),

    .FB_PAL_CLK     ( FB_PAL_CLK     ),
    .FB_PAL_ADDR    ( FB_PAL_ADDR    ),
    .FB_PAL_DOUT    ( FB_PAL_DOUT    ),
    .FB_PAL_DIN     ( FB_PAL_DIN     ),
    .FB_PAL_WR      ( FB_PAL_WR      ),
    `endif

    // FES: keep the internal DDR client disconnected on this target.
    .DDRAM_CLK(), .DDRAM_BURSTCNT(), .DDRAM_ADDR(), .DDRAM_BE(),
    .DDRAM_WE(), .DDRAM_RD(), .DDRAM_DIN(),
    .DDRAM_BUSY(1'b1), .DDRAM_DOUT_READY(1'b0), .DDRAM_DOUT(64'd0),

    // SDRAM interface
    .clk_dq         ( clk_dq         ),
    .SDRAM_DQ       ( SDRAM_DQ       ),
    .SDRAM_A        ( SDRAM_A        ),
    .SDRAM_DQML     ( SDRAM_DQML     ),
    .SDRAM_DQMH     ( SDRAM_DQMH     ),
    .SDRAM_nWE      ( SDRAM_nWE      ),
    .SDRAM_nCAS     ( SDRAM_nCAS     ),
    .SDRAM_nRAS     ( SDRAM_nRAS     ),
    .SDRAM_nCS      ( SDRAM_nCS      ),
    .SDRAM_BA       ( SDRAM_BA       ),
    .SDRAM_CKE      ( SDRAM_CKE      ),
    // ROM access from game
    .ba0_addr   ( ba0_addr      ),
    .ba1_addr   ( ba1_addr      ),
    .ba2_addr   ( ba2_addr      ),
    .ba3_addr   ( ba3_addr      ),
`ifdef JTFRAME_SDRAM_CACHE
    .burst_addr ( burst_addr    ),
    .burst_ba   ( burst_ba      ),
    .burst_rd   ( burst_rd      ),
    .burst_wr   ( burst_wr      ),
    .burst_ack  ( burst_ack     ),
    .burst_dst  ( burst_dst     ),
    .burst_dok  ( burst_dok     ),
    .burst_rdy  ( burst_rdy     ),
`endif
    .ba_rd      ( ba_rd         ),
    .ba_wr      ( ba_wr         ),
    .ba_dst     ( ba_dst        ),
    .ba_dok     ( ba_dok        ),
    .ba_rdy     ( ba_rdy        ),
    .ba_ack     ( ba_ack        ),
    .ba0_din    ( ba0_din       ),
    .ba0_dsn    ( ba0_dsn       ),
    .ba1_din    ( ba1_din       ),
    .ba1_dsn    ( ba1_dsn       ),
    .ba2_din    ( ba2_din       ),
    .ba2_dsn    ( ba2_dsn       ),
    .ba3_din    ( ba3_din       ),
    .ba3_dsn    ( ba3_dsn       ),
`ifdef JTFRAME_SDRAM_CACHE
    .burst_din  ( burst_din     ),
`endif

    // ROM-load interface
    .prog_addr  ( prog_addr     ),
    .prog_ba    ( prog_ba       ),
    .prog_rd    ( prog_rd       ),
    .prog_we    ( prog_we       ),
    .prog_data  ( prog_data     ),
    .prog_mask  ( prog_mask     ),
    .prog_ack   ( prog_ack      ),
    .prog_dst   ( prog_dst      ),
    .prog_dok   ( prog_dok      ),
    .prog_rdy   ( prog_rdy      ),

    .sdram_dout     ( sdram_dout     ),

    // ROM load
    .ioctl_addr     ( ioctl_addr     ),
    .ioctl_dout     ( ioctl_dout     ),
    .ioctl_wr       ( ioctl_wr       ),
    .ioctl_ram      ( ioctl_ram      ),
    .ioctl_din      ( ioctl_din      ),

    .ioctl_rom      ( ioctl_rom      ),
    .ioctl_cart     ( ioctl_cart     ),
    .dwnld_busy     ( dwnld_busy     ),
    // Save/Load
    .sav_change     ( sav_change     ),
    .sav_wait       ( sav_wait       ),
    .sav_done       ( sav_done       ),
    .sav_wr         ( sav_wr         ),
    .sav_ack        ( sav_ack        ),
    .sav_din        ( sav_din        ),
    .sav_dout       ( sav_dout       ),
    .sav_addr       ( sav_addr       ),
//////////// board
    .rst            ( rst            ),
    .rst_n          ( rst_n          ), // unused
    .game_rst       ( game_rst       ),
    .game_rst_n     (                ),
    // reset forcing signals:
    .rst_req        ( rst_req        ),
    // joystick
    .game_joystick1 ( game_joy1      ),
    .game_joystick2 ( game_joy2      ),
    .game_joystick3 ( game_joy3      ),
    .game_joystick4 ( game_joy4      ),
    .game_coin      ( game_coin      ),
    .game_start     ( game_start     ),
    .game_service   ( game_service   ),
    .game_tilt      ( game_tilt      ),
    .joyana_l1      ( joyana_l1      ),
    .joyana_l2      ( joyana_l2      ),
    .joyana_l3      ( joyana_l3      ),
    .joyana_l4      ( joyana_l4      ),
    .joyana_r1      ( joyana_r1      ),
    .joyana_r2      ( joyana_r2      ),
    .joyana_r3      ( joyana_r3      ),
    .joyana_r4      ( joyana_r4      ),
    // Paddle inputs
    .game_paddle_1  ( paddle_1       ),
    .game_paddle_2  ( paddle_2       ),
    .game_paddle_3  ( paddle_3       ),
    .game_paddle_4  ( paddle_4       ),
    .spinner_1      ( spinner_1      ),
    .spinner_2      ( spinner_2      ),
    .spinner_3      ( spinner_3      ),
    .spinner_4      ( spinner_4      ),
    // Mouse inputs
    .mouse_1p       ( mouse_1p       ),
    .mouse_2p       ( mouse_2p       ),
    .mouse_strobe   ( mouse_strobe   ),
    .LED            ( LED_USER       ),
    // Dial emulation
    .dial_x         ( dial_x         ),
    .dial_y         ( dial_y         ),
    // Lightguns
    .gun_1p_x       ( gun_1p_x       ),
    .gun_1p_y       ( gun_1p_y       ),
    .gun_2p_x       ( gun_2p_x       ),
    .gun_2p_y       ( gun_2p_y       ),
    .gun_border_en  ( gun_border_en  ),
    // DIP and OSD settings
    .dip_test       ( dip_test       ),
    .dip_pause      ( dip_pause      ),
    .dip_flip       ( dip_flip       ),
    .dip_fxlevel    ( dip_fxlevel    ),
    .dipsw          ( dipsw          ),
    // screen
    .rotate         (                ),
    // HDMI
    .hdmi_arx       ( VIDEO_ARX      ),
    .hdmi_ary       ( VIDEO_ARY      ),
    .hdmi_width     ( HDMI_WIDTH     ),
    .hdmi_height    ( HDMI_HEIGHT    ),
`ifdef JTFRAME_CRT480I
    // native picture to the HDMI scaler; native or 480i to the analog output
    .scan2x_r       ( NATIVE_R       ),
    .scan2x_g       ( NATIVE_G       ),
    .scan2x_b       ( NATIVE_B       ),
    .scan2x_hs      ( NATIVE_HS      ),
    .scan2x_vs      ( NATIVE_VS      ),
    .scan2x_clk     ( CLK_VIDEO      ),
    .scan2x_cen     ( NATIVE_CE      ),
    .scan2x_de      ( NATIVE_DE      ),
    .scan2x_sl      (                ),
    .crt_r          ( VGA_R          ),
    .crt_g          ( VGA_G          ),
    .crt_b          ( VGA_B          ),
    .crt_hs         ( VGA_HS         ),
    .crt_vs         ( VGA_VS         ),
    .crt_de         ( VGA_DE         ),
    .crt_cen        ( CE_PIXEL       ),
    .crt_f1         ( crt_f1         ),
    .crt_sl         ( VGA_SL         ),
    .crt_on         ( CRT480I_ON     ),
`else
    // scan doubler output to VGA pins
    .scan2x_r       ( VGA_R          ),
    .scan2x_g       ( VGA_G          ),
    .scan2x_b       ( VGA_B          ),
    .scan2x_hs      ( VGA_HS         ),
    .scan2x_vs      ( VGA_VS         ),
    .scan2x_clk     ( CLK_VIDEO      ),
    .scan2x_cen     ( CE_PIXEL       ),
    .scan2x_de      ( VGA_DE         ),
    .scan2x_sl      ( VGA_SL         ),
`endif
    .hsize_ctl      ( VGA_HSIZE      ),
    // status
    .st_addr        ( st_addr        ),
    .st_dout        ( st_dout        ),
    // Debug
    .gfx_en         ( gfx_en         ),
    .debug_bus      ( debug_bus      ),
    .debug_view     ( debug_view     )
);

`ifndef JTFRAME_STEREO
    assign snd_right = snd_left;
`endif

endmodule
