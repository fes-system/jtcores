`ifdef JTFRAME_SRAM
    output    [16:0]  sram_addr,
    output    [15:0]  sram_din,
    input     [15:0]  sram_dout,
    output            sram_wen,
    output    [ 1:0]  sram_dsn,
    input             sram_ok,
`endif
    input mcu_cen, // 8000000 = 24000000*1/3 Hz 

    input cen_fm, // 8000000 = 48000000*1/6 Hz 
    input cen_pcm, // 10000000 = 48000000*5/24 Hz 
    input pxl_48cen, pxl2_48cen, // 12000000 = 48000000*1/4 Hz 
    input cen20, // 20000000 = 48000000*5/12 Hz 

    // Audio channels
    output signed [15:0] fm0_l,
    output signed [15:0] fm0_r,output signed [15:0] fm1_l,
    output signed [15:0] fm1_r,
    output signed [ 9:0] pcm,
    // Memory ports
`ifdef JTFRAME_SDRAM_XL
    input   [23:0]  prog_addr,
`elsif JTFRAME_SDRAM_LARGE
    input   [22:0]  prog_addr,
`else
    input   [21:0]  prog_addr,
`endif
    input   [ 7:0]  prog_data,
    input           prog_we,
    input   [ 1:0]  prog_ba,
`ifdef JTFRAME_SDRAM_XL
    input   [26:0]  ioctl_addr,
`else
    input   [25:0]  ioctl_addr,
`endif
    input           prom_we,
`ifdef JTFRAME_HEADER
    input           header,
`endif
`ifdef JTFRAME_IOCTL_RD
    input           ioctl_wr,
    output   [ 7:0] ioctl_din,
    input    [ 7:0] ioctl_dout, `endif
    input           ioctl_ram,
    input           ioctl_cart,
    // Explicit ports
    output    gfx_cs,
    output   [15:0] pcm_addr,
    input   [7:0] pcm_dout,
    output   [15:0] pcm1_addr,
    output   [7:0] pcm1_din,
    input   [7:0] pcm1_dout,
    output   [11:1] pal_addr,
    input   [15:0] pal_dout,
    output   [15:0] main_dout,
    output   [1:0] pal_we,
    input   [15:0] pal2main_data,
    output   [13:1] nvram_addr,
    output   [15:0] nvram_din,
    input   [15:0] nvram_dout,
    output   [1:0] nvram_we,
    input   [15:0] wram_dout,
    // Buses to BRAM

    output          pcm1_we, // Dual port for pcm1
    
    
    output   [ 1:0] wram_we, // Dual port for wram
    
    // Buses to SDRAM
    input    [15:0] xram_data,
    output          xram_cs,
    output   [15:1] xram_addr,
    output          xram_we,
    output   [15:0] xram_din,
    output   [ 1:0] xram_dsn,
    input           xram_ok,

    input    [15:0] main_data,
    output          main_cs,
    output   [20:1] main_addr,
    input           main_ok,

    input    [15:0] map1_data,
    output   [15:1] map1_addr,
    input           map1_ok,

    input    [15:0] map2_data,
    output   [15:1] map2_addr,
    input           map2_ok,

    input    [ 7:0] snd_data,
    output          snd_cs,
    output   [20:0] snd_addr,
    input           snd_ok,

    input    [31:0] char_data,
    output   [21:2] char_addr,
    input           char_ok,

    input    [31:0] scr1_data,
    output   [21:2] scr1_addr,
    input           scr1_ok,

    input    [31:0] scr2_data,
    output   [21:2] scr2_addr,
    input           scr2_ok,

    input    [15:0] obj_data,
    output          obj_cs,
    output   [22:1] obj_addr,
    input           obj_ok
