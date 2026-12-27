// =================================================================
// 1. ARITHMETIC LOGIC UNIT (ALU)
//    Supports 23 operations via 5-bit alu_op
// =================================================================
module alu(
    input  [7:0] A,
    input  [7:0] B,
    input  [4:0] alu_op,
    input        carry_in,
    output reg [7:0] result,
    output reg       carry_out,
    output reg       zero_flag,
    output reg       negative_flag
);
    reg [8:0] temp; // 9-bit for carry detection

    always @(*) begin
        temp          = 9'h000;
        carry_out     = 1'b0;

        case (alu_op)
            // ── Data / Load ops ─────────────────────────────────────
            5'd0:  result = B;              // Pass B  (LDA / LDI / MOV)
            5'd1:  result = A;              // Pass A  (STA / SWAP helper)

            // ── Arithmetic ──────────────────────────────────────────
            5'd2:  begin                    // ADD
                       temp      = A + B;
                       result    = temp[7:0];
                       carry_out = temp[8];
                   end
            5'd3:  begin                    // SUB
                       temp      = {1'b0, A} - {1'b0, B};
                       result    = temp[7:0];
                       carry_out = temp[8]; // borrow
                   end
            5'd4:  result = A + 8'd1;       // INC
            5'd5:  result = A - 8'd1;       // DEC
            5'd6:  result = A * B;          // MUL  (lower 8 bits)
            5'd7:  result = (B != 0) ? A / B : 8'hFF; // DIV (guard /0)
            5'd8:  result = (B != 0) ? A % B : 8'hFF; // MOD (guard /0)

            // ── Logical ─────────────────────────────────────────────
            5'd9:  result = A & B;          // AND
            5'd10: result = A | B;          // OR
            5'd11: result = ~A;             // NOT
            5'd12: result = 8'h00;          // CLR

            // ── Shift / Rotate ───────────────────────────────────────
            5'd13: begin                    // SHL (logical left)
                       temp      = {1'b0, A} << 1;
                       result    = temp[7:0];
                       carry_out = temp[8];
                   end
            5'd14: begin                    // SHR (logical right)
                       result    = A >> 1;
                       carry_out = A[0];
                   end
            5'd15: begin                    // ROL (rotate left through carry)
                       result    = {A[6:0], carry_in};
                       carry_out = A[7];
                   end
            5'd16: begin                    // ROR (rotate right through carry)
                       result    = {carry_in, A[7:1]};
                       carry_out = A[0];
                   end

            // ── Compare (sets flags only, result discarded by CPU) ───
            5'd17: begin                    // CMP  A - B, flags only
                       temp   = {1'b0, A} - {1'b0, B};
                       result = temp[7:0];
                   end

            // ── SWAP helper (returns B; CPU swaps A↔B via two regs) ─
            5'd18: result = B;              // used for SWAP

            default: result = 8'h00;
        endcase

        // ── Flag generation ─────────────────────────────────────────
        zero_flag     = (result == 8'h00);
        negative_flag = result[7];
    end
endmodule


// =================================================================
// 2. RAM MEMORY (16 bytes, async read)
// =================================================================
module memory(
    input        clk,
    input        wr_en,
    input  [3:0] address,
    input  [7:0] write_data,
    output [7:0] read_data
);
    reg [7:0] ram [15:0];

    assign read_data = ram[address];

    always @(posedge clk) begin
        if (wr_en)
            ram[address] <= write_data;
    end
endmodule


// =================================================================
// 3. TOP-LEVEL MICROPROCESSOR
//
//  Instruction encoding (8-bit instruction word):
//  [7:3] = 5-bit opcode   [2:0] = 3-bit operand / immediate
//
//  Opcode table
//  ─────────────────────────────────────────────────────────────
//  5'h00  LDA  addr   – Load  Acc ← mem[addr]
//  5'h01  STA  addr   – Store mem[addr] ← Acc
//  5'h02  ADD  addr   – Acc  ← Acc + mem[addr]
//  5'h03  SUB  addr   – Acc  ← Acc - mem[addr]
//  5'h04  AND  addr   – Acc  ← Acc & mem[addr]
//  5'h05  OR   addr   – Acc  ← Acc | mem[addr]
//  5'h06  LDI  imm    – Acc  ← zero-extended 3-bit immediate
//  5'h07  MOV  (none) – B-reg ← Acc  (internal register move)
//  5'h08  INC  (none) – Acc  ← Acc + 1
//  5'h09  DEC  (none) – Acc  ← Acc - 1
//  5'h0A  MUL  addr   – Acc  ← Acc * mem[addr]
//  5'h0B  DIV  addr   – Acc  ← Acc / mem[addr]
//  5'h0C  MOD  addr   – Acc  ← Acc % mem[addr]
//  5'h0D  NOT  (none) – Acc  ← ~Acc
//  5'h0E  CLR  (none) – Acc  ← 0
//  5'h0F  SHL  (none) – Acc  ← Acc << 1
//  5'h10  SHR  (none) – Acc  ← Acc >> 1
//  5'h11  ROL  (none) – Acc  ← rotate-left  through carry
//  5'h12  ROR  (none) – Acc  ← rotate-right through carry
//  5'h13  JMP  addr   – PC   ← addr  (unconditional)
//  5'h14  CMP  addr   – flags ← Acc - mem[addr]  (Acc unchanged)
//  5'h15  SWAP (none) – Acc ↔ B-reg
//  5'h1F  HALT        – stop execution
// =================================================================
module microprocessor(
    input            clk,
    input            rst,
    output reg [7:0] accumulator,
    output reg [3:0] pc,
    output reg       halted,
    // Exported flags for testbench visibility
    output           zero_flag,
    output           negative_flag,
    output           carry_flag
);

    // ── Registers ────────────────────────────────────────────────
    reg [7:0] instruction_reg;
    reg [7:0] b_reg;       // secondary register used by MOV / SWAP
    reg       carry_reg;   // carry flag register

    // ── Decoded fields ───────────────────────────────────────────
    wire [4:0] opcode  = instruction_reg[7:3];
    wire [2:0] operand = instruction_reg[2:0];

    // ── Sub-module wires ─────────────────────────────────────────
    wire [7:0] mem_read_data;
    wire [7:0] alu_result;
    wire       alu_carry_out;
    wire       alu_zero;
    wire       alu_negative;

    reg        mem_wr_en;
    reg [3:0]  mem_addr_sel;
    reg [4:0]  alu_operation;
    reg [7:0]  alu_B_input;    // mux: mem_read_data or b_reg
    reg        use_b_reg;      // 1 → feed b_reg into ALU B port

    // ── FSM States ───────────────────────────────────────────────
    localparam FETCH   = 2'b00,
               DECODE  = 2'b01,
               EXECUTE = 2'b10;

    reg [1:0] current_state, next_state;

    // ── Sub-module instantiation ─────────────────────────────────
    memory mem_unit (
        .clk        (clk),
        .wr_en      (mem_wr_en),
        .address    (mem_addr_sel),
        .write_data (accumulator),
        .read_data  (mem_read_data)
    );

    alu alu_unit (
        .A            (accumulator),
        .B            (alu_B_input),
        .alu_op       (alu_operation),
        .carry_in     (carry_reg),
        .result       (alu_result),
        .carry_out    (alu_carry_out),
        .zero_flag    (alu_zero),
        .negative_flag(alu_negative)
    );

    // Export flags
    assign zero_flag     = alu_zero;
    assign negative_flag = alu_negative;
    assign carry_flag    = carry_reg;

    // ── Control signals (set in combinational block) ─────────────
    reg acc_write_en;
    reg carry_write_en;
    reg b_reg_write_en;   // latch ALU result into b_reg
    reg b_reg_load_acc;   // latch accumulator into b_reg (MOV/SWAP)
    reg pc_inc;
    reg pc_load;          // JMP: load operand into PC

    // ── Sequential: state + register updates ─────────────────────
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            current_state <= FETCH;
            pc            <= 4'h0;
            accumulator   <= 8'h00;
            b_reg         <= 8'h00;
            carry_reg     <= 1'b0;
            instruction_reg <= 8'h00;
        end else if (!halted) begin
            current_state <= next_state;

            if (current_state == FETCH)
                instruction_reg <= mem_read_data;

            if (current_state == EXECUTE) begin
                // Accumulator
                if (acc_write_en)  accumulator <= alu_result;

                // B register
                if (b_reg_load_acc) b_reg <= accumulator;   // MOV / first half of SWAP
                if (b_reg_write_en) b_reg <= alu_result;    // (reserved for future use)

                // SWAP second half: put old b_reg (now in alu_result) into acc
                // handled via acc_write_en + use_b_reg path

                // Carry
                if (carry_write_en) carry_reg <= alu_carry_out;

                // PC
                if (pc_load)       pc <= {1'b0, operand};
                else if (pc_inc)   pc <= pc + 4'h1;
            end
        end
    end

    // ── Combinational: next-state + control logic ─────────────────
    always @(*) begin
        // Defaults
        next_state    = FETCH;
        mem_wr_en     = 1'b0;
        acc_write_en  = 1'b0;
        carry_write_en= 1'b0;
        b_reg_write_en= 1'b0;
        b_reg_load_acc= 1'b0;
        pc_inc        = 1'b0;
        pc_load       = 1'b0;
        alu_operation = 5'd0;
        use_b_reg     = 1'b0;
        mem_addr_sel  = pc;
        alu_B_input   = mem_read_data;

        case (current_state)
            // ── FETCH ─────────────────────────────────────────────
            FETCH: begin
                mem_addr_sel = pc;
                next_state   = DECODE;
            end

            // ── DECODE ────────────────────────────────────────────
            DECODE: begin
                next_state = EXECUTE;
            end

            // ── EXECUTE ───────────────────────────────────────────
            EXECUTE: begin
                next_state = FETCH;

                case (opcode)

                    // ── LDA addr ──────────────────────────────────
                    5'h00: begin
                        mem_addr_sel  = {1'b0, operand};
                        alu_operation = 5'd0;        // pass B (mem)
                        alu_B_input   = mem_read_data;
                        acc_write_en  = 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── STA addr ──────────────────────────────────
                    5'h01: begin
                        mem_addr_sel = {1'b0, operand};
                        mem_wr_en    = 1'b1;
                        pc_inc       = 1'b1;
                    end

                    // ── ADD addr ──────────────────────────────────
                    5'h02: begin
                        mem_addr_sel  = {1'b0, operand};
                        alu_operation = 5'd2;
                        alu_B_input   = mem_read_data;
                        acc_write_en  = 1'b1;
                        carry_write_en= 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── SUB addr ──────────────────────────────────
                    5'h03: begin
                        mem_addr_sel  = {1'b0, operand};
                        alu_operation = 5'd3;
                        alu_B_input   = mem_read_data;
                        acc_write_en  = 1'b1;
                        carry_write_en= 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── AND addr ──────────────────────────────────
                    5'h04: begin
                        mem_addr_sel  = {1'b0, operand};
                        alu_operation = 5'd9;
                        alu_B_input   = mem_read_data;
                        acc_write_en  = 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── OR addr ───────────────────────────────────
                    5'h05: begin
                        mem_addr_sel  = {1'b0, operand};
                        alu_operation = 5'd10;
                        alu_B_input   = mem_read_data;
                        acc_write_en  = 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── LDI imm (3-bit zero-extended immediate) ────
                    5'h06: begin
                        alu_operation = 5'd0;        // pass B
                        alu_B_input   = {5'b0, operand}; // zero-extend
                        acc_write_en  = 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── MOV  (B-reg ← Acc) ────────────────────────
                    5'h07: begin
                        b_reg_load_acc = 1'b1;
                        pc_inc         = 1'b1;
                    end

                    // ── INC ───────────────────────────────────────
                    5'h08: begin
                        alu_operation = 5'd4;
                        acc_write_en  = 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── DEC ───────────────────────────────────────
                    5'h09: begin
                        alu_operation = 5'd5;
                        acc_write_en  = 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── MUL addr ──────────────────────────────────
                    5'h0A: begin
                        mem_addr_sel  = {1'b0, operand};
                        alu_operation = 5'd6;
                        alu_B_input   = mem_read_data;
                        acc_write_en  = 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── DIV addr ──────────────────────────────────
                    5'h0B: begin
                        mem_addr_sel  = {1'b0, operand};
                        alu_operation = 5'd7;
                        alu_B_input   = mem_read_data;
                        acc_write_en  = 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── MOD addr ──────────────────────────────────
                    5'h0C: begin
                        mem_addr_sel  = {1'b0, operand};
                        alu_operation = 5'd8;
                        alu_B_input   = mem_read_data;
                        acc_write_en  = 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── NOT ───────────────────────────────────────
                    5'h0D: begin
                        alu_operation = 5'd11;
                        acc_write_en  = 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── CLR ───────────────────────────────────────
                    5'h0E: begin
                        alu_operation = 5'd12;
                        acc_write_en  = 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── SHL ───────────────────────────────────────
                    5'h0F: begin
                        alu_operation  = 5'd13;
                        acc_write_en   = 1'b1;
                        carry_write_en = 1'b1;
                        pc_inc         = 1'b1;
                    end

                    // ── SHR ───────────────────────────────────────
                    5'h10: begin
                        alu_operation  = 5'd14;
                        acc_write_en   = 1'b1;
                        carry_write_en = 1'b1;
                        pc_inc         = 1'b1;
                    end

                    // ── ROL ───────────────────────────────────────
                    5'h11: begin
                        alu_operation  = 5'd15;
                        acc_write_en   = 1'b1;
                        carry_write_en = 1'b1;
                        pc_inc         = 1'b1;
                    end

                    // ── ROR ───────────────────────────────────────
                    5'h12: begin
                        alu_operation  = 5'd16;
                        acc_write_en   = 1'b1;
                        carry_write_en = 1'b1;
                        pc_inc         = 1'b1;
                    end

                    // ── JMP addr ──────────────────────────────────
                    5'h13: begin
                        pc_load = 1'b1; // PC ← {1'b0, operand}
                    end

                    // ── CMP addr (flags only, Acc unchanged) ──────
                    5'h14: begin
                        mem_addr_sel  = {1'b0, operand};
                        alu_operation = 5'd17;
                        alu_B_input   = mem_read_data;
                        // acc_write_en intentionally 0
                        carry_write_en= 1'b1;
                        pc_inc        = 1'b1;
                    end

                    // ── SWAP (Acc ↔ B-reg) ────────────────────────
                    // Acc → B-reg captured in sequential block (b_reg_load_acc)
                    // old B-reg → Acc via alu pass-B with use_b_reg
                    5'h15: begin
                        alu_operation = 5'd0;        // pass B
                        alu_B_input   = b_reg;       // feed b_reg into ALU
                        acc_write_en  = 1'b1;        // Acc ← old B-reg
                        b_reg_load_acc= 1'b1;        // B-reg ← old Acc
                        pc_inc        = 1'b1;
                    end

                    // ── HALT ──────────────────────────────────────
                    5'h1F: begin
                        pc_inc = 1'b0; // freeze
                    end

                    default: pc_inc = 1'b1; // unknown → skip
                endcase
            end

            default: next_state = FETCH;
        endcase
    end

    // ── Halted flag ───────────────────────────────────────────────
    always @(*) begin
        halted = (current_state == EXECUTE && opcode == 5'h1F);
    end

endmodule
