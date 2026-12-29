// SPDX-License-Identifier: GPL-3.0-only
// System 16B work RAM, object list and sprite line stores. The DE25 PLL
// supplies aligned 50.347 and 100.694 MHz clocks. Agilex 5 cannot return
// OLD_DATA across the ports of a bidirectional M20K. Read on the common
// edge, then commit both writes on the intermediate fast edge. Consumers
// sample at the next game edge, as they do with JTFRAME dual-port RAM.
module fes_s16b_ram #(
    parameter AW=10, DW=16, LANES=2
)(
    input clk, clk96,
    input [AW-1:0] addr0, addr1,
    input [DW-1:0] data0, data1,
    input [LANES-1:0] we0, we1,
    output reg [DW-1:0] q0, q1
);
    localparam W = DW/LANES;
    reg cycle = 0, seen = 0;
    reg [AW-1:0] a0, a1;
    reg [DW-1:0] d0, d1;
    reg [LANES-1:0] w0, w1;
    always @(posedge clk) begin
        cycle <= ~cycle;
        a0 <= addr0;
        a1 <= addr1;
        d0 <= data0;
        d1 <= data1;
        w0 <= we0;
        w1 <= we1;
    end
    always @(posedge clk96) seen <= cycle;
    wire commit = seen != cycle;
    wire [AW-1:0] index0 = commit ? a0 : addr0;
    wire [AW-1:0] index1 = commit ? a1 : addr1;

    genvar i;
    generate for (i=0; i<LANES; i=i+1) begin : lane
        // Reads and writes are on separate edges. Ignore the M20K output
        // from the write phase. In a double write to one byte, port 1 wins.
        wire [W-1:0] b0 = d0[i*W+:W], b1 = d1[i*W+:W];
        wire write0 = commit && w0[i] && !(w1[i] && a0 == a1);
        wire write1 = commit && w1[i];
`ifdef FES_JTFRAME_SIM
        reg [W-1:0] mem[0:(1<<AW)-1], r0, r1;
        always @(posedge clk96) begin
            r0 <= mem[index0];
            r1 <= mem[index1];
            if (write0) mem[index0] <= b0;
            if (write1) mem[index1] <= b1;
        end
`else
        wire [W-1:0] r0, r1;
        altsyncram #(
            .intended_device_family("Agilex 5"), .ram_block_type("M20K"),
            .operation_mode("BIDIR_DUAL_PORT"),
            .width_a(W), .widthad_a(AW), .numwords_a(1<<AW),
            .width_b(W), .widthad_b(AW), .numwords_b(1<<AW),
            .address_reg_b("CLOCK0"), .indata_reg_b("CLOCK0"),
            .wrcontrol_wraddress_reg_b("CLOCK0"), .rdcontrol_reg_b("CLOCK0"),
            .outdata_reg_a("UNREGISTERED"), .outdata_reg_b("UNREGISTERED"),
            .read_during_write_mode_mixed_ports("DONT_CARE"),
            .power_up_uninitialized("FALSE")
        ) ram (
            .clock0(clk96), .clock1(1'b1),
            .address_a(index0), .data_a(b0), .wren_a(write0), .q_a(r0),
            .address_b(index1), .data_b(b1), .wren_b(write1), .q_b(r1),
            .rden_a(1'b1), .rden_b(1'b1), .byteena_a(1'b1), .byteena_b(1'b1),
            .aclr0(1'b0), .aclr1(1'b0), .addressstall_a(1'b0), .addressstall_b(1'b0),
            .clocken0(1'b1), .clocken1(1'b1), .clocken2(1'b1), .clocken3(1'b1)
        );
`endif
        always @(posedge clk96) if (commit) begin
            q0[i*W+:W] <= w0[i] ? b0 : r0;
            q1[i*W+:W] <= w1[i] ? b1 : r1;
        end
    end endgenerate
endmodule
