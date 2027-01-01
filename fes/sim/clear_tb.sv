// SPDX-License-Identifier: GPL-3.0-or-later
// Empty OutRun lines can finish scanning before the previous RAM clear.
`timescale 1ns/1ps
module clear_tb;
    bit clk, rst=1, pxl_cen, lhbl, ln_done, frame;
    bit [7:0] vrender, ln_v;
    bit [15:0] fb_din;
    bit vs, fb_blank, fb_keep;
    bit [7:0] st_addr;
    wire [15:0] fb_dout;
    wire [8:0] fb_addr, rd_addr;
    wire draw_line, fb_clr, fb_done, line, scr_we;
    wire [7:0] st_dout;
    jtframe_lfbuf_bram_ctrl dut(.*);
    always #1 clk=~clk;

    // Model the one-cycle input RAM in jtframe_lfbuf_line. Put a synthetic
    // stripe near the end of one bank. Put a marker in every odd line while the previous line copies.
    bit [15:0] pixels[0:1023];
    int writes, clears, reads, delay_left;
    always @(posedge clk) begin
        fb_din <= pixels[{line, fb_addr}];
        if (fb_clr) begin
            pixels[{~line, fb_addr}] <= 0;
            clears++;
        end
        if (fb_done) begin
            if (!dut.bram_wr || draw_line==line || fb_clr)
                $fatal(1,"next line must start in the free bank during copy");
            if (!dut.wr_v[0]) pixels[{draw_line,9'd340}] <= 16'h1267;
        end
        if (!rst && dut.bram_wr) begin
            if (dut.bram_addr !== 18'(writes)) $fatal(1,"unexpected address %d at write %d", dut.bram_addr, writes);
            if (fb_din !== ((writes>=312 && writes<376) ? 16'h3269 :
                            (writes%1024==852) ? 16'h1267 : 16'h0))
                $fatal(1,"stale pixel on row %d at x=%d", writes/512, writes%512);
            writes++;
        end
        if (scr_we) reads++;
    end
    initial begin
        for (int i=312;i<376;i++) pixels[i]=16'h3269;
        repeat (8) @(negedge clk);
        rst=0;
        // Prime horizontal length, then submit sixteen lines. A new
        // request arrives 48 clocks after each previous transfer begins.
        for (int t=0;t<32000;t++) begin
            @(negedge clk);
            lhbl=t%3200>=640;
            pxl_cen=t%8==7;
            ln_done=0;
            if (t==3900) ln_done=1;
            if (fb_done && ln_v<15) begin
                ln_v++;
                delay_left=48;
            end
            if (delay_left>0) begin
                delay_left--;
                if (delay_left==0) ln_done=1;
            end
        end
        if (writes!=8192 || clears!=8192 || reads!=9*512)
            $fatal(1,"writes=%d clears=%d reads=%d",writes,clears,reads);
        $display("PASS 16 short lines, 8192 clears, 9 concurrent raster reads");
        // Follow with a synthetic dense scene. A 3000-clock scan fits
        // inside a raster period only if the 512-clock copy overlaps it.
        // Each row emits the same markers, including during display reads.
        for (int t=0;t<226*3200;t++) begin
            @(negedge clk);
            lhbl=t%3200>=640;
            pxl_cen=t%8==7;
            ln_done=0;
            if (t==0) begin
                ln_v=16;
                delay_left=3000;
            end
            if (fb_done && ln_v<239) begin
                ln_v++;
                delay_left=3000;
            end
            if (delay_left>0) begin
                delay_left--;
                if (delay_left==0) ln_done=1;
            end
        end
        if (writes!=240*512 || clears!=240*512)
            $fatal(1,"dense scene missed deadline: writes=%d clears=%d",writes,clears);
        $display("PASS 224 dense lines within 226 raster periods");
        $finish;
    end
endmodule
