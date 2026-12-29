// SPDX-License-Identifier: GPL-3.0-only
// Check incomplete, corrupt and stale samples independently of the CPU.
module s16b_readback_tb;
    bit clk, rst = 1;
    bit [25:0] ioctl_addr;
    bit [7:0] ioctl_dout;
    bit ioctl_rom, ioctl_wr, ioctl_ram;
    bit [18:1] addr;
    bit [15:0] rom_data, work_din, work_dout;
    bit rom_read;
    bit [1:0] work_we;
    bit [3:0] activity;
    wire [9:0] indicators;
    always #5 clk = !clk;
    fes_s16b_readback dut(.*);

    task automatic tick;
        @(negedge clk);
    endtask
    task automatic load(input logic [25:0] pos, input logic [7:0] data);
        ioctl_rom = 1;
        ioctl_wr = 1;
        ioctl_addr = pos;
        ioctl_dout = data;
        tick();
        ioctl_rom = 0;
        ioctl_wr = 0;
    endtask
    initial begin
        load(0,0);
        load(32,'ha5);
        load(33,'h31);
        load(34,0);
        rst = 0;
        rom_read = 1;
        addr = 1;
        tick();
        if (|indicators) $fatal(1,"incomplete word matched");
        addr = 0;
        rom_data = 'h31a5;
        tick();
        if (indicators != 1) $fatal(1,"good word missed");
        rom_data = 'h31a4;
        tick();
        rom_data = 'h31a5;
        tick();
        if (|indicators) $fatal(1,"bad word forgotten");
        rst = 1;
        load(0,0);
        rst = 0;
        tick();
        if (|indicators) $fatal(1,"stale match on new load");
        rom_read = 0;
        work_we = 1;
        work_din = 'h12cd;
        tick();
        work_we = 2;
        work_din = 'hab34;
        tick();
        work_we = 0;
        activity = 1;
        tick();
        activity = 0;
        addr = 14;
        work_dout = 'habcd;
        tick();
        if (indicators != 10'h050) $fatal(1,"work byte lanes or read timing");
        activity = 1;
        addr = 0;
        tick();
        work_dout = 'habce;
        tick();
        work_dout = 'habcd;
        tick();
        if (indicators != 10'h040) $fatal(1,"work mismatch forgotten");
        rst = 1;
        tick();
        if (|indicators) $fatal(1,"reset missed");
        $display("PASS System 16B reset vectors, stale reads and work RAM errors");
        $finish;
    end
endmodule
