`timescale 1ns/1ps

// Runs one demo program and dumps a waveform (VCD) for the report.
// Pick the program with +define+PROG1, +define+PROG2 or +define+PROG3.
module tb_waveforms;

    reg clk = 0;
    reg rst = 1;
    wire [7:0] acc;
    wire [3:0] pc;
    wire halted, zf, nf, cf;

    microprocessor dut (
        .clk(clk), .rst(rst), .accumulator(acc), .pc(pc), .halted(halted),
        .zero_flag(zf), .negative_flag(nf), .carry_flag(cf)
    );

    always #5 clk = ~clk;

    localparam LDA=5'h00, STA=5'h01, ADD=5'h02, LDI=5'h06, MOV=5'h07,
               INC=5'h08, JMP=5'h13, SWAP=5'h15, HALT=5'h1F;

    function [7:0] op(input [4:0] code, input [2:0] arg);
        op = {code, arg};
    endfunction

    integer i;

    initial begin
        for (i = 0; i < 16; i = i + 1) dut.mem_unit.ram[i] = 8'h00;
`ifdef PROG1
        $dumpfile("wave_prog1.vcd");
        dut.mem_unit.ram[0] = op(LDA, 6);
        dut.mem_unit.ram[1] = op(ADD, 7);
        dut.mem_unit.ram[2] = op(STA, 5);
        dut.mem_unit.ram[3] = op(HALT, 0);
        dut.mem_unit.ram[6] = 8'd10;
        dut.mem_unit.ram[7] = 8'd4;
`elsif PROG2
        $dumpfile("wave_prog2.vcd");
        dut.mem_unit.ram[0] = op(LDI, 6);
        dut.mem_unit.ram[1] = op(MOV, 0);
        dut.mem_unit.ram[2] = op(LDI, 3);
        dut.mem_unit.ram[3] = op(SWAP, 0);
        dut.mem_unit.ram[4] = op(HALT, 0);
`else
        $dumpfile("wave_prog3.vcd");
        dut.mem_unit.ram[0] = op(LDI, 1);
        dut.mem_unit.ram[1] = op(JMP, 3);
        dut.mem_unit.ram[2] = op(LDI, 7);
        dut.mem_unit.ram[3] = op(INC, 0);
        dut.mem_unit.ram[4] = op(HALT, 0);
`endif
        $dumpvars(0, tb_waveforms);
        #12 rst = 0;
        wait (halted);
        repeat (3) @(posedge clk);
        #1 $finish;
    end
endmodule
