module async_fifo #(
  parameter DATA_WIDTH = 256,
  parameter ADDR_WIDTH = 4,
  parameter ALMOST_FULL_THRESH = 2,
  parameter ALMOST_EMPTY_THRESH = 2
)(
  input  wire wr_clk, rd_clk, rst_n, 
  input  wire   wr_en, rd_en, 
  input  wire [DATA_WIDTH-1:0] wdata,
  output reg full, 
  output reg overflow, 
  output reg empty, 
  output reg underflow,
  output wire almost_full, 
  output wire almost_empty,
  output reg [DATA_WIDTH-1:0] rdata,
  output wire [ADDR_WIDTH:0]   wr_data_count, 
  output wire [ADDR_WIDTH:0]   rd_data_count
);

  localparam DEPTH= 1 << ADDR_WIDTH;
  localparam PTR_WIDTH = ADDR_WIDTH+1;

  reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

  function [PTR_WIDTH-1:0] bin2gray (input [PTR_WIDTH-1:0] bin);
    bin2gray = (bin >> 1) ^ bin;
  endfunction

  function [PTR_WIDTH-1:0] gray2bin (input [PTR_WIDTH-1:0] gray);
    integer i;
    begin
      gray2bin[PTR_WIDTH-1] = gray[PTR_WIDTH-1];
      for (i = PTR_WIDTH-2; i >= 0; i = i - 1)
        gray2bin[i] = gray2bin[i+1] ^ gray[i];
    end
  endfunction

  reg  [PTR_WIDTH-1:0] wbin, wgray;
  wire [PTR_WIDTH-1:0] wbin_next, wgray_next;
  reg  [PTR_WIDTH-1:0] rbin, rgray;
  wire [PTR_WIDTH-1:0] rbin_next, rgray_next;


  reg [PTR_WIDTH-1:0] wq1_rgray, wq2_rgray;
  reg [PTR_WIDTH-1:0] rq1_wgray, rq2_wgray;


  wire [PTR_WIDTH-1:0] wq2_rbin = gray2bin(wq2_rgray);
  wire [PTR_WIDTH-1:0] rq2_wbin = gray2bin(rq2_wgray);


  assign wbin_next  = wbin + (wr_en && !full);
  assign wgray_next = bin2gray(wbin_next);

  assign rbin_next  = rbin + (rd_en && !empty);
  assign rgray_next = bin2gray(rbin_next);


  wire full_next  = (wgray_next == {~wq2_rgray[PTR_WIDTH-1:PTR_WIDTH-2], wq2_rgray[PTR_WIDTH-3:0]});
  wire empty_next = (rgray_next == rq2_wgray);


  assign wr_data_count = wbin - wq2_rbin;
  assign rd_data_count = rq2_wbin - rbin;
  assign almost_full   = (wr_data_count >= (DEPTH - ALMOST_FULL_THRESH));
  assign almost_empty  = (rd_data_count <= ALMOST_EMPTY_THRESH);

  // Synchronize Read pointer into Write domain (for Full flag)
  always @(posedge wr_clk or negedge rst_n) begin
    if (!rst_n) begin 
      wq1_rgray <= 0;
      wq2_rgray <= 0;
    end else begin
      wq1_rgray <= rgray;
      wq2_rgray <= wq1_rgray;
    end
  end

  // Synchronize Write pointer into Read domain (for Empty flag)
  always @(posedge rd_clk or negedge rst_n) begin
    if (!rst_n) begin 
      rq1_wgray <= 0;
      rq2_wgray <= 0;
    end else begin
      rq1_wgray <= wgray; // MUST sync the write pointer (wgray) here
      rq2_wgray <= rq1_wgray;
    end
  end

  // WRITE Logic
  always @(posedge wr_clk or negedge rst_n) begin
    if (!rst_n) begin
      wbin <= 0;
      wgray<= 0;
      full <= 1'b0;
      overflow<= 1'b0;
    end else begin
      overflow <= 1'b0;
      if (wr_en && !full) begin
        mem[wbin[ADDR_WIDTH-1:0]] <= wdata;
        wbin  <= wbin_next;
        wgray <= wgray_next;
      end else if (wr_en && full) begin
        overflow <= 1'b1;
      end
      full <= full_next;
    end
  end

  // READ Logic
  always @(posedge rd_clk or negedge rst_n) begin
    if (!rst_n) begin
      rbin <= 0;
      rgray<= 0;
      rdata<= 0;
      empty<= 1'b1;
      underflow<= 1'b0;
    end else begin
      underflow <= 1'b0;
      if (rd_en && !empty) begin
        rdata <= mem[rbin[ADDR_WIDTH-1:0]];
        rbin  <= rbin_next;
        rgray <= rgray_next;
      end else if (rd_en && empty) begin
        underflow <= 1'b1;
      end
      empty <= empty_next;
    end
  end

endmodule