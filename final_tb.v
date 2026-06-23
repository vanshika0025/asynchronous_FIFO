`timescale 1ns/1ps

module tb;

  localparam DATA_WIDTH = 256;
  localparam ADDR_WIDTH = 4;
  localparam DEPTH = (1 << ADDR_WIDTH);
  localparam ALMOST_FULL_THRESH = 2;
  localparam ALMOST_EMPTY_THRESH = 2;

  reg wr_clk;
  reg rd_clk;
  reg rst_n;

  reg wr_en;
  reg [DATA_WIDTH-1:0] wdata;
  wire full;
  wire almost_full;
  wire overflow;

  reg rd_en;
  wire [DATA_WIDTH-1:0] rdata;
  wire empty;
  wire almost_empty;
  wire underflow;

  wire [ADDR_WIDTH:0] wr_data_count;
  wire [ADDR_WIDTH:0] rd_data_count;

  integer errors;
  integer test_num;


  async_fifo #(
    .DATA_WIDTH(DATA_WIDTH),
    .ADDR_WIDTH(ADDR_WIDTH),
    .ALMOST_FULL_THRESH(ALMOST_FULL_THRESH),
    .ALMOST_EMPTY_THRESH(ALMOST_EMPTY_THRESH)
  ) dut (
    .wr_clk(wr_clk),
    .rd_clk(rd_clk),
    .rst_n(rst_n),

    .wr_en(wr_en),
    .wdata(wdata),
    .full(full),
    .almost_full(almost_full),
    .overflow(overflow),

    .rd_en(rd_en),
    .rdata(rdata),
    .empty(empty),
    .almost_empty(almost_empty),
    .underflow(underflow),

    .wr_data_count(wr_data_count),
    .rd_data_count(rd_data_count)
  );


  initial begin
    wr_clk = 1'b0;
    forever #5 wr_clk = ~wr_clk;
  end

  initial begin
    rd_clk = 1'b0;
    #3.5;
    forever #7 rd_clk = ~rd_clk;
  end


  reg [DATA_WIDTH-1:0] model_mem [0:4095];
  integer model_wr_ptr;
  integer model_rd_ptr;
  integer model_count;
  reg [DATA_WIDTH-1:0] exp_rdata;


  function [DATA_WIDTH-1:0] gen_data;
    input [31:0] n; // Changed 'integer' to [31:0] for definite width
    begin
      gen_data = {
        (32'hA5A50000 ^ n),
        (32'hA5A5A000 ^ (n + 32'd1)), // Explicitly 32-bit addition
        (32'h11111000 ^ (n + 32'd2)),
        (32'h22222000 ^ (n + 32'd3)),
        (32'h33333000 ^ (n + 32'd4)),
        (32'h44444000 ^ (n + 32'd5)),
        (32'h55555000 ^ (n + 32'd6)),
        (32'h66666000 ^ (n + 32'd7))
      };
    end
  endfunction



  task init_signals;
    begin
      rst_n = 1'b0;
      wr_en = 1'b0;
      rd_en = 1'b0;
      wdata = {DATA_WIDTH{1'b0}};
      errors = 0;
      test_num = 0;

      model_wr_ptr = 0;
      model_rd_ptr = 0;
      model_count = 0;
      exp_rdata = {DATA_WIDTH{1'b0}};
    end
  endtask

  task apply_reset;
    begin
      $display("\n[T%0d] Applying reset...", test_num);
      rst_n = 1'b0;
      wr_en = 1'b0;
      rd_en = 1'b0;
      wdata = {DATA_WIDTH{1'b0}};

      model_wr_ptr = 0;
      model_rd_ptr = 0;
      model_count = 0;

      repeat (4) @(posedge wr_clk);
      repeat (4) @(posedge rd_clk);

      rst_n = 1'b1;

      // allow pointer synchronizers to settle
      repeat (4) @(posedge wr_clk);
      repeat (4) @(posedge rd_clk);
    end
  endtask

  task write_one;
    input [DATA_WIDTH-1:0] data_in;
    begin
      @(negedge wr_clk);
      wr_en = 1'b1;
      wdata = data_in;
      
      @(negedge wr_clk);
      wr_en = 1'b0;
    end
  endtask

  task read_one;
    begin
      @(negedge rd_clk);
      rd_en = 1'b1;
      @(negedge rd_clk);
      rd_en = 1'b0;
    end
  endtask

  task write_burst;
    input integer count;
    input integer base;
    integer i;
    begin
      @(negedge wr_clk);
      wr_en = 1'b1;
      for (i = 0; i < count; i = i + 1) begin
        wdata = gen_data(base + i);
        @(negedge wr_clk);
      end
      wr_en = 1'b0;
    end
  endtask

  task read_burst;
    input integer count;
    integer i;
    begin
      @(negedge rd_clk);
      rd_en = 1'b1;
      for (i = 0; i < count; i = i + 1) begin
        @(negedge rd_clk);
      end
      rd_en = 1'b0;
    end
  endtask

  task wait_rd_sync;
    begin
      // allow write pointer to reach read domain
      repeat (3) @(posedge rd_clk);
    end
  endtask

  task wait_wr_sync;
    begin
      // allow read pointer to reach write domain
      repeat (3) @(posedge wr_clk);
    end
  endtask




  reg wr_en_s;
  reg full_s;
  reg [DATA_WIDTH-1:0] wdata_s;

  always @(posedge wr_clk) begin
    wr_en_s = wr_en;
    full_s = full;
    wdata_s = wdata;

    #1;
    if (rst_n) begin
      if (wr_en_s && !full_s) begin
        model_mem[model_wr_ptr ] = wdata_s;
        model_wr_ptr = (model_wr_ptr + 1) % 4096;
        model_count = model_count + 1;
        $display("%t datain completed  wr_en=%b full=%b  count=%0d",$time, wr_en_s, full_s, model_count);

        if (overflow !== 1'b0) begin
          $display("ERROR @ %0t : overflow asserted during legal write", $time);
          errors = errors + 1;
        end
      end
      else if (wr_en_s && full_s) begin
        if (overflow !== 1'b1) begin
          $display("ERROR @ %0t : overflow not asserted on write-when-full", $time);
          errors = errors + 1;
        end
      end
      else begin
        if (overflow !== 1'b0) begin
          $display("ERROR @ %0t : overflow asserted unexpectedly", $time);
          errors = errors + 1;
        end
      end
    end
  end

 


  reg rd_en_s;
  reg empty_s;

  always @(posedge rd_clk) begin
    rd_en_s = rd_en;
    empty_s = empty;

    if (rst_n && rd_en_s && !empty_s) begin
      exp_rdata = model_mem[model_rd_ptr];
      model_rd_ptr = (model_rd_ptr + 1) % 4096;
      model_count = model_count - 1;
      $display("%t dataout done rd_en=%b empty=%b count=%0d",$time, rd_en_s, empty_s, model_count);

      #1;
      if (rdata !== exp_rdata) begin
        $display("ERROR @ %0t : Data mismatch!", $time);
        $display("    Expected = %h", exp_rdata);
        $display("    Got      = %h", rdata);
        errors = errors + 1;
      end

      if (underflow !== 1'b0) begin
        $display("ERROR @ %0t : underflow asserted during legal read", $time);
        errors = errors + 1;
      end
    end
    else if (rst_n && rd_en_s && empty_s) begin
      #1;
      if (underflow !== 1'b1) begin
        $display("ERROR @ %0t : underflow not asserted on read-when-empty", $time);
        errors = errors + 1;
      end
    end
    else if (rst_n) begin
      #1;
      if (underflow !== 1'b0) begin
        $display("ERROR @ %0t : underflow asserted unexpectedly", $time);
        errors = errors + 1;
      end
    end
  end
always @(posedge rd_clk) begin
  $display("%t rd_en=%b rd_en_s=%b empty=%b empty_s=%b",
           $time, rd_en, rd_en_s, empty, empty_s);
end



  initial begin
    init_signals();

    // TEST 1 : Reset and idle checks
    test_num = 1;
    apply_reset();

    $display("[T%0d] Checking reset defaults...", test_num);
    if (empty !== 1'b1) begin
      $display("ERROR: FIFO should be empty after reset");
      errors = errors + 1;
    end
    if (full !== 1'b0) begin
      $display("ERROR: FIFO should not be full after reset");
      errors = errors + 1;
    end
    if (almost_empty !== 1'b1) begin
      $display("ERROR: almost_empty should be asserted after reset");
      errors = errors + 1;
    end

    // TEST 2 : Underflow check
    test_num = 2;
    $display("\n[T%0d] Underflow check...", test_num);
    read_one();

    // TEST 3 : Single write/read data integrity
    test_num = 3;
    $display("\n[T%0d] Single write/read check...", test_num);
    write_one(gen_data(100));
    wait_rd_sync();
    

    if (empty !== 1'b0) begin
      $display("ERROR: FIFO empty should deassert after write reaches read domain");
      errors = errors + 1;
    end

    read_one();
    wait_wr_sync();

    if (model_count != 0) begin
      $display("ERROR: model_count expected 0, got %0d", model_count);
      errors = errors + 1;
    end

    // TEST 4 : Fill FIFO to full
    test_num = 4;
    $display("\n[T%0d] Fill FIFO to full...", test_num);
    write_burst(DEPTH, 200);

    // allow full flag to settle in write domain
    repeat (2) @(posedge wr_clk);

    if (full !== 1'b1) begin
      $display("ERROR: FIFO full should assert after DEPTH writes");
      errors = errors + 1;
    end

    if (almost_full !== 1'b1) begin
      $display("ERROR: almost_full should assert near/full condition");
      errors = errors + 1;
    end

    // TEST 5 : Overflow check
    test_num = 5;
    $display("\n[T%0d] Overflow check...", test_num);
    write_one(gen_data(999));

    // TEST 6 : Drain FIFO to empty
    test_num = 6;
    $display("\n[T%0d] Drain FIFO to empty...", test_num);
    read_burst(DEPTH);
    wait_rd_sync();
    wait_wr_sync();

    if (empty !== 1'b1) begin
      $display("ERROR: FIFO empty should assert after draining all data");
      errors = errors + 1;
    end

    if (almost_empty !== 1'b1) begin
      $display("ERROR: almost_empty should assert when FIFO is nearly empty/empty");
      errors = errors + 1;
    end

    // TEST 7 : Wrap-around behavior
    test_num = 7;
    $display("\n[T%0d] Wrap-around behavior...", test_num);

    write_burst(DEPTH/2, 1000);
    wait_rd_sync();

    read_burst(DEPTH/4);
    wait_wr_sync();

    write_burst(DEPTH/2, 2000);
    wait_rd_sync();

    read_burst((DEPTH/2) - (DEPTH/4) + (DEPTH/2));
    wait_wr_sync();
    wait_rd_sync();

    if (model_count != 0) begin
      $display("ERROR: model_count expected 0 after wrap-around test, got %0d", model_count);
      errors = errors + 1;
    end

    // TEST 8 : Concurrent write/read stress
    test_num = 8;
    $display("\n[T%0d] Concurrent write/read stress...", test_num);

    fork
      begin : WR_STIM
        integer i;
        for (i = 0; i < 40; i = i + 1) begin
          @(negedge wr_clk);
          if (($random % 4) != 0) begin
            wr_en = 1'b1;
            wdata = gen_data(3000 + i);
          end else begin
            wr_en = 1'b0;
            wdata = gen_data(3000 + i);
          end
        end
        @(negedge wr_clk);
        wr_en = 1'b0;
      end

      begin : RD_STIM
        integer j;
        for (j = 0; j < 45; j = j + 1) begin
          @(negedge rd_clk);
          if (($random % 3) != 0)
            rd_en = 1'b1;
          else
            rd_en = 1'b0;
        end
        @(negedge rd_clk);
        rd_en = 1'b0;
      end
    join

    // drain remaining contents
    repeat (5) wait_rd_sync();
    while (empty !== 1'b1) begin
      read_one();
      wait_wr_sync();
    end

    // Summary
    $display("\n============================================================");
    if (errors == 0)
      $display("TEST PASSED: No errors detected.");
    else
      $display("TEST FAILED: %0d error(s) detected.", errors);
    $display("============================================================\n");

    #50;
    $finish;
  end

  initial begin
    $dumpfile("dump.vcd");
    $dumpvars(0, tb.dut);
  end

endmodule