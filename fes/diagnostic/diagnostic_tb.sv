// SPDX-License-Identifier: GPL-3.0-or-later
// Drive real shell file bursts and user I/O through emu, without game media.
`timescale 1ps/1ps
module diagnostic_tb;
    logic [7:0] rom [2048];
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
    fes_sdram_chip #(.CLK_PS(10416), .T_INIT_PS(100_000_000), .EXPECT_EMRS(1)) chip (
        .clk(dram_clk), .cke, .cs_n, .ras_n, .cas_n, .we_n, .ba, .a, .dqm,
        .dq_in(dq), .dq_in_oe(dut.u_frame.u_board.u_sdram.u_sdram.dq_oe), .fault('0),
        .dq_out(chip_data), .drive, .violations, .refreshes, .activates, .columns
    );

    `define CPU dut.u_game.u_game.u_main
    wire [23:0] address = {`CPU.A,1'b0};
    localparam logic [15:0] vectors[4] = '{16'h00ff, 16'hfffc, 16'h0000, 16'h0100};
    bit written, marker, complete;
    int fetched;
    int traced;
    always @(posedge dut.clk48) begin
        complete <= !`CPU.ASn && !`CPU.DTACKn;
        if (!`CPU.rst && !`CPU.ASn && !`CPU.DTACKn && !complete) begin
            if (traced < 80 && $test$plusargs("trace")) begin
                $display("CPU[%d] %s %h %h",traced,`CPU.RnW ? "read" : "write",address,
                         `CPU.RnW ? `CPU.cpu_din : `CPU.cpu_dout);
                traced++;
            end
            if (fetched < 4) begin
                if (!`CPU.RnW || address != 24'(2*fetched) || `CPU.cpu_din != vectors[fetched])
                    $fatal(1, "bad vector %0d at %h data=%h", fetched, address, `CPU.cpu_din);
                fetched++;
            end
            if (address == 24'hff0010) begin
                if (!`CPU.RnW && `CPU.cpu_dout == 16'hc15a) written <= 1;
                if (`CPU.RnW && written && `CPU.cpu_din == 16'hc15a) marker <= 1;
            end
        end
    end


    task automatic expect_colour(input logic [23:0] rgb);
        int pixels;
        do begin
            @(negedge video_clk);
            if (de && pixel) pixels = {red,green,blue} == rgb ? pixels+1 : 0;
        end while (pixels < 100);
        $display("PASS active video RGB %h",rgb);
    endtask
    task automatic button(input logic [15:0] player_cmd, buttons, input logic [23:0] rgb);
        $display("Pad command %h, buttons %h", player_cmd, buttons);
        user_cmd(player_cmd, buttons, 0);
        expect_colour(rgb);
        user_cmd(player_cmd, 0, 0);
        expect_colour(24'h00ff00);
    endtask
    string fn;
    initial begin
        if (!$value$plusargs("ROM=%s",fn)) $fatal(1,"need +ROM=path");
        $readmemh(fn,rom);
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
        send('h72);
        finish_file();
        user_cmd('h1e, 0, 0);
        wait (marker);
        $display("PASS 68000 reset vectors and $C15A write/read at $FF0010");
        expect_colour(24'h00ff00);
        button(2, 'h010, 24'h0000ff);  // P1 Action
        button(3, 'h001, 24'h0000ff);  // P2 Right
        button(2, 'h800, 24'hffff00);  // P1 Coin
        button(3, 'h400, 24'hff00ff);  // P2 Start
        $display("PASS both controllers, coin and start, %0d refreshes", refreshes);
        $finish;
    end
    initial begin
        repeat (10) begin
            repeat (4000000) @(posedge clk);
            $display("status %t rst=%b hold=%b CPU=%h rd=%b rgb=%h col=%d refresh=%d", $time,
                     `CPU.rst, dut.u_game.hold_rst, address, `CPU.RnW,
                     {red,green,blue}, columns, refreshes);
        end
        $fatal(1, "timeout");
    end
endmodule
