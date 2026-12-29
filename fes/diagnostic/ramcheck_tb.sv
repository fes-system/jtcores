// SPDX-License-Identifier: GPL-3.0-or-later
// Boot the standalone RAM probe over the real shell. The board test fills
// each location before reading it, so it needs no known power-up contents.
`timescale 1ps/1ps
module ramcheck_tb;
    logic [7:0] rom[2048];
    function automatic [7:0] sample(input int i);
        return rom[i];
    endfunction
    `include "shell.svh"

    // Delay the model's zero-delay launches by half a cycle for pin transit.
    wire [15:0] chip_data;
    wire drive;
    wire [31:0] violations, refreshes, activates, columns;
    logic [15:0] pin_data;
    bit pin_drive;
    always @(posedge clk) begin
        pin_data <= chip_data;
        pin_drive <= drive;
        if (violations != 0) $fatal(1, "chip violation");
    end
    assign dq = pin_drive ? pin_data : 16'hzzzz;
    fes_sdram_chip #(.CLK_PS(19864), .T_INIT_PS(100_000_000), .EXPECT_EMRS(1)) chip (
        .clk(dram_clk), .cke, .cs_n, .ras_n, .cas_n, .we_n, .ba, .a, .dqm,
        .dq_in(dq), .dq_in_oe(dut.u_frame.u_board.u_sdram.u_sdram.dq_oe), .fault('0),
        .dq_out(chip_data), .drive, .violations, .refreshes, .activates, .columns
    );

    `define MAIN dut.u_game.u_game.u_main
    `define GAME dut.u_game.u_game
    bit completed;
    int writes, reads, colours;
    wire acked = !`MAIN.cpu_asn && !`MAIN.DTACKn;
    always @(posedge clk) begin
        completed <= acked;
        if (!dut.game_rst && !`MAIN.cpu_rst && acked && !completed) begin
            if (`GAME.ram_cs) begin
                if (`MAIN.cpu_RnW) begin
                    if (writes != 8192 || reads >= 8192 ||
                        `MAIN.cpu_din !== 16'(8191 - reads))
                        $fatal(1,"work RAM word %d returned %h", reads, `MAIN.cpu_din);
                    reads++;
                end else writes++;
            end
            if (`GAME.pal_cs && !`MAIN.cpu_RnW) begin
                if (reads != 8192) $fatal(1,"unexpected palette write");
                colours++;
            end
        end
        if (de && pixel && !dut.panel && green > 120 && red < 30 && blue < 30 && colours == 2048) begin
            if (dut.milestones != 10'b1111110001)
                $fatal(1,"unexpected startup flags %b", dut.milestones);
            if (dut.memory_events !== 10'b0001111111)
                $fatal(1,"unexpected memory indicators %b", dut.memory_events);
            $display("PASS System 16B %d RAM writes and reads, %d palette writes, green video",reads,colours);
            $finish;
        end
    end

    initial begin
        string file_name;
        if (!$value$plusargs("ROM=%s",file_name)) $fatal(1,"missing +ROM");
        $readmemh(file_name,rom);
        repeat (64) @(posedge refclk);
        reset = 0;
        repeat (12000) @(negedge clk);
        user_cmd('h1e, 1, 0);
        start_file(0);
        bank(0);
        bank(1024);
        while (busy) @(negedge clk);
        finish_file();
        start_file(1);
        send(0);
        send(16'h005e);
        finish_file();
        start_file(254);
        send('hff);
        send('hfd);
        finish_file();
        user_cmd('h1e, 0, 0);
        repeat (10000000) @(posedge clk);
        $fatal(1,"no green, %d writes %d reads %d palette writes", writes,reads,colours);
    end
endmodule
