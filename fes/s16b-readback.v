// SPDX-License-Identifier: GPL-3.0-only
// Passive System 16B startup checks. Sample the download before the SDRAM
// controller, then check the first four words returned to the main bus.
// Compare the ends of work RAM with the last writes on the CPU port.
module fes_s16b_readback(
    input clk, rst,
    input [25:0] ioctl_addr,
    input [7:0] ioctl_dout,
    input ioctl_rom, ioctl_wr, ioctl_ram,
    input [18:1] addr,
    input [15:0] rom_data,
    input rom_read,
    input [15:0] work_din, work_dout,
    input [1:0] work_we,
    input [3:0] activity,
    output [9:0] indicators
);
    reg [3:0] observed;
    always @(posedge clk) begin
        if (rst) observed <= 0;
        else observed <= observed | activity;
    end
    assign indicators[9:6] = observed;

    genvar i;
    generate for (i=0; i<4; i=i+1) begin : vector_word
        reg [15:0] expected;
        reg [1:0] loaded = 0;
        reg seen, bad;
        // The 32-byte header precedes the program. The first byte of
        // each pair goes to D7..0. Game reset stays asserted during load.
        always @(posedge clk) begin
            if (ioctl_rom && ioctl_wr) begin
                if (ioctl_addr == 0) loaded <= 0;
                if (ioctl_addr[25:1] == 16+i) begin
                    loaded[ioctl_addr[0]] <= 1;
                    if (ioctl_addr[0]) expected[15:8] <= ioctl_dout;
                    else expected[7:0] <= ioctl_dout;
                end
            end
            if (rst) begin
                seen <= 0;
                bad <= 0;
            end else if (rom_read && addr == i && &loaded) begin
                seen <= 1;
                if (rom_data != expected) bad <= 1;
            end
        end
        assign indicators[i] = seen && !bad;
    end endgenerate

    genvar j;
    generate for (j=0; j<2; j=j+1) begin : work_word
        wire selected = addr[13:1] == {13{j[0]}};
        reg [15:0] expected;
        reg [1:0] written;
        reg pending, seen, bad;
        // Work RAM is synchronous. Its result at this edge belongs to
        // the preceding address. An NVRAM transfer uses the other port.
        always @(posedge clk) begin
            if (rst || ioctl_ram) begin
                written <= 0;
                pending <= 0;
                seen <= 0;
                bad <= 0;
            end else begin
                if (selected) begin
                    written <= written | work_we;
                    if (work_we[0]) expected[7:0] <= work_din[7:0];
                    if (work_we[1]) expected[15:8] <= work_din[15:8];
                end
                pending <= selected && activity[0] && &written;
                if (pending) begin
                    seen <= 1;
                    if (work_dout != expected) bad <= 1;
                end
            end
        end
        assign indicators[4+j] = seen && !bad;
    end endgenerate
endmodule
