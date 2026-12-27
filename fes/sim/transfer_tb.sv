// SPDX-License-Identifier: GPL-3.0-or-later
// Drive real shell file bursts and user I/O through emu, without game media.
`timescale 1ps/1ps
module transfer_tb;
    bit transport, refclk, reset = 1;
    always #5000 transport = ~transport;
    always #10000 refclk = ~refclk;

    tri [45:0] bus;
    wire clk = bus[36];
    wire selected, ack, active, file_clk, ready, busy, fault;
    wire [15:0] file_din;
    bit [31:0] gp = 32'h80000000, wdata;
    bit data_write, commit;
    wire video_clk, pixel, hs, vs, de, f1;
    wire dram_clk, cs_n, ras_n, cas_n, we_n;
    wire [1:0] dqm;
    tri [15:0] dq;
    assign bus[45:38] = {f1, vs, transport, video_clk, pixel, de, hs, vs};

    fes_mister_file_burst burst (
        .transport_clk(transport), .data_write(data_write), .commit_write(commit),
        .writedata(wdata), .ready(ready), .busy(busy), .fault(fault),
        .core_clk(clk), .data_selected(selected), .io_ack(ack),
        .active(active), .file_clk(file_clk), .file_din(file_din)
    );
    fes_mister_hps_link link (
        .clk(clk), .gp_out(gp), .gp_in(), .file_active(active),
        .file_clk(file_clk), .file_din(file_din), .data_selected(selected),
        .io_ack_out(ack), .io_din(bus[31:16]), .io_strobe(bus[33]),
        .io_uio(bus[34]), .io_fpga(bus[35]), .io_dout(bus[15:0]),
        .io_wide(bus[32]), .io_wait(bus[37]), .osd_status(), .out_vs(vs), .core_vs(vs)
    );
    emu dut (
        .CLK_50M(refclk), .RESET(reset), .HPS_BUS(bus),
        .HDMI_WIDTH(12'd1280), .HDMI_HEIGHT(12'd720), .CLK_AUDIO(1'b0),
        .SD_MISO(1'b1), .SD_CD(1'b1), .USER_IN('1), .OSD_STATUS(1'b0),
        .UART_CTS(1'b0), .UART_RXD(1'b1), .UART_DSR(1'b0),
        .DDRAM_BUSY(1'b0), .DDRAM_DOUT('0), .DDRAM_DOUT_READY(1'b0),
        .CLK_VIDEO(video_clk), .CE_PIXEL(pixel), .VGA_DE(de),
        .VGA_VS(vs), .VGA_HS(hs), .VGA_F1(f1),
        .SDRAM_CLK(dram_clk), .SDRAM_nCS(cs_n), .SDRAM_nRAS(ras_n),
        .SDRAM_nCAS(cas_n), .SDRAM_nWE(we_n), .SDRAM_DQ(dq),
        .SDRAM_DQML(dqm[0]), .SDRAM_DQMH(dqm[1])
    );

    task automatic send(input logic [15:0] data);
        @(negedge clk);
        gp[15:0] = data;
        gp[17] = 1;
        do @(negedge clk); while (!ack);
        gp[17] = 0;
        do @(negedge clk); while (ack);
    endtask
    task automatic deselect;
        gp = 32'h80000000;
        repeat (4) @(negedge clk);
    endtask
    task automatic user_cmd(input logic [15:0] cmd, lo, hi);
        gp[20] = 1;
        send(cmd);
        send(lo);
        send(hi);
        deselect();
    endtask
    task automatic fio(input logic [15:0] cmd, arg);
        gp[18] = 1;
        send(cmd);
        send(arg);
        deselect();
    endtask
    task automatic start_file(input logic [15:0] idx);
        fio('h55, idx);
        fio('h53, 1);
        gp[18] = 1;
        send('h54);
    endtask
    task automatic finish_file;
        deselect();
        fio('h53, 0);
    endtask

    function automatic [7:0] sample(input int i);
        // Keep the entire synthetic payload below the first bank boundary.
        if (i < 64) return (i < 10 && !i[0]) ? 8'h10 : 8'h00;
        return 8'(i ^ (i >> 8));
    endfunction
    task automatic bank(input int offset);
        do @(negedge transport); while (!ready);
        for (int i = offset; i < offset+1024; i += 2) begin
            wdata = {8'd0, sample(i+1), 8'd0, sample(i)};
            data_write = 1;
            @(negedge transport);
        end
        data_write = 0;
        commit = 1;
        wdata = 1024;
        @(negedge transport);
        commit = 0;
    endtask

    int received, accepted, writes, refreshes;
    bit checking;
    always @(posedge transport) if (fault) $fatal(1, "file burst refused");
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
                dut.prog_data != {2{sample(64+accepted)}})
                $fatal(1, "program %d ba %d addr %h mask %b data %h",
                       accepted,dut.prog_ba,dut.prog_addr,dut.prog_mask,dut.prog_data);
            accepted++;
        end
    end
    always @(posedge dram_clk) if (checking && !cs_n) begin
        if ({ras_n,cas_n,we_n} == 3'b001) refreshes++;
        if ({ras_n,cas_n,we_n} == 3'b100) begin
            if (dqm != (writes[0] ? 1 : 2) || dq != {2{sample(64+writes)}})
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
                    if (width != 384) $fatal(1, "line %d width %d", lines, width);
                    width = 0;
                    lines++;
                end
                prev_de = de;
                prev_vs = vs;
            end
        end while (!prev_vs);
        if (lines != 224) $fatal(1, "active lines %d", lines);
        $display("PASS native raster 384 x 224");
    endtask
    initial begin
        repeat (64) @(posedge refclk);
        reset = 0;
        repeat (12000) @(negedge clk);
        user_cmd('h1e, 1, 0);
        checking = 1;
        user_cmd(2, 'hff0, 0);
        user_cmd(3, 'h812, 0);
        user_cmd('h1a, 0, 'h8141);
        if (dut.u_frame.joystick1 != 'hff9 || dut.u_frame.joystick2 != 'h812)
            $fatal(1, "controls %h %h",dut.u_frame.joystick1,dut.u_frame.joystick2);
        user_cmd(2, 6, 0);
        if (dut.u_frame.joystick1 != 6) $fatal(1, "D-pad priority");
        start_file(0);
        for (int i=0; i<4096; i+=1024) bank(i);
        while (busy) @(negedge clk);
        finish_file();
        repeat (128) @(negedge clk);
        if (received != 4096 || accepted != 4032 || writes != 4032 || !refreshes)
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
        // The Linux driver restores the serial EEPROM last, then reads it
        // through FIO_FILE_TX in the opposite direction when saving.
        start_file(2);
        for (int i=0; i<128; i++) send(16'(i ^ 'hca));
        finish_file();
        checking = 0;
        user_cmd('h1e, 0, 0);
        repeat (1024) @(negedge clk);
        if (dut.game_rst) $fatal(1, "game held in reset");
        $display("PASS two pads, %0d bytes, %0d SDRAM writes, %0d refreshes, mod, DIP, reset",
                 received,writes,refreshes);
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
        raster();
        $finish;
    end
    initial begin
        repeat (6000000) @(posedge transport);
        $fatal(1, "timeout at %d bytes", received);
    end
endmodule
