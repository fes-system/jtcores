// SPDX-License-Identifier: GPL-3.0-or-later
// FES: One fixed PLL from CLK_50M. With a 2416.67 MHz VCO, outclk_1
// samples the SDRAM pins 19 VCO periods after the controller's edge.
module pll_0002 (
    input wire refclk,
    input wire rst,
    output wire outclk_0,
    output wire outclk_1,
    output wire outclk_2,
    output wire outclk_3,
    output wire outclk_4,
    output wire locked
);
    altera_pll #(
        .fractional_vco_multiplier("false"),
        .reference_clock_frequency("50.0 MHz"),
        .operation_mode("direct"),
        .number_of_clocks(5),
        .output_clock_frequency0("100.694444 MHz"),
        .phase_shift0("0 ps"),
        .duty_cycle0(50),
        .output_clock_frequency1("50.347222 MHz"),
        .phase_shift1("7862 ps"),
        .duty_cycle1(50),
        .output_clock_frequency2("50.347222 MHz"),
        .phase_shift2("0 ps"),
        .duty_cycle2(50),
        .output_clock_frequency3("25.173611 MHz"),
        .phase_shift3("0 ps"),
        .duty_cycle3(50),
        .output_clock_frequency4("6.944444 MHz"),
        .phase_shift4("0 ps"),
        .duty_cycle4(50),
        .pll_type("General"),
        .pll_subtype("General")
    ) altera_pll_i (
        .rst(rst), .refclk(refclk), .locked(locked),
        .outclk({outclk_4, outclk_3, outclk_2, outclk_1, outclk_0}),
        .fboutclk(), .fbclk(1'b0)
    );
endmodule
