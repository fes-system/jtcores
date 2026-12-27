// SPDX-License-Identifier: GPL-3.0-or-later
// Check the synthesis nanoRom itself. The full-core tests use the separate
// upstream simulation model, which has no physical padding.
module nano_tb;
    bit clk;
    logic [8:0] addr;
    logic [67:0] data;
    logic [67:0] expected[0:335];
    nanoRom dut(clk, addr, data);
    initial begin
        $readmemb("nanorom.mem", expected);
        for (int i = 0; i < 512; i++) begin
            addr = i[8:0];
            #1 clk = 1;
            #1 clk = 0;
            if (i < 336) begin
                if (data !== expected[i]) $fatal(1, "wrong word at %d", i);
            end else if (data !== 0) $fatal(1, "wrong padding at %d", i);
        end
        $display("PASS synthesis nanoRom: 336 words, 176 padding words");
        $finish;
    end
endmodule
