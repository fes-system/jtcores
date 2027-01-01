// SPDX-License-Identifier: GPL-3.0-or-later
// Drive real shell file bursts and user I/O through emu, without game media.
`timescale 1ps/1ps
module transfer_tb;
`ifndef JTFRAME_SDRAM96
    localparam int WIDTH = 320, HEADER = `JTFRAME_HEADER;
`else
    localparam int WIDTH = 384, HEADER = `JTFRAME_HEADER;
`endif
    function automatic [7:0] sample(input int i);
        // Keep the entire synthetic payload below the first bank boundary.
        if (i < HEADER) return (i < 10 && !i[0]) ? 8'h10 : 8'h00;
        return 8'(i ^ (i >> 8));
    endfunction

    `include "shell.svh"

`ifdef CPS2
    // The exported XY memories share the reset sweep and frame write port.
    always @(posedge dut.u_game.u_game.u_video.u_obj.clk)
        if (dut.u_game.u_game.u_video.u_obj.u_objram.asel &&
            dut.u_game.u_game.u_video.u_obj.oframe_we)
            $fatal(1, "frame write overlaps sprite clear");
`endif
    int received, accepted, writes, refreshes;
    bit checking;
    always @(posedge clk) begin
        if (bus[32] || dut.DDRAM_WE || dut.DDRAM_RD) $fatal(1, "unexpected wide or DDR I/O");
        if (checking && !dut.game_rst) $fatal(1, "early reset release");
        if (dut.ioctl_rom && dut.ioctl_wr) begin
            if (dut.ioctl_addr != received || dut.ioctl_dout != sample(received))
                $fatal(1, "ingress %d addr %h byte %h",received,dut.ioctl_addr,dut.ioctl_dout);
            received++;
        end
        if (dut.prog_we && dut.prog_ack) begin
            if (dut.prog_addr != (accepted >> 1) || dut.prog_ba != 0 ||
                dut.prog_mask != (accepted[0] ? 1 : 2) ||
                dut.prog_data != {2{sample(HEADER+accepted)}})
                $fatal(1, "program %d ba %d addr %h mask %b data %h",
                       accepted,dut.prog_ba,dut.prog_addr,dut.prog_mask,dut.prog_data);
            accepted++;
        end
    end
    always @(posedge dram_clk) if (checking && !cs_n) begin
        if ({ras_n,cas_n,we_n} == 3'b001) refreshes++;
        if ({ras_n,cas_n,we_n} == 3'b100) begin
            if (dqm != (writes[0] ? 1 : 2) || dq != {2{sample(HEADER+writes)}})
                $fatal(1, "SDRAM write %d dqm %b dq %h",writes,dqm,dq);
            writes++;
        end
    end

    // Check a complete native frame once timing has settled after reset.
    task automatic raster;
        int lines, width;
        bit prev_de, prev_vs;
        @(posedge vs);
        @(negedge vs);
        do begin
            @(negedge video_clk);
            if (pixel) begin
                if (de) width++;
                if (prev_de && !de) begin
                    if (width != WIDTH) $fatal(1, "line %d width %d", lines, width);
                    width = 0;
                    lines++;
                end
                prev_de = de;
                prev_vs = vs;
            end
        end while (!prev_vs);
        if (lines != 224) $fatal(1, "active lines %d", lines);
        $display("PASS native raster %0d x 224", WIDTH);
    endtask
    initial begin
        // Lose lock between core edges. Assertion must not require a clock;
        // release takes two lock-sampling edges and then two fast edges.
        repeat (48) @(negedge dut.clk96);
        if (!dut.lock_ready[1]) $fatal(1, "initial PLL lock");
        dut.pll.lost_lock = 1;
        #100;
        if (dut.lock_stable != 0 || dut.lock_ready != 0) $fatal(1, "PLL lock loss");
        dut.pll.lost_lock = 0;
        @(posedge dut.clk_lock);
        #100;
        if (dut.lock_stable != 1 || dut.lock_ready != 0) $fatal(1, "first lock sample");
        @(posedge dut.clk_lock);
        #100;
        if (dut.lock_stable != 3 || dut.lock_ready != 0) $fatal(1, "second lock sample");
        @(posedge dut.clk96);
        #100;
        if (dut.lock_ready != 1) $fatal(1, "first PLL edge");
        @(posedge dut.clk96);
        #100;
        if (dut.lock_ready != 3) $fatal(1, "second PLL edge");
        $display("PASS asynchronous PLL lock loss and timed two-stage release");
        repeat (64) @(posedge refclk);
        reset = 0;
        repeat (12000) @(negedge clk);
        user_cmd('h1e, 1, 0);
        checking = 1;
        user_cmd(2, 'hff0, 0);
        user_cmd(3, 'h812, 0);
        user_cmd('h1a, 0, 'h8141);
`ifdef FES_NATIVE_STICKS
        user_cmd('h3d, 0, 'h9367);
        if (dut.joyana_l1 != 'h8141 || dut.joyana_r1 != 'h9367 ||
            dut.u_frame.joystick1 != 'hff0 || dut.u_frame.joystick2 != 'h812)
            $fatal(1, "native sticks must not force digital directions");
        user_cmd('h1a, 0, 0);
        user_cmd('h3d, 0, 0);
`else
        if (dut.u_frame.joystick1 != 'hff9 || dut.u_frame.joystick2 != 'h812)
            $fatal(1, "controls %h %h",dut.u_frame.joystick1,dut.u_frame.joystick2);
`endif
        user_cmd(2, 6, 0);
        if (dut.u_frame.joystick1 != 6) $fatal(1, "D-pad priority");
        start_file(0);
        for (int i=0; i<4096; i+=1024) bank(i);
        while (busy) @(negedge clk);
        finish_file();
        repeat (128) @(negedge clk);
        if (received != 4096 || accepted != 4096-HEADER || writes != 4096-HEADER || !refreshes)
            $fatal(1, "received=%d accepted=%d writes=%d refreshes=%d",received,accepted,writes,refreshes);
        start_file(1);
        send(0);
        send('h72);
        finish_file();
        start_file(254);
        send('h5a);
        send('ha5);
        finish_file();
        if (dut.u_frame.game_vol != 'h72 || dut.u_frame.hps_dipsw[15:0] != 'ha55a)
            $fatal(1, "mod or DIP setting");
`ifdef JTFRAME_SDRAM96
        // The Linux driver restores the serial EEPROM last, then reads it
        // through FIO_FILE_TX in the opposite direction when saving.
        start_file(2);
        for (int i=0; i<128; i++) send(16'(i ^ 'hca));
        finish_file();
`endif
        checking = 0;
        user_cmd('h1e, 0, 0);
        repeat (1024) @(negedge clk);
        if (dut.game_rst) $fatal(1, "game held in reset");
        $display("PASS two pads, %0d bytes, %0d SDRAM writes, %0d refreshes, mod, DIP, reset",
                 received,writes,refreshes);
`ifdef JTFRAME_SDRAM96
        fio('h55, 2);
        fio('h53, 'haa);
        gp[18] = 1;
        send('h54);
        for (int i=0; i<128; i++) begin
            send(0);
            if (bus[7:0] != 8'(i ^ 'hca)) $fatal(1, "EEPROM[%d]=%h",i,bus[7:0]);
        end
        finish_file();
        $display("PASS 128-byte EEPROM restore and upload");
`endif
        raster();
`ifdef JTS16_MAIN
        // The short file only touches bank zero. A valid raster and
        // release from reset do not imply that later banks were written.
        if (dut.programmed != 4'b0001 || !dut.released || dut.panel)
            $fatal(1, "wrong startup milestones or panel enabled by default");
        user_cmd('h1e, 'h800, 0);
        @(negedge dut.LHBL);
        wait(dut.LVBL && dut.LHBL && dut.board_y == 4);
        wait(dut.board_x == 12);
        if (!dut.panel || dut.u_frame.game_g != '1 || |{dut.u_frame.game_r,dut.u_frame.game_b})
            $fatal(1, "first stripe did not report the SDRAM write");
        wait(dut.board_x == 44);
        if (!dut.panel || dut.u_frame.game_r != '1 || |{dut.u_frame.game_g,dut.u_frame.game_b})
            $fatal(1, "unwritten bank marked as written");
        wait(dut.board_y == 160 && dut.board_x == 12);
        if (!dut.panel || dut.indicators != dut.memory_events ||
            dut.u_frame.game_g != {5{dut.memory_events[0]}} ||
            dut.u_frame.game_r != {5{!dut.memory_events[0]}})
            $fatal(1, "wrong readback stripe");
        user_cmd('h1e, 0, 0);
        if (dut.status[11] || dut.game_rst ||
            {dut.u_frame.game_r,dut.u_frame.game_g,dut.u_frame.game_b} != {dut.red,dut.green,dut.blue})
            $fatal(1, "board status changed the game or did not close");
        $display("PASS System 16 board status on and off");
`endif
        $finish;
    end
    initial begin
        repeat (6000000) @(posedge transport);
        $fatal(1, "timeout at %d bytes", received);
    end
endmodule
