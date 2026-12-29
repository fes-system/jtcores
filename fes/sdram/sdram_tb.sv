// SPDX-License-Identifier: GPL-3.0-or-later
// Real JTFRAME CPS bank mix, programmer and refresh controller, one DE25 chip.
module sdram_tb #(parameter integer AW = 22);
    bit clk, rst = 1, prog_en, prog_we, prog_rd, lvbl;
    wire init, prog_ack, prog_dst, prog_dok, prog_rdy;
    logic [AW-1:0] prog_addr;
    logic [1:0] prog_ba, prog_dsn;
    logic [15:0] prog_data;
    bit [3:0] rd, wr;
    logic [AW-1:0] addr [4];
    logic [15:0] din;
    logic [1:0] dsn;
    wire [3:0] ack, dst, dok, rdy;
    wire [15:0] dout;
    tri [15:0] dq;
    wire [12:0] a;
    wire [1:0] ba, dqm;
    wire cke, cs_n, ras_n, cas_n, we_n;
    wire [15:0] chip_data;
    wire drive;
    wire [31:0] violations, refreshes, activates, columns;
    logic [15:0] pin_data;
    bit pin_drive;
    bit clk_dq;
    int cycles;
    // Round down to whole ps. The chip launches on the falling edge.
`ifdef S16B
    localparam int HALF_PERIOD = 9931, PHASE = 7862;
    localparam logic [12:0] MODE = 13'h231;
`else
    localparam int HALF_PERIOD = 5208, PHASE = 7500;
    localparam logic [12:0] MODE = 13'h232;
`endif
    localparam int WINDOW = int'((64'd64_000_000_000 + 2*HALF_PERIOD-1) / (2*HALF_PERIOD));

    always #HALF_PERIOD clk = !clk;
    initial begin
        #PHASE;
        forever #HALF_PERIOD clk_dq = !clk_dq;
    end
    // Delay the pin data by half a controller period for board transit.
    always @(posedge clk) begin
        pin_data <= chip_data;
        pin_drive <= drive;
        cycles <= cycles + 1;
        if (violations != 0) $fatal(1, "chip violation");
        if (cycles > 7000000) $fatal(1, "timeout");
    end
`ifdef S16B
    // Also exercise a later arrival, 5 ns beyond the nominal model.
    bit late;
    initial late = $test$plusargs("late");
    wire [16:0] slower;
    assign #5000 slower = {pin_drive, pin_data};
    wire [16:0] arrival = late ? slower : {pin_drive, pin_data};
    assign dq = arrival[16] ? arrival[15:0] : 16'hzzzz;
