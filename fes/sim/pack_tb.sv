// SPDX-License-Identifier: GPL-3.0-or-later
// Compare all addresses of the packed OutRun sprite store against JTFRAME.
// Feed both controllers the same 14-bit sprite pixels and raster timing.
`timescale 1ns/1ps
module pack_tb;
    bit clk, rst=1, pxl_cen, lhbl, ln_done, frame;
    bit [7:0] vrender, ln_v;
    bit [15:0] fb_din;
    bit vs, fb_blank, fb_keep;
    bit [7:0] st_addr;
    wire [15:0] qa,qb;
    wire [8:0] wa,wb,ra,rb;
    wire ca,cb,da,db,la,lb,sa,sb;
    wire [7:0] ta,tb;
    reference original(.fb_addr(wa),.rd_addr(ra),.fb_dout(qa),.fb_clr(ca),.fb_done(da),.line(la),.scr_we(sa),.st_dout(ta),.*);
    jtframe_lfbuf_bram_ctrl packed_ram(.fb_addr(wb),.rd_addr(rb),.fb_dout(qb),.fb_clr(cb),.fb_done(db),.line(lb),.scr_we(sb),.st_dout(tb),.*);
    always #1 clk=~clk;
    bit seen[0:262143], read_back[0:262143];
    int written, checked;
    always @(posedge clk) if (!rst) begin
        if ({wa,ra,qa,ca,da,la,sa,ta} !== {wb,rb,qb,cb,db,lb,sb,tb}) $fatal(1,"output mismatch");
        if (original.bram_wr && !seen[original.bram_addr]) begin
            written++;
            seen[original.bram_addr]=1;
        end
        if (original.bram_rd && seen[original.bram_addr] && !read_back[original.bram_addr]) begin
            checked++;
            read_back[original.bram_addr]=1;
        end
    end
    initial begin
        repeat (8) @(negedge clk);
        rst=0;
        // Measure the horizontal period before issuing the first request.
        // Otherwise it stalls into the second line, where a new request
        // interrupts the upstream erase. clear_tb checks that case separately.
        for (int t=0;t<3200;t++) begin
            @(negedge clk);
            lhbl=t>=640;
            pxl_cen=(t%8)==7;
        end
        for (int n=0;n<1024;n++) begin
            frame=n[8]; vrender=n[7:0]; ln_v=vrender;
            for (int t=0;t<3200;t++) begin
                @(negedge clk);
                lhbl=t>=640;
                pxl_cen=(t%8)==7;
                ln_done=t==900;
                st_addr=t[7:0];
                fb_din={2'b0,14'($urandom)};
            end
        end
        if(written!=262144 || checked!=262144) $fatal(1,"coverage %d %d",written,checked);
        $display("PASS all %d addresses written and read, 3276800 transfer clocks",checked);
        $finish;
    end
endmodule
