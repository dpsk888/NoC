 `timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2025/07/23
// Design Name: top
// Module Name: top
// Project Name: 
// Target Devices: 
// Tool Versions: Vivado 2017.4
// Description: Top-level module for a hybrid router, structured based on HLS code.
//              Includes output FIFOs, state management, and multicast mask generation.
//              Modified for Verilog-2001 compatibility.
// 
// Dependencies: compute_route.v, arbitration_logic.v, CROSSBAR.v, FIFO.v
// 
// Revision:
// Revision 0.03 - Modified for Verilog-2001 compatibility
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module top(
input clk,
input rst,

// Flit Inputs
input [65:0] flit_in_0,
input [65:0] flit_in_1,
input [65:0] flit_in_2,
input [65:0] flit_in_3,
input [65:0] flit_in_4,
input [4:0]  in_valid,
input [4:0]  out_ready,

// Configuration Inputs
input [36*5-1:0] NoPRouteLUT_flat,
input [20*5-1:0] NoCRouteLUT_flat,
input [5:0] nop_id,

// Flit Outputs
output reg [4:0]  in_ready,
output [4:0]  out_valid,
output [65:0] flit_out_0,
output [65:0] flit_out_1,
output [65:0] flit_out_2,
output [65:0] flit_out_3,
output [65:0] flit_out_4
);

// --- Parameters ---
localparam NUM_PORTS = 5;
localparam LOG_NUM_PORTS = 3;
localparam FLIT_WIDTH = 66;
localparam NOP_MCAST_WIDTH = 36;
localparam NOC_MCAST_WIDTH = 20;
localparam MCAST_DEST_WIDTH = 56; // NOP_MCAST_WIDTH + NOC_MCAST_WIDTH
localparam FIFO_DEPTH = 40;

// Flit type definitions
localparam BODY = 2'b00;
localparam HEAD = 2'b01;
localparam TAIL = 2'b10;
localparam SNGL = 2'b11;

// --- Wires and Regs ---

// Route Computation outputs
wire [NUM_PORTS-1:0] out_dest_0, out_dest_1, out_dest_2, out_dest_3, out_dest_4;
wire [NUM_PORTS-1:0] is_mcast_rc, is_local_mask;

// Arbitration Logic outputs
wire [NUM_PORTS-1:0] select_out0, select_out1, select_out2, select_out3, select_out4;
wire [LOG_NUM_PORTS-1:0] select_id_out0, select_id_out1, select_id_out2, select_id_out3, select_id_out4;
wire [NUM_PORTS-1:0] is_push;

// Crossbar outputs (to FIFO inputs)
wire [FLIT_WIDTH-1:0] crossbar_flit_out [0:NUM_PORTS-1];

// FIFO signals
wire [FLIT_WIDTH-1:0] fifo_dout [0:NUM_PORTS-1];
wire [NUM_PORTS-1:0] fifo_full;
wire [NUM_PORTS-1:0] fifo_empty;
wire [NUM_PORTS-1:0] ofifo_not_full;

// State signals for Arbitration
reg [NUM_PORTS-1:0] is_get_new_packet_reg;

// Multicast masks for Crossbar
wire [MCAST_DEST_WIDTH-1:0] mcast_mask_local [0:NUM_PORTS-1];
wire [MCAST_DEST_WIDTH-1:0] mcast_mask_remote [0:NUM_PORTS-1];

// for pipelining
reg [FLIT_WIDTH-1:0] flit_in_0_reg, flit_in_1_reg, flit_in_2_reg, flit_in_3_reg, flit_in_4_reg;
reg [4:0]  in_valid_reg ;

// --- Input Registering Logic (Pipelining) ---
always @(posedge clk or posedge rst) begin
    if (rst) begin
        flit_in_0_reg <= 0;
        flit_in_1_reg <= 0;
        flit_in_2_reg <= 0;
        flit_in_3_reg <= 0;
        flit_in_4_reg <= 0;
       // in_valid_reg  <= 5'b0;
    end 
    else if(in_valid) begin
        flit_in_0_reg <= flit_in_0;
        flit_in_1_reg <= flit_in_1;
        flit_in_2_reg <= flit_in_2;
        flit_in_3_reg <= flit_in_3;
        flit_in_4_reg <= flit_in_4;
       // in_valid_reg  <= in_valid;
    end
    else begin
        flit_in_0_reg <= 0;
        flit_in_1_reg <= 0;
        flit_in_2_reg <= 0;
        flit_in_3_reg <= 0;
        flit_in_4_reg <= 0;
    end
end

always @(posedge clk or posedge rst) begin
    if (rst) begin
        in_valid_reg  <= 5'b0;
    end 
    else if(in_valid)begin
        in_valid_reg  <= in_valid;
    end
    else begin
        in_valid_reg <= 5'b0;
    end
end

// --- Multicast Mask Computation (Combinational) ---

wire [NUM_PORTS-1:0] NoPRouteLUT [0:NOP_MCAST_WIDTH-1];
wire [NUM_PORTS-1:0] NoCRouteLUT [0:NOC_MCAST_WIDTH-1];

assign out_valid = {!fifo_empty[4], !fifo_empty[3], !fifo_empty[2], !fifo_empty[1], !fifo_empty[0]};

genvar lut_idx_gen;
generate
    for (lut_idx_gen = 0; lut_idx_gen < NOP_MCAST_WIDTH; lut_idx_gen = lut_idx_gen + 1) begin : unflatten_nop_lut
        assign NoPRouteLUT[lut_idx_gen] = NoPRouteLUT_flat[lut_idx_gen*NUM_PORTS +: NUM_PORTS];
    end
    for (lut_idx_gen = 0; lut_idx_gen < NOC_MCAST_WIDTH; lut_idx_gen = lut_idx_gen + 1) begin : unflatten_noc_lut
        assign NoCRouteLUT[lut_idx_gen] = NoCRouteLUT_flat[lut_idx_gen*NUM_PORTS +: NUM_PORTS];
    end
endgenerate

always @(*) begin
     // in_ready[0] 계산: 포트 1, 2, 3, 4와의 경쟁에서 모두 이겨야 함
       // 포트 0은 인덱스가 가장 낮으므로, 다른 포트의 mcast가 더 높을 때만 우선순위를 뺏김
       in_ready[0] = !( ((out_dest_0 & out_dest_1) & (is_mcast_rc[1] > is_mcast_rc[0])) |
                        ((out_dest_0 & out_dest_2) & (is_mcast_rc[2] > is_mcast_rc[0])) |
                        ((out_dest_0 & out_dest_3) & (is_mcast_rc[3] > is_mcast_rc[0])) |
                        ((out_dest_0 & out_dest_4) & (is_mcast_rc[4] > is_mcast_rc[0])) );

       // in_ready[1] 계산: 포트 0, 2, 3, 4와의 경쟁에서 모두 이겨야 함
       // vs 포트 0: 포트 0이 mcast가 같거나 높고 인덱스가 낮으므로 우선순위가 높음
       // vs 포트 2,3,4: 포트 1이 인덱스가 낮으므로, 상대방의 mcast가 더 높을 때만 우선순위를 뺏김
       in_ready[1] = !( ((out_dest_1 & out_dest_0) & (is_mcast_rc[0] >= is_mcast_rc[1])) |
                        ((out_dest_1 & out_dest_2) & (is_mcast_rc[2] > is_mcast_rc[1]))  |
                        ((out_dest_1 & out_dest_3) & (is_mcast_rc[3] > is_mcast_rc[1]))  |
                        ((out_dest_1 & out_dest_4) & (is_mcast_rc[4] > is_mcast_rc[1])) );  

       // in_ready[2] 계산: 포트 0, 1, 3, 4와의 경쟁에서 모두 이겨야 함
       in_ready[2] = !( ((out_dest_2 & out_dest_0) & (is_mcast_rc[0] >= is_mcast_rc[2])) |
                        ((out_dest_2 & out_dest_1) & (is_mcast_rc[1] >= is_mcast_rc[2])) |
                        ((out_dest_2 & out_dest_3) & (is_mcast_rc[3] > is_mcast_rc[2]))  |
                        ((out_dest_2 & out_dest_4) & (is_mcast_rc[4] > is_mcast_rc[2])) );

       // in_ready[3] 계산: 포트 0, 1, 2, 4와의 경쟁에서 모두 이겨야 함
       in_ready[3] = !( ((out_dest_3 & out_dest_0) & (is_mcast_rc[0] >= is_mcast_rc[3])) |
                        ((out_dest_3 & out_dest_1) & (is_mcast_rc[1] >= is_mcast_rc[3])) |
                        ((out_dest_3 & out_dest_2) & (is_mcast_rc[2] >= is_mcast_rc[3])) |
                        ((out_dest_3 & out_dest_4) & (is_mcast_rc[4] > is_mcast_rc[3])) );
       
       // in_ready[4] 계산: 포트 0, 1, 2, 3과의 경쟁에서 모두 이겨야 함
       in_ready[4] = !( ((out_dest_4 & out_dest_0) & (is_mcast_rc[0] >= is_mcast_rc[4])) |
                        ((out_dest_4 & out_dest_1) & (is_mcast_rc[1] >= is_mcast_rc[4])) |
                        ((out_dest_4 & out_dest_2) & (is_mcast_rc[2] >= is_mcast_rc[4])) |
                        ((out_dest_4 & out_dest_3) & (is_mcast_rc[3] >= is_mcast_rc[4])) );
end
 genvar k_gen, j_gen;
   generate
       // 각 출력 포트(k_gen)에 대해 마스크를 계산
       for (k_gen = 0; k_gen < NUM_PORTS; k_gen = k_gen + 1) begin : compute_masks_gen
           
           // --- Remote Mask Calculation ---
           wire [NOP_MCAST_WIDTH-1:0] temp_mask_remote_nop;
           wire [NOC_MCAST_WIDTH-1:0] temp_mask_remote_noc;

           // 원격 목적지로 갈 경우, NoC 목적지 비트는 모두 보존 (다음 라우터가 처리)
           assign temp_mask_remote_noc = {NOC_MCAST_WIDTH{1'b1}};

           // 원격 NoP 목적지의 경우, 해당 목적지(j_gen)로 가는 경로가
           // 현재 출력 포트(k_gen)를 사용하고, 그 목적지가 현재 라우터가 아닐 경우에만 비트를 보존
           for (j_gen = 0; j_gen < NOP_MCAST_WIDTH; j_gen = j_gen + 1) begin : gen_remote_nop_mask_bit
               assign temp_mask_remote_nop[j_gen] = (NoPRouteLUT[j_gen][k_gen]) & (j_gen != nop_id);
           end

           assign mcast_mask_remote[k_gen] = {temp_mask_remote_nop, temp_mask_remote_noc};

           // --- Local Mask Calculation ---
           wire [NOP_MCAST_WIDTH-1:0] temp_mask_local_nop;
           wire [NOC_MCAST_WIDTH-1:0] temp_mask_local_noc;

           // 로컬 목적지로 갈 경우, NoP 목적지 비트는 현재 라우터 ID에 해당하는 것만 보존
           for (j_gen = 0; j_gen < NOP_MCAST_WIDTH; j_gen = j_gen + 1) begin : gen_local_nop_mask_bit
               assign temp_mask_local_nop[j_gen] = (j_gen == nop_id);
           end

           // 로컬 NoC 목적지의 경우, 해당 목적지(j_gen)로 가는 경로가
           // 현재 출력 포트(k_gen)를 사용하는 경우에만 비트를 보존
           for (j_gen = 0; j_gen < NOC_MCAST_WIDTH; j_gen = j_gen + 1) begin : gen_local_noc_mask_bit
               assign temp_mask_local_noc[j_gen] = NoCRouteLUT[j_gen][k_gen];
           end

           assign mcast_mask_local[k_gen] = {temp_mask_local_nop, temp_mask_local_noc};

       end
   endgenerate

// --- State Management Logic (Sequential) ---
generate
    genvar p_gen;
    for (p_gen = 0; p_gen < NUM_PORTS; p_gen = p_gen + 1) begin : gen_is_get_new_packet
        always @(posedge clk or posedge rst) begin
            if (rst) begin
                is_get_new_packet_reg[p_gen] <= 1'b1;
            end else begin
                if (is_push[p_gen]) begin
                    if (crossbar_flit_out[p_gen][65:64] == TAIL || crossbar_flit_out[p_gen][65:64] == SNGL) begin
                        is_get_new_packet_reg[p_gen] <= 1'b1;
                    end else if (crossbar_flit_out[p_gen][65:64] == HEAD) begin
                        is_get_new_packet_reg[p_gen] <= 1'b0;
                    end
                end
            end
        end
    end
endgenerate

// --- Module Instantiations ---

compute_route #(
    .NUM_PORTS(NUM_PORTS),
    .FLIT_WIDTH(FLIT_WIDTH),
    .NOP_MCAST_WIDTH(NOP_MCAST_WIDTH),
    .NOC_MCAST_WIDTH(NOC_MCAST_WIDTH),
    .MCAST_DEST_WIDTH(MCAST_DEST_WIDTH)
) compute_route_inst (
    .clk(clk),
    .rst(rst),
    .nop_id(nop_id),
    .flit_in_0(flit_in_0_reg), .flit_in_1(flit_in_1_reg), .flit_in_2(flit_in_2_reg), .flit_in_3(flit_in_3_reg), .flit_in_4(flit_in_4_reg),
    .in_valid(in_valid_reg),
    .NoPRouteLUT_flat(NoPRouteLUT_flat),
    .NoCRouteLUT_flat(NoCRouteLUT_flat),
    .out_dest_0(out_dest_0), .out_dest_1(out_dest_1), .out_dest_2(out_dest_2), .out_dest_3(out_dest_3), .out_dest_4(out_dest_4),
    .is_mcast(is_mcast_rc)
);

assign ofifo_not_full = ~fifo_full;

arbitration_logic #(
    .NUM_PORTS(NUM_PORTS),
    .Port_ID_WIDTH(LOG_NUM_PORTS)
) arbitration_logic_inst (
    .clk(clk),
    .rst(rst),
    .flit_in0(flit_in_0_reg[65:64]), .flit_in1(flit_in_1_reg[65:64]), .flit_in2(flit_in_2_reg[65:64]), .flit_in3(flit_in_3_reg[65:64]), .flit_in4(flit_in_4_reg[65:64]),
    .in_valid(in_valid_reg),
    .is_mcast(is_mcast_rc), 
    .out_dest_flat0(out_dest_0), .out_dest_flat1(out_dest_1), .out_dest_flat2(out_dest_2), .out_dest_flat3(out_dest_3), .out_dest_flat4(out_dest_4),
    .is_get_new_packet(is_get_new_packet_reg),
    .ofifo_is_num_available(ofifo_not_full),
    .ofifo_not_full(ofifo_not_full),
    .select_out0(select_out0), .select_out1(select_out1), .select_out2(select_out2), .select_out3(select_out3), .select_out4(select_out4),
    .select_id_out0(select_id_out0), .select_id_out1(select_id_out1), .select_id_out2(select_id_out2), .select_id_out3(select_id_out3), .select_id_out4(select_id_out4)
);

assign is_push[0] = |select_out0;
assign is_push[1] = |select_out1;
assign is_push[2] = |select_out2;
assign is_push[3] = |select_out3;
assign is_push[4] = |select_out4;

crossbar_traversal #(
    .NUM_PORTS(NUM_PORTS),
    .LOG_NUM_PORTS(LOG_NUM_PORTS),
    .MCAST_DEST_WIDTH(MCAST_DEST_WIDTH),
    .FLIT_WIDTH(FLIT_WIDTH)
) crossbar_traversal_inst (
    .flit_in_0(flit_in_0_reg), .flit_in_1(flit_in_1_reg), .flit_in_2(flit_in_2_reg), .flit_in_3(flit_in_3_reg), .flit_in_4(flit_in_4_reg), 
    .is_push_0(is_push[0]), .is_push_1(is_push[1]), .is_push_2(is_push[2]), .is_push_3(is_push[3]), .is_push_4(is_push[4]),
    .select_id_0(select_id_out0), .select_id_1(select_id_out1), .select_id_2(select_id_out2), .select_id_3(select_id_out3), .select_id_4(select_id_out4),
    .is_mcast_0(is_mcast_rc[0]), .is_mcast_1(is_mcast_rc[1]), .is_mcast_2(is_mcast_rc[2]), .is_mcast_3(is_mcast_rc[3]), .is_mcast_4(is_mcast_rc[4]),
    .is_local_mask_0(out_dest_0), .is_local_mask_1(out_dest_1), .is_local_mask_2(out_dest_2), .is_local_mask_3(out_dest_3), .is_local_mask_4(out_dest_4),
    .mcast_mask_local_0(mcast_mask_local[0]), .mcast_mask_local_1(mcast_mask_local[1]), .mcast_mask_local_2(mcast_mask_local[2]), .mcast_mask_local_3(mcast_mask_local[3]), .mcast_mask_local_4(mcast_mask_local[4]),
    .mcast_mask_remote_0(mcast_mask_remote[0]), .mcast_mask_remote_1(mcast_mask_remote[1]), .mcast_mask_remote_2(mcast_mask_remote[2]), .mcast_mask_remote_3(mcast_mask_remote[3]), .mcast_mask_remote_4(mcast_mask_remote[4]),
    .flit_out_0(crossbar_flit_out[0]), .flit_out_1(crossbar_flit_out[1]), .flit_out_2(crossbar_flit_out[2]), .flit_out_3(crossbar_flit_out[3]), .flit_out_4(crossbar_flit_out[4])
);
// Output FIFOs
genvar i_fifo;
generate
    for (i_fifo = 0; i_fifo < NUM_PORTS; i_fifo = i_fifo + 1) begin : fifo_gen
        FIFO #(
            .DATA_WIDTH(FLIT_WIDTH),
            .FIFO_DEPTH(FIFO_DEPTH)
        ) fifo_inst (
            .clk(clk),
            .rst(rst),
            .wren_i(is_push[i_fifo]),
            .rden_i(!fifo_empty[i_fifo] & out_ready[i_fifo]),
            .wdata_i(crossbar_flit_out[i_fifo]),
            .rdata_o(fifo_dout[i_fifo]),
            .full_o(fifo_full[i_fifo]),
            .empty_o(fifo_empty[i_fifo])
        );
    end
endgenerate

assign flit_out_0 = fifo_dout[0];
assign flit_out_1 = fifo_dout[1];
assign flit_out_2 = fifo_dout[2];
assign flit_out_3 = fifo_dout[3];
assign flit_out_4 = fifo_dout[4];

endmodule
