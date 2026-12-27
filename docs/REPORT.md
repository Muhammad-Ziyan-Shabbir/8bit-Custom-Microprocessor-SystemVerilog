# Project Report: 8-bit Multi-Cycle Microprocessor in SystemVerilog

**Author:** Muhammad Ziyan Shabbir

**Course:** EE3006 Embedded Systems, Complex Engineering Problem (CEP), FAST-NUCES Karachi, Spring 2026

**Tools:** SystemVerilog, Icarus Verilog 12 (originally developed on EDA Playground)

---

## 1. Abstract

This project is a small accumulator-based 8-bit processor written in SystemVerilog. Each instruction runs in three clock cycles: fetch, decode and execute. The processor has a 23-instruction set (given in the CEP brief), an 8-bit ALU with a carry flag, a second register (B) for moves and swaps, and a 16-byte RAM that holds both the program and its data.

The design was checked with a self-checking testbench: 11 test programs and 23 checks, all passing. Three of the programs were also captured as waveforms, and these are shown in Section 7.

## 2. Objectives

- Design a working processor from separate modules: ALU, memory and control unit.
- Implement every instruction in the given instruction set.
- Use a finite state machine (FSM) to sequence fetch, decode and execute.
- Prove the design works through simulation, with automatic pass/fail checks and timing waveforms.

## 3. Architecture

```mermaid
flowchart LR
    PC[Program Counter<br/>4-bit] -->|address in FETCH| MUX{{Address mux}}
    IR[Instruction Register<br/>opcode 5 bits, operand 3 bits] -->|operand in EXECUTE| MUX
    MUX --> RAM[(RAM<br/>16 x 8-bit)]
    RAM -->|instruction| IR
    RAM -->|data| BMUX{{ALU B mux}}
    IR -->|immediate| BMUX
    BREG[B Register] --> BMUX
    ACC[Accumulator] --> ALU[ALU<br/>23 operations]
    BMUX --> ALU
    ALU --> ACC
    ALU -->|carry out| CF[Carry flag]
    CF -->|carry in| ALU
    ACC -->|STA| RAM
    ACC -->|MOV / SWAP| BREG
    FSM[Control FSM<br/>FETCH, DECODE, EXECUTE] -.controls.-> PC
    FSM -.controls.-> ACC
    FSM -.controls.-> RAM
    FSM -.controls.-> ALU
```

The design has three modules, all in `rtl/design.sv`:

| Module | What it does |
|---|---|
| `alu` | Purely combinational. Takes A (the accumulator), B, a 5-bit operation code and carry-in. Produces an 8-bit result, carry-out, zero flag and negative flag. |
| `memory` | 16 x 8-bit RAM. Reading is asynchronous (the data appears as soon as the address changes). Writing happens on the rising clock edge when `wr_en` is high. |
| `microprocessor` | Top level. Holds the PC, instruction register, accumulator, B register and carry register, and contains the FSM that generates every control signal. |

### Registers

| Register | Width | Purpose |
|---|---|---|
| Program counter (`pc`) | 4 bits | Address of the next instruction (0 to 15) |
| Instruction register | 8 bits | The instruction being executed |
| Accumulator | 8 bits | Main working register; every arithmetic result goes here |
| B register | 8 bits | Second register, used by MOV and SWAP |
| Carry register | 1 bit | Carry or borrow from the last ADD, SUB, shift, rotate or CMP |

## 4. Instruction Set

Every instruction is one byte:

| Bits 7 to 3 | Bits 2 to 0 |
|---|---|
| Opcode (5 bits) | Operand: a memory address, an immediate value or a jump target (3 bits) |

| Opcode | Mnemonic | Operation |
|---|---|---|
| 00 | LDA addr | Acc = RAM[addr] |
| 01 | STA addr | RAM[addr] = Acc |
| 02 | ADD addr | Acc = Acc + RAM[addr], carry updated |
| 03 | SUB addr | Acc = Acc - RAM[addr], carry = borrow |
| 04 | AND addr | Acc = Acc AND RAM[addr] |
| 05 | OR addr | Acc = Acc OR RAM[addr] |
| 06 | LDI imm | Acc = imm (0 to 7) |
| 07 | MOV | B = Acc |
| 08 | INC | Acc = Acc + 1 |
| 09 | DEC | Acc = Acc - 1 |
| 0A | MUL addr | Acc = lower 8 bits of Acc x RAM[addr] |
| 0B | DIV addr | Acc = Acc / RAM[addr] (gives FF if dividing by 0) |
| 0C | MOD addr | Acc = Acc mod RAM[addr] (gives FF if dividing by 0) |
| 0D | NOT | Acc = NOT Acc |
| 0E | CLR | Acc = 0 |
| 0F | SHL | Shift left; bit 7 goes to carry |
| 10 | SHR | Shift right; bit 0 goes to carry |
| 11 | ROL | Rotate left through carry |
| 12 | ROR | Rotate right through carry |
| 13 | JMP addr | PC = addr |
| 14 | CMP addr | Work out Acc - RAM[addr] and set flags; Acc is not changed |
| 15 | SWAP | Exchange Acc and B |
| 1F | HALT | Stop |

