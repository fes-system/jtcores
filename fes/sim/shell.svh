// SPDX-License-Identifier: GPL-3.0-or-later
// Drive emu through the same two clocks, HPS link and burst banks as the
// DE25 shell. The including bench supplies sample(i) for its own ROM.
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
    wire [12:0] a;
    wire [1:0] ba;
    wire cke;
    wire [7:0] red, green, blue;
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
        .SDRAM_A(a), .SDRAM_BA(ba), .SDRAM_CKE(cke),
        .VGA_R(red), .VGA_G(green), .VGA_B(blue),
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

    always @(posedge transport) if (fault) $fatal(1, "file burst refused");
