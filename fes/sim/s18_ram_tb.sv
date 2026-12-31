// SPDX-License-Identifier: GPL-3.0-or-later
// PCM fetches and palette lookup must see the previous byte when the
// CPU updates that same address. The writing port sees the new value.
module s18_ram_tb;
    bit clk, clk96;
    always #5 clk96 = ~clk96;
    always @(posedge clk96) clk <= ~clk;
    bit [15:0] src, dst, data;
    bit [1:0] mask;
    wire [7:0] pcm0, pcm1, ref0, ref1;
    wire [15:0] pal0, pal1, rgb0, rgb1;

    jtframe_dual_ram #(.AW(16),.DW(8)) pcm (
        .clk0(clk), .clk1(clk), .addr0(src), .addr1(dst),
        .we0(1'b0), .we1(mask[0]), .data0(8'd0), .data1(data[7:0]), .q0(ref0), .q1(ref1)
    );
    fes_s16b_ram #(.AW(16),.DW(8),.LANES(1)) mapped_pcm (
        .clk, .clk96, .addr0(src), .addr1(dst),
        .we0(1'b0), .we1(mask[0]), .data0(8'd0), .data1(data[7:0]), .q0(pcm0), .q1(pcm1)
    );
    jtframe_dual_ram16 #(.AW(11)) palette (
        .clk0(clk), .clk1(clk), .addr0(src[10:0]), .addr1(dst[10:0]),
        .we0(2'b0), .we1(mask), .data0(16'd0), .data1(data), .q0(rgb0), .q1(rgb1)
    );
    fes_s16b_ram #(.AW(11)) mapped_palette (
        .clk, .clk96, .addr0(src[10:0]), .addr1(dst[10:0]),
        .we0(2'b0), .we1(mask), .data0(16'd0), .data1(data), .q0(pal0), .q1(pal1)
    );
    initial begin
        for (int n=0; n<196608; n++) begin
            @(negedge clk);
            dst = n[15:0];
            src = n < 131072 ? dst : 16'($urandom);
            data = 16'($urandom);
            mask = n < 65536 ? 2'b11 : n[1:0];
            @(posedge clk);
            @(posedge clk96);
            #1;
            if (n >= 65536 && {pcm0,pcm1,pal0,pal1} !== {ref0,ref1,rgb0,rgb1})
                $fatal(1,"System 18 RAM mismatch at cycle %0d", n);
        end
        $display("PASS System 18 PCM and palette, 131072 cycles including 65536 same-address pairs");
        $finish;
    end
endmodule
