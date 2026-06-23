             Asynchronous FIFO with Gray Code Synchronization

This repository contains a high-performance, parameterized Asynchronous FIFO (First-In-First-Out) design in Verilog. It is specifically designed to handleClock Domain Crossing (CDC) between two independent
clock domains.

 Design Overview

The FIFO uses a dual-port RAM and employs 2-stage flip-flop synchronizers forpointers. To ensure safe crossing between the write clock (wr_clk) and readclock (rd_clk), the pointers are converted to Gray Code
before synchronization,minimizing the risk of metastability.

Key Features

  - Parameterized Design: Easily adjust DATA_WIDTH (default 256) and ADDR_WIDTH
    (depth).
  - Status Flags:
      - full / empty: Standard FIFO status.
      - almost_full / almost_empty: Programmable thresholds for early warning.
      - overflow / underflow: Error flags to catch illegal operations.
  - Data Count: Provides real-time count of items in both write and read domains(wr_data_count, rd_data_count).
  - Gray Code Logic: Built-in bin2gray and gray2bin functions for robust pointer
    synchronization.

 File Descriptions

1.  final_design.v: The core RTL implementation of the Asynchronous FIFO.
2.  final_tb.v: A comprehensive self-checking testbench that verifies:
      - Reset behavior.
      - Single Write/Read operations.
      - Full/Empty flag boundaries.
      - Overflow/Underflow protection.
      - Burst operations and Wrap-around logic.
      - Concurrent Stress Test: Random simultaneous writes and reads.

 How to Simulate

You can use any standard Verilog simulator (Icarus Verilog, Vivado, ModelSim).

Using Icarus Verilog (CLI):

1.  Compile:
    iverilog -o fifo_sim final_design.v final_tb.v
2.  Run:
    vvp fifo_sim
3.  View Waveforms: The testbench generates a dump.vcd file. Open it with
    GTKWave:
    gtkwave dump.vcd

 Verification Results

The testbench includes a Reference Model (Golden Model) to compare the FIFO
output against expected results in real-time.

Test Scenarios Covered:

-  Test 1: Reset and Idle defaults.
-  Test 2: Underflow detection (reading from empty).
-  Test 3: Data Integrity (Write → Sync → Read).
-  Test 4: FIFO Full & Almost Full flags.
-  Test 5: Overflow detection (writing to full).
-  Test 6: FIFO Empty & Almost Empty flags.
-  Test 7: Pointer Wrap-around logic.
-  Test 8: Concurrent Stress Test (Randomized Write/Read).

 Parameters

| Parameter             | Default Value | Description                 |
| :-------------------- | :------------ | :-------------------------- |
| `DATA_WIDTH`          | 256           | Bit-width of each data word |
| `ADDR_WIDTH`          | 4             | $2^4 = 16$ locations deep   |
| `ALMOST_FULL_THRESH`  | 2             | Thresh for `almost_full`    |
| `ALMOST_EMPTY_THRESH` | 2             | Thresh for `almost_empty`   |


