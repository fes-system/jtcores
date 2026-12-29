// SPDX-License-Identifier: GPL-3.0-or-later
// Compare work RAM and sprite accesses with JTFRAME, including one-port
// read collisions and writes to different bytes of the same word.
module s16b_ram_tb;
    bit clk, clk96;
    always #5 clk96 = ~clk96;
    always @(posedge clk96) clk <= ~clk;
    bit [9:0] addr0, addr1;
    bit [15:0] data0, data1;
    bit [1:0] we0, we1;
    wire [15:0] q0, q1, ref0, ref1;
    wire [11:0] line0, line1, pixel0, pixel1;
    jtframe_dual_ram16 #(.AW(10)) original (
        .clk0(clk), .clk1(clk), .q0(ref0), .q1(ref1), .*
    );
    fes_s16b_ram #(.AW(10)) mapped (.*);
    jtframe_dual_ram #(.AW(10),.DW(12)) original_line (
        .clk0(clk), .clk1(clk), .addr0, .addr1, .we0(we0[0]), .we1(we1[0]),
        .data0(data0[11:0]), .data1(data1[11:0]), .q0(line0), .q1(line1)
    );
    fes_s16b_ram #(.AW(10),.DW(12),.LANES(1)) mapped_line (
        .clk, .clk96, .addr0, .addr1, .we0(we0[0]), .we1(we1[0]),
        .data0(data0[11:0]), .data1(data1[11:0]), .q0(pixel0), .q1(pixel1)
    );

    initial begin
        for (int n=0; n<65536; n++) begin
            @(negedge clk);
            addr0 = 10'(n);
            addr1 = (n%3 == 0) ? addr0 : 10'(n+97);
            data0 = 16'($urandom);
            data1 = 16'($urandom);
            we0 = n < 1024 ? 2'b11 : 2'($urandom);
            we1 = 2'($urandom);
            // Simultaneous writes to the same byte are undefined.
            if (addr0 == addr1) we1 &= ~we0;
            @(posedge clk);
            @(posedge clk96);
            #1;
            if (n>=1024 && {ref0,ref1,line0,line1} !== {q0,q1,pixel0,pixel1})
                $fatal(1,"System 16B RAM mismatch at cycle %0d",n);
        end
        $display("PASS System 16B byte writes, cross-port reads and sprite stores");
        $finish;
    end
endmodule
