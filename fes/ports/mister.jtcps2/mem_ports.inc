`ifdef JTFRAME_SRAM
    output    [16:0]  sram_addr,
    output    [15:0]  sram_din,
    input     [15:0]  sram_dout,
    output            sram_wen,
    output    [ 1:0]  sram_dsn,
    input             sram_ok,
`endif
    input cen8, // 8000000 = 48000000*1/6 Hz 

    // Audio channels
    output signed [15:0] qsnd_l,
    output signed [15:0] qsnd_r,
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
    output   [11:1] score_addr,
    output   [15:0] score_din,
    input   [15:0] score_dout,
    output   [1:0] score_we,
    // Buses to BRAM

    
    // Buses to SDRAM
    input    [15:0] ram_data,
    output          ram_cs,
    output   [20:1] ram_addr,
    output          ram_we,
    output   [15:0] ram_din,
    output   [ 1:0] ram_dsn,
    input           ram_ok,

    input    [15:0] vram_data,
    output          vram_cs,
    output   [17:1] vram_addr,
    input           vram_ok,

    input    [15:0] oram_data,
    output          oram_cs,
    output   [13:1] oram_addr,
    input           oram_ok,

    input    [15:0] main_data,
    output          main_cs,
    output   [21:1] main_addr,
    input           main_ok,

    input    [ 7:0] snd_data,
    output          snd_cs,
    output   [18:0] snd_addr,
    input           snd_ok,

    input    [ 7:0] qsnd_data,
    output          qsnd_cs,
    output   [22:0] qsnd_addr,
    input           qsnd_ok,

    input    [31:0] obj0_data,
    output          obj0_cs,
    output   [23:2] obj0_addr,
    input           obj0_ok,

    input    [31:0] obj1_data,
    output          obj1_cs,
    output   [23:2] obj1_addr,
    input           obj1_ok,

    input    [31:0] scr_data,
    output          scr_cs,
    output   [22:2] scr_addr,
    input           scr_ok
