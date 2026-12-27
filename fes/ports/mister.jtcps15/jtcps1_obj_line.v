/* SPDX-FileCopyrightText: 2026 Jose Tejada Gomez
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Date: 13-1-2020 */


module jtcps1_obj_line #(parameter DW=9)
(
    input              clk,
    input              pxl_cen,
    input              flip,

    input      [ 8:0]  hdump,
    input              vdump, // only LSB

    // Line buffer
    input      [ 8:0]  buf_addr,
    input    [DW-1:0]  buf_data,
    input              buf_wr,

    output reg [DW-1:0] pxl
);

reg  [8:0] last_h;
reg        erase;

wire [8:0]    hdf = hdump ^ {9{flip}}; // H dump flipped

// FES: drawing and erasing always write opposite halves. Give each
// half one write port so Quartus can infer single-clock simple dual-port
// RAMs. Delay bank selection and the erase bypass with the registered read.
wire draw = buf_wr && buf_data[3:0]!=4'hf;
wire [8:0] read_addr = erase ? last_h : hdf;
wire [DW-1:0] pixels[0:1];
reg read_bank, erased;
always @(posedge clk) begin
    read_bank <= ~vdump;
    erased    <= erase;
end
wire [DW-1:0] pre_pxl = erased ? {DW{1'b1}} : pixels[read_bank];

genvar b;
generate for (b=0; b<2; b=b+1) begin : line_bank
    wire drawing = vdump == b;
    jtframe_dual_ram #(.DW(DW), .AW(9)) u_line(
        .clk0   ( clk ),
        .data0  ( drawing ? buf_data : {DW{1'b1}} ),
        .addr0  ( drawing ? buf_addr : last_h ),
        .we0    ( drawing ? draw : erase ),
        .q0     (),
        .clk1   ( clk ),
        .addr1  ( read_addr ),
        .data1  ( {DW{1'b0}} ),
        .we1    ( 1'b0 ),
        .q1     ( pixels[b] )
    );
end endgenerate

always @(posedge clk) begin
    if( pxl_cen ) begin
        last_h <= hdf;
        pxl    <= (hdf >= 9'h40 && hdf<9'h1c0) ? pre_pxl : {DW{1'b1}};
        erase  <= 1'b1;
    end else erase <= 1'b0;
end

endmodule