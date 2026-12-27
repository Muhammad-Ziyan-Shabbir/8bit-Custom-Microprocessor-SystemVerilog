`timescale 1ns/1ps

// Self-checking testbench for the 8-bit microprocessor in rtl/design.sv.
// Written after the course project to re-verify the design (the original
// EDA Playground testbench was not kept).
// Each test resets the CPU, loads a short program into the 16-byte RAM,
// runs until HALT and checks the accumulator, memory and flags.
module tb_microprocessor;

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

    localparam LDA=5'h00, STA=5'h01, ADD=5'h02, SUB=5'h03, AND_=5'h04, OR_=5'h05,
               LDI=5'h06, MOV=5'h07, INC=5'h08, DEC=5'h09, MUL=5'h0A, DIV=5'h0B,
               MOD=5'h0C, NOT_=5'h0D, CLR=5'h0E, SHL=5'h0F, SHR=5'h10, ROL=5'h11,
               ROR=5'h12, JMP=5'h13, CMP=5'h14, SWAP=5'h15, HALT=5'h1F;

    integer pass = 0, fail = 0, i;

    function [7:0] op(input [4:0] code, input [2:0] arg);
        op = {code, arg};
    endfunction

    task clear_ram;
        for (i = 0; i < 16; i = i + 1) dut.mem_unit.ram[i] = 8'h00;
    endtask

    task run;
        integer cycles;
        begin
            rst = 1; @(posedge clk); #1; rst = 0;
            cycles = 0;
            while (!halted && cycles < 200) begin @(posedge clk); #1; cycles = cycles + 1; end
            if (!halted) $display("  ! program did not halt");
        end
    endtask

    task check(input [8*24-1:0] name, input [7:0] got, input [7:0] want);
        if (got === want) begin
            pass = pass + 1;
            $display("  PASS  %0s = %0d (0x%02h)", name, got, got);
        end else begin
            fail = fail + 1;
            $display("  FAIL  %0s = %0d (0x%02h), expected %0d (0x%02h)", name, got, got, want, want);
        end
    endtask

    initial begin
        $dumpfile("cpu.vcd");
        $dumpvars(0, tb_microprocessor);

        $display("\nTest 1: LDA, ADD, STA  (10 + 4 stored to RAM[5])");
        clear_ram;
        dut.mem_unit.ram[0] = op(LDA, 6);
        dut.mem_unit.ram[1] = op(ADD, 7);
        dut.mem_unit.ram[2] = op(STA, 5);
        dut.mem_unit.ram[3] = op(HALT, 0);
        dut.mem_unit.ram[6] = 8'd10;
        dut.mem_unit.ram[7] = 8'd4;
        run;
        check("accumulator", acc, 8'd14);
        check("RAM[5]", dut.mem_unit.ram[5], 8'd14);

        $display("\nTest 2: AND, OR  ((12 & 10) | 3)");
        clear_ram;
        dut.mem_unit.ram[0] = op(LDA, 5);
        dut.mem_unit.ram[1] = op(AND_, 6);
        dut.mem_unit.ram[2] = op(OR_, 7);
        dut.mem_unit.ram[3] = op(HALT, 0);
        dut.mem_unit.ram[5] = 8'd12;
        dut.mem_unit.ram[6] = 8'd10;
        dut.mem_unit.ram[7] = 8'd3;
        run;
        check("accumulator", acc, 8'd11);

        $display("\nTest 3: SUB with borrow  (3 - 5)");
        clear_ram;
        dut.mem_unit.ram[0] = op(LDA, 6);
        dut.mem_unit.ram[1] = op(SUB, 7);
        dut.mem_unit.ram[2] = op(HALT, 0);
        dut.mem_unit.ram[6] = 8'd3;
        dut.mem_unit.ram[7] = 8'd5;
        run;
        check("accumulator", acc, 8'hFE);
        check("carry (borrow)", cf, 1'b1);

        $display("\nTest 4: LDI, INC, DEC");
        clear_ram;
        dut.mem_unit.ram[0] = op(LDI, 5);
        dut.mem_unit.ram[1] = op(INC, 0);
        dut.mem_unit.ram[2] = op(INC, 0);
        dut.mem_unit.ram[3] = op(DEC, 0);
        dut.mem_unit.ram[4] = op(HALT, 0);
        run;
        check("accumulator", acc, 8'd6);

        $display("\nTest 5: MUL, DIV, MOD");
        clear_ram;
        dut.mem_unit.ram[0] = op(LDA, 6);
        dut.mem_unit.ram[1] = op(MUL, 7);
        dut.mem_unit.ram[2] = op(HALT, 0);
        dut.mem_unit.ram[6] = 8'd7;
        dut.mem_unit.ram[7] = 8'd6;
        run;
        check("7 * 6", acc, 8'd42);
        clear_ram;
        dut.mem_unit.ram[0] = op(LDA, 6);
        dut.mem_unit.ram[1] = op(DIV, 7);
        dut.mem_unit.ram[2] = op(HALT, 0);
        dut.mem_unit.ram[6] = 8'd100;
        dut.mem_unit.ram[7] = 8'd7;
        run;
        check("100 / 7", acc, 8'd14);
        dut.mem_unit.ram[1] = op(MOD, 7);
        run;
        check("100 % 7", acc, 8'd2);

        $display("\nTest 6: NOT, CLR");
        clear_ram;
        dut.mem_unit.ram[0] = op(LDI, 5);
        dut.mem_unit.ram[1] = op(NOT_, 0);
        dut.mem_unit.ram[2] = op(HALT, 0);
        run;
        check("~5", acc, 8'hFA);
        dut.mem_unit.ram[2] = op(CLR, 0);
        dut.mem_unit.ram[3] = op(HALT, 0);
        run;
        check("CLR", acc, 8'd0);

        $display("\nTest 7: SHL, ROL through carry  (0x81)");
        clear_ram;
        dut.mem_unit.ram[0] = op(LDA, 7);
        dut.mem_unit.ram[1] = op(SHL, 0);
        dut.mem_unit.ram[2] = op(HALT, 0);
        dut.mem_unit.ram[7] = 8'h81;
        run;
        check("0x81 << 1", acc, 8'h02);
        check("carry after SHL", cf, 1'b1);
        dut.mem_unit.ram[2] = op(ROL, 0);
        dut.mem_unit.ram[3] = op(HALT, 0);
        run;
        check("ROL (carry in = 1)", acc, 8'h05);
        check("carry after ROL", cf, 1'b0);

        $display("\nTest 8: SHR, ROR through carry  (0x03)");
        clear_ram;
        dut.mem_unit.ram[0] = op(LDI, 3);
        dut.mem_unit.ram[1] = op(SHR, 0);
        dut.mem_unit.ram[2] = op(ROR, 0);
        dut.mem_unit.ram[3] = op(HALT, 0);
        run;
        check("SHR then ROR", acc, 8'h80);
        check("carry after ROR", cf, 1'b1);

        $display("\nTest 9: CMP leaves accumulator unchanged");
        clear_ram;
        dut.mem_unit.ram[0] = op(LDA, 6);
        dut.mem_unit.ram[1] = op(CMP, 7);
        dut.mem_unit.ram[2] = op(HALT, 0);
        dut.mem_unit.ram[6] = 8'd9;
        dut.mem_unit.ram[7] = 8'd9;
        run;
        check("accumulator", acc, 8'd9);
        check("carry (9 - 9)", cf, 1'b0);

        $display("\nTest 10: MOV and SWAP with the B register");
        clear_ram;
        dut.mem_unit.ram[0] = op(LDI, 6);
        dut.mem_unit.ram[1] = op(MOV, 0);
        dut.mem_unit.ram[2] = op(LDI, 3);
        dut.mem_unit.ram[3] = op(SWAP, 0);
        dut.mem_unit.ram[4] = op(HALT, 0);
        run;
        check("accumulator", acc, 8'd6);
        check("B register", dut.b_reg, 8'd3);

        $display("\nTest 11: JMP skips an instruction");
        clear_ram;
        dut.mem_unit.ram[0] = op(LDI, 1);
        dut.mem_unit.ram[1] = op(JMP, 3);
        dut.mem_unit.ram[2] = op(LDI, 7);
        dut.mem_unit.ram[3] = op(INC, 0);
        dut.mem_unit.ram[4] = op(HALT, 0);
        run;
        check("accumulator", acc, 8'd2);
        check("PC at HALT", pc, 4'd4);

        $display("\n%0d checks passed, %0d failed\n", pass, fail);
        $finish;
    end
endmodule
