// SPDX-License-Identifier: GPL-3.0-or-later
// Compare both phases, including changes to the PCM filter between samples.
module pole_tb;
    bit clk, rst, sample;
    bit signed [15:0] sin;
    bit [14:0] a;
    wire signed [15:0] low, ref_low;
    wire signed [16:0] high, ref_high;

    jtframe_pole  #(.WA(15)) dut(.sout(low), .*);
    upstream_pole #(.WA(15)) ref_lp(.sout(ref_low), .*);
    jtframe_pole  #(.WA(15), .HIGHPASS(1)) hp(.sout(high), .*);
    upstream_pole #(.WA(15), .HIGHPASS(1)) ref_hp(.sout(ref_high), .*);

    task automatic tick;
        #1 clk = 1;
        #1 clk = 0;
        if ({low,high} !== {ref_low,ref_high})
            $fatal(1, "pole a=%h sample=%b sin=%d LP %d/%d HP %d/%d",
                    a,sample,sin,low,ref_low,high,ref_high);
    endtask

    initial begin
        rst = 1;
        tick();
        rst = 0;
        // Exact coefficients from the exports, bypass and signed extremes.
        for (int k = 0; k < 8; k++) begin
            case (k)
                0: a = 0;
                1: a = 15'h6429;
                2: a = 15'h6ff3;
                3: a = 15'h6f8e;
                4: a = 15'h7d01;
                5: a = 15'h3f66;
                6: a = 1;
                default: a = 15'h7fff;
            endcase
            for (int n = 0; n < 4096; n++) begin
                sin = n < 512 ? 16'sh8000 : n < 1024 ? 16'sh7fff : 16'($urandom);
                sample = 0;
                tick();
                sample = 1;
                tick();
                if (a == 0 && low !== sin) $fatal(1, "bypass failed");
            end
        end
        // Also vary coefficients on either phase, reset and pulse spacing.
        repeat (100000) begin
            rst = ($urandom_range(0,1023) == 0);
            {sample,a,sin} = $urandom;
            tick();
        end
        $display("PASS DE25 audio poles matched upstream for 165537 clocks");
        $finish;
    end
endmodule
