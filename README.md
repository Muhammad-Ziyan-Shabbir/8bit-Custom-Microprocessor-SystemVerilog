# 8-Bit Custom Microprocessor in SystemVerilog

A multi-cycle 8-bit processor designed from scratch in SystemVerilog: an accumulator-based datapath, a 23-instruction ISA, a three-state FSM control unit, an ALU with carry, zero and negative flags, a secondary B register and a 16-byte RAM.

Complex Engineering Problem for EE3006 Embedded Systems, FAST-NUCES Karachi (Spring 2026). The required instruction set came from the course brief; the architecture, RTL and verification are my own work.

## Architecture

```mermaid
flowchart LR
    FSM["FSM control unit<br/>FETCH - DECODE - EXECUTE"] -->|control signals| DP
    subgraph DP[Datapath]
        PC["Program counter<br/>4-bit"] --> MUX["Address mux"]
        IR["Instruction register<br/>opcode 7:3 / operand 2:0"] --> MUX
        MUX --> RAM["RAM<br/>16 x 8-bit"]
        RAM --> IR
        RAM --> ALU["ALU<br/>23 operations"]
        ACC["Accumulator"] --> ALU
        BREG["B register"] --> ALU
        ALU --> ACC
        ALU --> FLAGS["Carry / zero / negative flags"]
        ACC -->|STA| RAM
    end
```

Every instruction takes three clock cycles:

1. **FETCH** reads `RAM[PC]` into the instruction register
2. **DECODE** splits the word into a 5-bit opcode and a 3-bit operand
3. **EXECUTE** drives the ALU, writes the accumulator, B register or RAM, and updates the PC

## Instruction set

Instruction word: `[7:3]` opcode, `[2:0]` operand (memory address or immediate).

| Opcode | Mnemonic | Operation |
|---|---|---|
| 00 | LDA addr | Acc = RAM[addr] |
| 01 | STA addr | RAM[addr] = Acc |
| 02 | ADD addr | Acc = Acc + RAM[addr], sets carry |
| 03 | SUB addr | Acc = Acc - RAM[addr], sets borrow |
| 04 | AND addr | Acc = Acc & RAM[addr] |
| 05 | OR addr | Acc = Acc \| RAM[addr] |
| 06 | LDI imm | Acc = 3-bit immediate |
| 07 | MOV | B = Acc |
| 08 | INC | Acc = Acc + 1 |
| 09 | DEC | Acc = Acc - 1 |
| 0A | MUL addr | Acc = Acc * RAM[addr] (low 8 bits) |
| 0B | DIV addr | Acc = Acc / RAM[addr] (0xFF on divide by zero) |
| 0C | MOD addr | Acc = Acc % RAM[addr] (0xFF on divide by zero) |
| 0D | NOT | Acc = ~Acc |
| 0E | CLR | Acc = 0 |
| 0F | SHL | Acc shifted left, bit 7 to carry |
| 10 | SHR | Acc shifted right, bit 0 to carry |
| 11 | ROL | Rotate left through carry |
| 12 | ROR | Rotate right through carry |
| 13 | JMP addr | PC = addr |
| 14 | CMP addr | Flags from Acc - RAM[addr], Acc unchanged |
| 15 | SWAP | Exchange Acc and B |
| 1F | HALT | Stop execution |

## Verification

`tb/tb_microprocessor.sv` is a self-checking testbench. Each test resets the CPU, loads a short program into RAM, runs it to HALT and checks the accumulator, RAM, B register, carry flag and PC. It covers every instruction group: load/store, arithmetic with carry and borrow, multiply/divide/modulo, logic, shifts and rotates through carry, compare, register moves and jumps.

```
Test 1: LDA, ADD, STA  (10 + 4 stored to RAM[5])   PASS
Test 2: AND, OR  ((12 & 10) | 3)                   PASS
Test 3: SUB with borrow  (3 - 5)                   PASS
Test 4: LDI, INC, DEC                              PASS
Test 5: MUL, DIV, MOD                              PASS
Test 6: NOT, CLR                                   PASS
Test 7: SHL, ROL through carry  (0x81)             PASS
Test 8: SHR, ROR through carry  (0x03)             PASS
Test 9: CMP leaves accumulator unchanged           PASS
Test 10: MOV and SWAP with the B register          PASS
Test 11: JMP skips an instruction                  PASS

23 checks passed, 0 failed
```

The original project was simulated on EDA Playground with Icarus Verilog and EPWave. That testbench was not kept, so this one was written afterwards to re-verify the same RTL.

## Report and waveforms

The full project report is in [docs/REPORT.md](docs/REPORT.md). It covers the architecture, instruction encoding, FSM and control signals, test results, waveform analysis and limitations.

![Program 1 waveform: LDA 6, ADD 7, STA 5, HALT](docs/waveform_1_lda_add_sta.svg)

Two more waveforms show [MOV and SWAP](docs/waveform_2_mov_swap.svg) and [an unconditional jump](docs/waveform_3_jmp.svg).

## Run it

With [Icarus Verilog](https://steveicarus.github.io/iverilog/):

```
iverilog -g2012 -o cpu rtl/design.sv tb/tb_microprocessor.sv
vvp cpu
```

To capture a waveform for one of the demo programs (`PROG1`, `PROG2` or `PROG3`):

```
iverilog -g2012 -DPROG1 -o wave rtl/design.sv tb/tb_waveforms.sv
vvp wave
```

The test run also writes `cpu.vcd`, which you can open in GTKWave. On EDA Playground, paste `rtl/design.sv` into the design pane and `tb/tb_microprocessor.sv` into the testbench pane, then pick Icarus Verilog.

## Known limitations

- The operand field is 3 bits, so data addresses, jump targets and immediates are limited to 0-7
- Program and data share the same 16-byte RAM, so data must sit in the low 8 bytes alongside the program
- There are no conditional branches yet; CMP sets the flags, but no instruction reads them

A natural next step is a wider instruction word (or a second operand byte) to reach all of RAM, plus conditional jumps (JZ, JC) that use the CMP flags.

## Repository layout

| Path | Contents |
|---|---|
| `rtl/design.sv` | ALU, memory and top-level microprocessor modules |
| `tb/tb_microprocessor.sv` | Self-checking testbench |
| `tb/tb_waveforms.sv` | Runs one demo program and saves a VCD waveform |
| `docs/REPORT.md` | Project report |
| `docs/*.svg` | Simulation waveforms used in the report |