Opcodes 16 to 1E are unused. If one is met, the processor skips it and moves on to the next instruction.

### Machine-code example

The first demo program adds two numbers stored in memory and saves the answer:

| Address | Instruction | Binary | Hex |
|---|---|---|---|
| 0 | LDA 6 | 00000 110 | 06 |
| 1 | ADD 7 | 00010 111 | 17 |
| 2 | STA 5 | 00001 101 | 0D |
| 3 | HALT | 11111 000 | F8 |
| 6 | data: 10 | | 0A |
| 7 | data: 4 | | 04 |

## 5. Control Unit (FSM)

```mermaid
stateDiagram-v2
    [*] --> FETCH: reset
    FETCH --> DECODE: IR = RAM[PC]
    DECODE --> EXECUTE
    EXECUTE --> FETCH: update Acc, B, carry, RAM or PC
    EXECUTE --> EXECUTE: HALT (frozen)
```

| State | What happens |
|---|---|
| FETCH | The PC drives the RAM address. On the clock edge at the end of this state, the instruction is copied into the instruction register. |
| DECODE | The opcode and operand fields are now stable, so the control signals can settle. |
| EXECUTE | The control logic sets up the ALU, the memory address and the write enables for the opcode. On the clock edge at the end of this state, the results are written and the PC moves on (or jumps). |

So each instruction takes exactly three clock cycles. With the 10 ns clock used in simulation, that is 30 ns per instruction.

The main control signals set during EXECUTE are:

| Signal | Meaning |
|---|---|
| `acc_write_en` | Write the ALU result into the accumulator |
| `carry_write_en` | Save the ALU carry-out into the carry register |
| `mem_wr_en` | Write the accumulator into RAM (STA) |
| `b_reg_load_acc` | Copy the accumulator into B (MOV, SWAP) |
| `pc_inc` / `pc_load` | Go to the next instruction, or jump |
| `mem_addr_sel` | Address the RAM with the PC (fetch) or the operand (data access) |
| `alu_B_input` | Feed the ALU's B input from RAM, the immediate value or the B register |

**HALT:** the `halted` output goes high when the FSM is in EXECUTE with opcode 1F. While it is high, no register updates, so the processor stays frozen until reset.

**SWAP in one cycle:** the old B value goes through the ALU into the accumulator, and the old accumulator value is copied into B, on the same clock edge. Because both registers update together, no temporary register is needed.

## 6. Verification

### 6.1 Method

The original EDA Playground testbench was not kept, so a new self-checking testbench (`tb/tb_microprocessor.sv`) was written to verify the design again. For each test it:

1. Resets the processor.
2. Loads a short program and its data straight into the RAM.
3. Runs until `halted` goes high.
4. Compares the accumulator, RAM, carry flag, B register or PC with the expected value, and prints PASS or FAIL.

### 6.2 Results

| # | Test | What is checked | Result |
|---|---|---|---|
| 1 | LDA, ADD, STA | 10 + 4 = 14 in Acc and in RAM[5] | Pass (2 checks) |
| 2 | AND, OR | (12 AND 10) OR 3 = 11 | Pass |
| 3 | SUB with borrow | 3 - 5 = 254 (FE), carry = 1 | Pass (2 checks) |
| 4 | LDI, INC, DEC | Acc = 6 | Pass |
| 5 | MUL, DIV, MOD | 7 x 6 = 42, 100 / 7 = 14, 100 mod 7 = 2 | Pass (3 checks) |
| 6 | NOT, CLR | NOT 5 = 250 (FA), CLR = 0 | Pass (2 checks) |
| 7 | SHL, ROL | 81 shifted left = 02 with carry 1; ROL = 05 with carry 0 | Pass (4 checks) |
| 8 | SHR, ROR | 03 becomes 80, carry 1 | Pass (2 checks) |
| 9 | CMP | Acc stays 9; carry 0 for 9 - 9 | Pass (2 checks) |
| 10 | MOV, SWAP | Acc = 6, B = 3 | Pass (2 checks) |
| 11 | JMP | Skipped instruction does not run; Acc = 2, PC = 4 | Pass (2 checks) |

