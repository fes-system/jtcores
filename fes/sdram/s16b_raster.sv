// SPDX-License-Identifier: GPL-3.0-or-later
// Only the timer needs its simulation start position. Program the character
// RAM through its real write port, without a game image or RAM dump.
`define SIMULATION
`include "jts16_vtimer.v"
`undef SIMULATION

module s16b_raster(
    input  wire        clk, rst, run,
    output wire        lvbl, gfx_cs,
    output wire [11:0] char_addr,
    input  wire [31:0] char_data,
    input  wire        char_ok,
    output wire [ 2:0] expected_slot,
    input  wire [31:0] expected_word,
    output bit         done
);
    bit [2:0] div8;
    bit [11:0] write_pos;
    wire ce = run && div8 == 7;
    wire [8:0] h, v, vrender;
    wire pre_v, pre_h;
    wire [6:0] pixel;

    jts16_vtimer timer (
        .clk, .pxl_cen(ce), .req_57Hz(1'b1), .is_57Hz(),
        .vdump(v), .vrender, .vrender1(), .H(h), .Hinit(), .Vinit(),
        .LHBL(pre_h), .LVBL(pre_v), .HS(), .VS()
    );
    jtframe_blank #(.DLY(2), .DW(15)) blank (
        .clk, .pxl_cen(ce), .preLHBL(pre_h), .preLVBL(pre_v),
        .LHBL(), .LVBL(lvbl), .preLBL(), .rgb_in('0), .rgb_out()
    );
    assign gfx_cs = lvbl || vrender == 0 || vrender[8];

    function automatic logic [3:0] attributes(input logic [10:0] pos);
        return pos[3:0] ^ pos[9:6];
    endfunction
    function automatic logic [2:0] glyph(input logic [10:0] pos);
        return pos[2:0] + pos[8:6];
    endfunction

    // Fill the map once during the controller and programmer tests.
    always @(posedge clk) begin
        if (rst) write_pos <= 0;
        else if (!write_pos[11]) write_pos <= write_pos + 1'd1;
        if (run) div8 <= div8 + 1'd1;
    end
    wire [3:0] attr = attributes(write_pos[10:0]);
    wire [15:0] word = {attr[3], 3'd0, attr[2:0], 6'd0, glyph(write_pos[10:0])};
    jts16_char #(.MODEL(1)) chars (
        .clk, .rst, .pxl_cen(ce), .pxl2_cen(run && div8[1:0] == 3), .alt_en(1'b0),
        .char_cs(!write_pos[11]), .cpu_addr(write_pos[10:0]), .cpu_dout(word),
        .dswn(2'b00), .cpu_din(), .char_ok, .char_addr, .char_data,
        .scr_start(), .rowscr1(), .rowscr2(), .altscr1(), .altscr2(),
        .scr1_hscan('0), .scr2_hscan('0), .colscr1(), .colscr2(), .col_busy1(), .col_busy2(),
        .flip(1'b0), .vrender, .vdump(v), .hdump(h), .pxl(pixel), .debug_bus('0)
    );

    // Derive the reference from the beam alone. Fold the glyph and row
    // into the eight patterns written to the SDRAM model by the bench.
    wire [10:0] pos = {v[7:3], h[8:3]};
    assign expected_slot = glyph(pos) ^ v[2:0];
    wire [2:0] bit_no = ~h[2:0];
    wire [6:0] expected = {attributes(pos), expected_word[{2'd2, bit_no}],
                           expected_word[{2'd1, bit_no}], expected_word[{2'd0, bit_no}]};
    bit started;
    int count, errors;
    always @(posedge clk) begin
        if (!run) begin
            started <= 0;
            count <= 0;
            errors <= 0;
            done <= 0;
        end else if (ce && !done) begin
            if (!write_pos[11]) $fatal(1, "incomplete character map");
            if (v == 0 && h == 191) started <= 1;
            if (started && h >= 192 && v < 224) begin
                if (int'(h) != 192 + count%320 || int'(v) != count/320)
                    $fatal(1, "unexpected beam position h=%0d v=%0d", h, v);
                if (pixel !== expected) errors <= errors + 1;
                count <= count + 1;
                if (h == 511 && v == 223) begin
                    if (count != 320*224-1 || errors != 0 || pixel !== expected)
                        $fatal(1, "wrong pixels in raster: %0d", errors + int'(pixel !== expected));
                    $display("S16B character pixels: %0d checked", count+1);
                    done <= 1;
                end
            end
        end
    end
endmodule
