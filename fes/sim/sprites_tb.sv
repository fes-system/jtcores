// SPDX-License-Identifier: GPL-3.0-or-later
// Compare upstream and DE25 sprite RAM at every clock, including reset edges.
module sprites_tb;
    bit clk;
    always #5 clk = ~clk;
    int tick;
    always @(posedge clk) begin
        tick <= tick + 1;
        if (tick > 4_000_000) $fatal(1, "frame timeout");
    end

    // Draw and erase simultaneously on opposite lines. Change flip every
    // two lines so both banks see both directions. Include transparent writes.
    wire pxl_cen = tick % 12 == 11;
    wire [8:0] hdump = 9'(tick / 12);
    wire vdump = (tick / 6144) % 2 != 0;
    wire flip = (tick / 12288) % 2 != 0;
    wire [8:0] buf_addr = tick[8:0];
    wire [11:0] pattern = 12'(tick * 37) ^ tick[19:8];
    wire buf_wr = tick % 7 != 0;
    for (genvar n = 0; n < 2; n++) begin : lines
        localparam DW = n == 0 ? 9 : 12;
        wire [DW-1:0] buf_data = pattern[DW-1:0];
        wire [DW-1:0] expected, actual;
        upstream_line #(.DW(DW)) original(.pxl(expected), .*);
        jtcps1_obj_line #(.DW(DW)) exported(.pxl(actual), .*);
        always @(negedge clk) begin
            if (actual !== expected || exported.pre_pxl !== original.pre_pxl)
                $fatal(1, "DW=%0d tick=%0d line=%b h=%0d flip=%b pre=%h/%h pixel=%h/%h",
                       DW, tick, vdump, hdump, flip, exported.pre_pxl, original.pre_pxl,
                       actual, expected);
        end
    end

    // Use the real CPS-2 frame writer and the connections from jtcps2_obj.
    bit rst = 1, source_bank, fetch = 1;
    bit [8:0] frame_v = 1;
    wire [12:0] oram_addr;
    wire oram_cs, cs, obank;
    jtcps2_obj_frame frame (
        .rst, .clk, .pxl_cen, .vdump(frame_v), .LVBL(1'b1), .obank(source_bank),
        .oram_addr, .oram_cs, .oram_ok(fetch && oram_cs && tick % 5 != 0),
        .oframe_we(cs), .obank_frame(obank)
    );

    function automatic [15:0] word_at(input logic [12:0] addr);
        return (16'(addr) * 16'd4051) ^ 16'hc05a;
    endfunction
    wire clk_cpu = clk, clk_gfx = clk;
    wire [12:0] main_addr = {1'b0, oram_addr[11:0]};
    wire [1:0] dsn = 0;
    wire [15:0] oram_din = word_at(oram_addr);
    wire [9:0] obj_addr = tick[9:0];
    wire objcfg_cs = tick[4];
    wire [2:0] cfg_addr = {2'b10, tick[0]};
    wire [1:0] cfg_dsn = tick[2:1];
    wire [15:0] cpu_dout = tick[15:0];
    typedef struct packed {
        logic [15:0] x, y, code, attr;
        logic [9:0] off_x, off_y;
        logic ok;
    } obj_t;
    obj_t ref_obj, dut_obj;
    upstream_objram original (
        .obj_x(ref_obj.x), .obj_y(ref_obj.y), .obj_code(ref_obj.code),
        .obj_attr(ref_obj.attr), .off_x(ref_obj.off_x), .off_y(ref_obj.off_y),
        .ok(ref_obj.ok), .*
    );
    jtcps2_objram exported (
        .obj_x(dut_obj.x), .obj_y(dut_obj.y), .obj_code(dut_obj.code),
        .obj_attr(dut_obj.attr), .off_x(dut_obj.off_x), .off_y(dut_obj.off_y),
        .ok(dut_obj.ok), .*
    );
    int writes;
    always @(posedge clk) if (cs) begin
        if (original.asel) $fatal(1, "frame write during clear");
        writes <= writes + 1;
    end
    always @(negedge clk) if (ref_obj !== dut_obj)
        $fatal(1, "object tick=%0d rst=%b bank=%b actual=%h expected=%h",
               tick, rst, obank, dut_obj, ref_obj);

    task automatic copy_frame(input bit bank);
        int start;
        start = writes;
        source_bank = bank;
        frame_v = 64;
        @(negedge clk);
        frame_v = 65;
        while (oram_cs) @(negedge clk);
        if (writes - start != 4096) $fatal(1, "incomplete frame");
        frame_v = 0;
        @(negedge clk);
        frame_v = 1;
        // Verify all four fields independently across a whole bank.
        repeat (1024) begin
            logic [12:0] base;
            base = {bank, obj_addr, 2'b00};
            @(negedge clk);
            if ({dut_obj.x, dut_obj.y, dut_obj.code, dut_obj.attr} !==
                {word_at(base), word_at(base+13'd1), word_at(base+13'd2), word_at(base+13'd3)})
                $fatal(1, "object bank %b offset %h", bank, base);
        end
    endtask
    initial begin
        repeat (2050) @(negedge clk);
        rst = 0;
        copy_frame(0);
        copy_frame(1);
        // Reset a populated buffer. A short pulse exercises partial clearing.
        rst = 1;
        repeat (37) @(negedge clk);
        rst = 0;
        copy_frame(1);
        // Keep the frame writer stalled while reading both cleared banks.
        fetch = 0;
        rst = 1;
        repeat (2050) @(negedge clk);
        rst = 0;
        repeat (2) begin
            @(negedge clk);
            repeat (1024) begin
                @(negedge clk);
                if ({dut_obj.x, dut_obj.y} !== 32'b0)
                    $fatal(1, "coordinates survived reset");
            end
            frame_v = 0;
        end
        $display("PASS CPS-1/2 line RAM (9/12 bits), flip, CPS-2 object RAM, %0d frame writes", writes);
        $finish;
    end
endmodule
