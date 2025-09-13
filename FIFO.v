//////////////////////////////////////////////////////////////////////////////////
// Company: Konkuk.Univ
// Engineer: Yena.Choi
// 
// Create Date: 2025/06/28 21:59:09
// Design Name: Simba_AI_Accerlator_Design
// Module Name: FIFO
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////
module FIFO #(parameter FIFO_DEPTH = 40, DATA_WIDTH = 66) (
    input  clk,
    input  rst,
    input  wren_i,
    input  rden_i,
    input  [DATA_WIDTH-1:0] wdata_i,
    output [DATA_WIDTH-1:0] rdata_o,
    output full_o,
    output empty_o
);
// localparam FIFO_DEPTH_LOGIC = $clog2(FIFO_DEPTH) ;
localparam FIFO_DEPTH_LOGIC = 2'd3;
integer i;
//pointer
reg [FIFO_DEPTH_LOGIC:0] wrptr;
reg [FIFO_DEPTH_LOGIC:0] rdptr;
//mem
reg[DATA_WIDTH-1:0] mem [0:FIFO_DEPTH-1];

// Write pointer counter seq logic
always@(posedge clk, posedge rst) begin
    if(rst) begin
        wrptr <= {(FIFO_DEPTH_LOGIC + 1){1'b0}};
    end
    else if (wren_i) begin
        wrptr <= wrptr + 'd1;
    end 
end

// Read pointer counter seq logic
always@(posedge clk, posedge rst) begin
    if(rst) begin
        rdptr <= {(FIFO_DEPTH_LOGIC + 1){1'b0}};
    end
    else if (rden_i) begin
        rdptr <= rdptr + 'd1;
    end 
end

//Write
always@(posedge clk, posedge rst) begin
    if(rst) begin
        for(i = 0; i < FIFO_DEPTH; i = i + 1) begin
            mem[i] <= 0;
        end
    end
    else if(wren_i) begin
        mem[wrptr[FIFO_DEPTH_LOGIC-1:0]] <= wdata_i ;
    end    
end

//Read
assign rdata_o = mem[rdptr[FIFO_DEPTH_LOGIC-1:0]];

// Full & Empty Check
assign empty_o = (wrptr == rdptr) ;
assign full_o = (wrptr[FIFO_DEPTH_LOGIC-1:0] == rdptr[FIFO_DEPTH_LOGIC-1:0]) & (wrptr[FIFO_DEPTH_LOGIC] != rdptr[FIFO_DEPTH_LOGIC]) ;

endmodule