**Total: 23 checks passed, 0 failed.** All 23 instructions are used at least once across these tests.

```text
Test 1: LDA, ADD, STA  (10 + 4 stored to RAM[5])
  PASS  accumulator = 14 (0x0e)
  PASS  RAM[5] = 14 (0x0e)
...
Test 11: JMP skips an instruction
  PASS  accumulator = 2 (0x02)
  PASS  PC at HALT = 4 (0x04)

23 checks passed, 0 failed
```

## 7. Simulation Waveforms

The waveforms were produced with `tb/tb_waveforms.sv`, which runs one demo program and saves the signals to a VCD file. Reset is released at 12 ns and the clock period is 10 ns.

Note: in every waveform, the first FETCH shows the instruction as "LDA 0". This is just the instruction register's reset value (00). The real first instruction is loaded at the end of that FETCH, and it appears from DECODE onwards.

### 7.1 Program 1: load, add and store

![Program 1 waveform](waveform_1_lda_add_sta.svg)

- Each instruction goes through FETCH, DECODE and EXECUTE, and the PC steps 0, 1, 2, 3.
- At the end of LDA 6's EXECUTE, the accumulator becomes 10. After ADD 7 it becomes 14.
- `mem_wr_en` is high only during STA 5's EXECUTE. That is the cycle in which 14 is written to RAM[5].
- At HALT, `halted` goes high and everything stops changing.

### 7.2 Program 2: MOV and SWAP

![Program 2 waveform](waveform_2_mov_swap.svg)

- LDI 6 puts 6 in the accumulator, and MOV copies it into B.
- LDI 3 changes the accumulator to 3, while B still holds 6.
- SWAP exchanges them on a single clock edge: the accumulator becomes 6 and B becomes 3.

### 7.3 Program 3: unconditional jump

![Program 3 waveform](waveform_3_jmp.svg)

- After LDI 1, JMP 3 loads 3 into the PC, so the PC goes 0, 1, 3, 4. Address 2 (LDI 7) is never fetched.
- INC then changes the accumulator from 1 to 2. Because 7 never appears, this proves the jump really skipped the instruction.

## 8. Limitations and Future Work

| Limitation | Effect | Possible improvement |
|---|---|---|
| 3-bit operand | Memory instructions and JMP can only reach addresses 0 to 7, and LDI can only load 0 to 7 | Two-byte instructions, or a wider instruction word |
| Shared 16-byte RAM | Program and data compete for the same 16 bytes | Separate instruction and data memories (Harvard style), or a bigger RAM |
| No conditional branches | CMP sets the carry, but nothing can act on it, so loops cannot end on a condition | Add JZ, JNZ and JC |
| Zero and negative flags are not stored | These flags come straight from the ALU's current output, so they only mean something during EXECUTE | Latch them into a status register, like the carry flag |
| Multi-cycle only | 3 clocks per instruction | A pipeline that overlaps fetch, decode and execute |

## 9. Conclusion

The processor carries out all 23 instructions of the given instruction set correctly using a three-state FSM. The self-checking testbench passes all 23 checks. The waveforms confirm the timing: an instruction every three cycles, memory writes only during STA's execute cycle, a single-edge SWAP, and a jump that skips an instruction.

The main improvements for a future version are conditional branches and a wider address range.

## 10. How to Reproduce

From the repository folder, with Icarus Verilog installed:

```bash
# Full self-checking test (23 checks)
iverilog -g2012 -o cpu rtl/design.sv tb/tb_microprocessor.sv
vvp cpu

# Waveform for one demo program (use PROG1, PROG2 or PROG3)
iverilog -g2012 -DPROG1 -o wave rtl/design.sv tb/tb_waveforms.sv
vvp wave
gtkwave wave_prog1.vcd
```

On EDA Playground, pick Icarus Verilog, paste `rtl/design.sv` into the design pane and either testbench into the testbench pane. For a waveform there, add `-DPROG1` to the compile options and tick "Open EPWave after run".
