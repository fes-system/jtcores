// SPDX-License-Identifier: GPL-3.0-or-later
// Compare the CPS-1.5 palette against upstream after every clock edge.
module palette_tb;
    bit clk, rst, pxl_cen, vb, hb;
    bit [11:0] pxl_in;
    bit [15:0] pal_raw;
    wire [11:0] pal_addr, ref_addr;
    wire [7:0] red, green, blue, ref_r, ref_g, ref_b;
    wire LVBL, LHBL, ref_v, ref_h;

    jtcps1_pal dut(.*);
    upstream_pal original(.pal_addr(ref_addr), .red(ref_r), .green(ref_g), .blue(ref_b),
                          .LVBL(ref_v), .LHBL(ref_h), .*);

    int cycles;
    bit [2:0] expected_k;
    task automatic tick(input bit enable);
        pxl_cen = enable;
        #1 clk = 1;
        #1 clk = 0;
        cycles++;
        if (rst || enable) expected_k = 0;
        else if (expected_k != 7) expected_k++;
        // Compare every lookup even when blanking masks its RGB output.
        if ({dut.lut_addr, dut.lut_r, dut.lut_g, dut.lut_b} !==
            {original.lut_addr, original.lut_r, original.lut_g, original.lut_b})
            $fatal(1, "palette lookup mismatch at clock %0d, phase %0d", cycles, expected_k);
        if (dut.lut_k !== expected_k ||
            {dut.lut_k, pal_addr, red, green, blue, LVBL, LHBL} !==
            {original.lut_k, ref_addr, ref_r, ref_g, ref_b, ref_v, ref_h})
            $fatal(1, "palette clock=%0d rst=%b cen=%b k=%d/%d rgb=%h/%h blank=%b/%b addr=%h/%h",
                   cycles, rst, enable, dut.lut_k, original.lut_k, {red,green,blue},
                   {ref_r,ref_g,ref_b}, {LVBL,LHBL}, {ref_v,ref_h}, pal_addr, ref_addr);
    endtask

    initial begin
        rst = 1;
        repeat (4) tick(1);
        rst = 0;
        // All brightness and RGB nibbles at the 96 MHz / 8 MHz cadence.
        for (int n = 0; n < 65536; n++) begin
            pxl_in = n[11:0];
            pal_raw = n[15:0];
            tick(1);
            repeat (11) tick(0);
        end
        tick(1);
        if ({red,green,blue} !== 24'hffffff) $fatal(1, "palette did not reach full white");

        // Reset between clocks at every count, including saturation. The
        // blanking shift register has no reset and advances only on enables.
        for (int phase = 7; phase >= 0; phase--) begin
            repeat (phase) tick(0);
            rst = 1;
            #1;
            if ({dut.lut_k,red,green,blue,original.lut_k,ref_r,ref_g,ref_b} !== '0)
                $fatal(1, "palette asynchronous reset at phase %0d", phase);
            tick(phase[0]);
            rst = 0;
            tick(1);
        end

        // Restart on adjacent clocks, in each lookup phase and after long
        // saturated gaps. Change palette data and both blanking inputs mid-pixel.
        for (int n = 0; n < 4096; n++) begin
            int gap;
            gap = n < 32 ? n : $urandom_range(31, 0);
            for (int i = 0; i <= gap; i++) begin
                {vb,hb,pxl_in,pal_raw} = 30'($urandom);
                tick(i == 0);
            end
        end
        $display("PASS CPS-1.5 palette counter, address, RGB and blanking matched upstream for %0d clocks", cycles);
        $finish;
    end
endmodule