`else
    assign dq = pin_drive ? pin_data : 16'hzzzz;
`endif

    always @(negedge clk) begin
        if (!rst && !cs_n && !ras_n && !cas_n && !we_n) begin
            if (!((ba == 0 && a == MODE) || (ba == 2 && a == 0)))
                $fatal(1, "wrong mode register bank=%0d data=%h", ba, a);
        end
    end

    jtframe_board_sdram #(.SDRAMW(AW)) dut (
        .rst, .clk, .clk_dq, .lvbl, .init,
        .prog_en, .prog_addr, .prog_data, .prog_dsn, .prog_ba, .prog_we, .prog_rd,
        .prog_dok, .prog_rdy, .prog_dst, .prog_ack,
        .ba0_addr(addr[0]), .ba1_addr(addr[1]), .ba2_addr(addr[2]), .ba3_addr(addr[3]),
        .ba_rd(rd), .ba_wr(wr), .ba0_din(din), .ba0_dsn(dsn),
        .ba1_din('0), .ba2_din('0), .ba3_din('0),
        .ba1_dsn('0), .ba2_dsn('0), .ba3_dsn('0),
        .ba_ack(ack), .ba_dst(dst), .ba_dok(dok), .ba_rdy(rdy), .dout,
        .burst_addr('0), .burst_ba('0), .burst_rd('0), .burst_wr('0), .burst_din('0),
        .burst_ack(), .burst_rdy(), .burst_dst(), .burst_dok(),
        .sdram_dq(dq), .sdram_a(a), .sdram_ba(ba), .sdram_dqml(dqm[0]), .sdram_dqmh(dqm[1]),
        .sdram_nwe(we_n), .sdram_ncas(cas_n), .sdram_nras(ras_n), .sdram_ncs(cs_n), .sdram_cke(cke)
    );

    fes_sdram_chip #(.CLK_PS(2*HALF_PERIOD), .T_INIT_PS(100_000_000), .EXPECT_EMRS(1)) chip (
        .clk(!clk), .cke, .cs_n, .ras_n, .cas_n, .we_n, .ba, .a, .dqm,
        .dq_in(dq), .dq_in_oe(dut.u_sdram.dq_oe), .fault('0),
        .dq_out(chip_data), .drive, .violations, .refreshes, .activates, .columns
    );

    // Include the top row, the extra CPS-2 column bit, and adjacent columns.
    function automatic logic [AW-1:0] address(input int slot);
        return (AW'(slot[2]) << (AW-1)) | (AW'(slot[1]) << (AW-2)) | (AW'(slot[0]) << 2);
    endfunction

    logic [15:0] expected [4][8][4];
    task automatic program_word(input int bank, slot, beat);
        prog_addr = address(slot) + AW'(beat);
        prog_ba = bank[1:0];
        expected[bank][slot][beat] = {4'hd, bank[1:0], slot[2:0], beat[1:0], 5'h1f} ^ 16'(beat*17);
        // MiSTer downloads bytes with replicated data and opposite masks.
        for (int lane=0; lane<2; lane++) begin
            prog_dsn = lane == 0 ? 2'b10 : 2'b01;
            prog_data = {2{expected[bank][slot][beat][lane*8+:8]}};
            prog_we = 1;
            do @(negedge clk); while (!prog_ack);
            prog_we = 0;
        end
    endtask

    task automatic write_byte(input int slot, input logic [1:0] mask, input logic [15:0] word);
        addr[0] = address(slot);
        din = word;
        dsn = mask;
        wr[0] = 1;
        do @(negedge clk); while (!ack[0]);
        wr[0] = 0;
        if (!mask[0]) expected[0][slot][0][7:0] = word[7:0];
        if (!mask[1]) expected[0][slot][0][15:8] = word[15:8];
        do @(negedge clk); while (!rdy[0]);
    endtask

    task automatic read_bank(input int bank, slot);
        int beats;
        beats = MODE == 13'h231 || bank == 1 ? 2 : 4;
        addr[bank] = address(slot);
        rd[bank] = 1;
        do @(negedge clk); while (!ack[bank]);
        rd[bank] = 0;
        do @(negedge clk); while (!dst[bank]);
        for (int i=0; i<beats; i++) begin
            if (i != 0) @(negedge clk);
            if (!dok[bank] || dst[bank] != (i == 0) || rdy[bank] != (i == beats-1)
                || dout !== expected[bank][slot][i])
                $fatal(1, "bank=%0d slot=%0d beat=%0d expected=%h got=%h dst=%b dok=%b rdy=%b",
                       bank, slot, i, expected[bank][slot][i], dout, dst, dok, rdy);
        end
    endtask

    initial begin
        int start, before_refresh;
        repeat (8) @(negedge clk);
        rst = 0;
        while (init) @(negedge clk);
        start = cycles;
        before_refresh = refreshes;
        prog_en = 1;
        repeat (2) @(negedge clk);
        for (int b=0; b<4; b++)
            for (int s=0; s<8; s++)
                for (int j=0; j<4; j++)
                    program_word(b, s, j);
        while (!prog_rdy) @(negedge clk);
        prog_en = 0;
        repeat (5) @(negedge clk);
        for (int i=0; i<8; i++) begin
            read_bank(0, i);
            write_byte(i, 2'b01, 16'h12ef);
            read_bank(0, i);
            write_byte(i, 2'b10, 16'hab34);
            read_bank(0, i);
        end
        fork
            for (int i=0; i<4096; i++) begin
                if (i%3 == 0) write_byte(i%8, i[0] ? 2'b10 : 2'b01, 16'(i));
                read_bank(0, i%8);
            end
            for (int i=0; i<4096; i++) read_bank(1, i%8);
            for (int i=0; i<4096; i++) read_bank(2, i%8);
            for (int i=0; i<4096; i++) read_bank(3, i%8);
        join
        // Pause transfers for the rest of a refresh window then reread.
        while (cycles - start < WINDOW) @(negedge clk);
        if (refreshes-before_refresh < 8192) $fatal(1, "too few refreshes");
        before_refresh = refreshes - before_refresh;
        for (int b=0; b<4; b++) read_bank(b, 7);
        $display("PASS AW=%0d refreshes=%0d activates=%0d columns=%0d violations=%0d",
                 AW, before_refresh, activates, columns, violations);
        $finish;
    end
endmodule
