`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: NVIDIA
// Engineer:
//
// Create Date: 2025/07/16
// Design Name: arbitration_logic
// Module Name: arbitration_logic
// Project Name: Simba Hybrid Router
// Target Devices: FPGA
// Tool Versions:
// Description:  Verilog HDL implementation of the main arbitration logic,
//               implementing multicast-priority arbitration with round-robin
//               unicast arbitration as fallback.
//
// Dependencies: ARBITER.v (the Round-Robin Arbiter module)
//
// Revision:
// Revision 0.02 - Optimized logic flow and improved multicast handling
// Additional Comments:
//   - Multicast has higher priority than unicast
//   - Implements complete multicast suppression when any output is unavailable
//   - Uses round-robin arbitration for unicast conflicts
//////////////////////////////////////////////////////////////////////////////////

module arbitration_logic #(
    parameter packet_type_WIDTH = 2, // Flit type width
    parameter NUM_PORTS = 5,         // Total number of ports
    parameter Port_ID_WIDTH = $clog2(NUM_PORTS)
) (
    input wire clk,
    input wire rst,

    // Input flit data
    input wire [packet_type_WIDTH-1:0] flit_in0,
    input wire [packet_type_WIDTH-1:0] flit_in1,
    input wire [packet_type_WIDTH-1:0] flit_in2,
    input wire [packet_type_WIDTH-1:0] flit_in3,
    input wire [packet_type_WIDTH-1:0] flit_in4,
    
    // Control signals
    input wire [NUM_PORTS-1:0] in_valid,
    input wire [NUM_PORTS-1:0] is_mcast,
    
    // Destination matrices (flattened)
    input wire [NUM_PORTS-1:0] out_dest_flat0,
    input wire [NUM_PORTS-1:0] out_dest_flat1,
    input wire [NUM_PORTS-1:0] out_dest_flat2,
    input wire [NUM_PORTS-1:0] out_dest_flat3,
    input wire [NUM_PORTS-1:0] out_dest_flat4,
    
    // Output port status
    input wire [NUM_PORTS-1:0] is_get_new_packet,
    input wire [NUM_PORTS-1:0] ofifo_is_num_available,
    input wire [NUM_PORTS-1:0] ofifo_not_full,

    // Output matrices (flattened)
    output wire [NUM_PORTS-1:0] valid_out0,
    output wire [NUM_PORTS-1:0] valid_out1,
    output wire [NUM_PORTS-1:0] valid_out2,
    output wire [NUM_PORTS-1:0] valid_out3,
    output wire [NUM_PORTS-1:0] valid_out4,
    
    output wire [NUM_PORTS-1:0] select_out0,
    output wire [NUM_PORTS-1:0] select_out1,
    output wire [NUM_PORTS-1:0] select_out2,
    output wire [NUM_PORTS-1:0] select_out3,
    output wire [NUM_PORTS-1:0] select_out4,
    
    output wire [Port_ID_WIDTH-1:0] select_id_out0,
    output wire [Port_ID_WIDTH-1:0] select_id_out1,
    output wire [Port_ID_WIDTH-1:0] select_id_out2,
    output wire [Port_ID_WIDTH-1:0] select_id_out3,
    output wire [Port_ID_WIDTH-1:0] select_id_out4
);

    // Flit type definitions
    localparam BODY = 2'b00;
    localparam HEAD = 2'b01;
    localparam TAIL = 2'b10;
    localparam SNGL = 2'b11;

    // Internal 2D arrays
    wire [packet_type_WIDTH-1:0] flit_in_internal [NUM_PORTS-1:0];
    wire [NUM_PORTS-1:0] out_dest_internal [NUM_PORTS-1:0];
    
    reg [NUM_PORTS-1:0] valid_internal [NUM_PORTS-1:0];
    reg [NUM_PORTS-1:0] select_internal [NUM_PORTS-1:0];
    reg [Port_ID_WIDTH-1:0] select_id_internal [NUM_PORTS-1:0];
    
    // Intermediate computation arrays
    reg [NUM_PORTS-1:0] valid_transpose [NUM_PORTS-1:0];
    reg [NUM_PORTS-1:0] select_transpose [NUM_PORTS-1:0];
    reg [NUM_PORTS-1:0] mcast_valid_transpose [NUM_PORTS-1:0];
    reg [NUM_PORTS-1:0] not_head_flit;
    
    // Round-robin arbiter outputs
    wire [NUM_PORTS-1:0] arbitrated_unicast_select [NUM_PORTS-1:0];
    
    // Map flattened inputs to internal arrays
    assign flit_in_internal[0] = flit_in0;
    assign flit_in_internal[1] = flit_in1;
    assign flit_in_internal[2] = flit_in2;
    assign flit_in_internal[3] = flit_in3;
    assign flit_in_internal[4] = flit_in4;
    
    assign out_dest_internal[0] = out_dest_flat0;
    assign out_dest_internal[1] = out_dest_flat1;
    assign out_dest_internal[2] = out_dest_flat2;
    assign out_dest_internal[3] = out_dest_flat3;
    assign out_dest_internal[4] = out_dest_flat4;
    
    // Function to convert one-hot to binary
    function [Port_ID_WIDTH-1:0] one_hot_to_bin;
        input [NUM_PORTS-1:0] one_hot_in;
        integer k;
        begin
            one_hot_to_bin = 0;
            for (k = 0; k < NUM_PORTS; k = k + 1) begin
                if (one_hot_in[k]) begin
                    one_hot_to_bin = k[Port_ID_WIDTH-1:0];
                end
            end
        end
    endfunction
    
    // Main combinational logic
    integer i, j, k;
    always @(*) begin
        // Initialize all arrays
        for (i = 0; i < NUM_PORTS; i = i + 1) begin
            valid_internal[i] = 0;
            select_internal[i] = 0;
            select_id_internal[i] = 0;
            valid_transpose[i] = 0;
            select_transpose[i] = 0;
            mcast_valid_transpose[i] = 0;
            not_head_flit[i] = 0;
        end
        
        // Step 1: Calculate valid requests for each input
        for (i = 0; i < NUM_PORTS; i = i + 1) begin
            if (in_valid[i]) begin
                not_head_flit[i] = (flit_in_internal[i] != HEAD);
                
                for (k = 0; k < NUM_PORTS; k = k + 1) begin
                    // Unicast valid calculation
                    valid_transpose[i][k] = 
                        (!is_mcast[i] && 
                         out_dest_internal[i][k] && 
                         (is_get_new_packet[k] || not_head_flit[i]) && 
                         ofifo_not_full[k]) ? 1'b1 : 1'b0;
                    
                    // Multicast valid calculation
                    mcast_valid_transpose[i][k] = 
                        (is_mcast[i] && 
                         out_dest_internal[i][k] && 
                         ((is_get_new_packet[k] && ofifo_is_num_available[k]) ||
                          (not_head_flit[i] && ofifo_not_full[k]))) ? 1'b1 : 1'b0;
                end
            end
        end
        
        // Step 2: Multicast suppression - all-or-nothing policy
        for (i = 0; i < NUM_PORTS; i = i + 1) begin
            if (mcast_valid_transpose[i] != out_dest_internal[i]) begin
                mcast_valid_transpose[i] = 0;
            end
        end
        
        // Step 3: Multicast selection with priority (lower input index = higher priority)
        for (i = 0; i < NUM_PORTS; i = i + 1) begin
            if (mcast_valid_transpose[i] != 0) begin
                select_transpose[i] = mcast_valid_transpose[i];
                
                // Update select matrix
                for (k = 0; k < NUM_PORTS; k = k + 1) begin
                    select_internal[k][i] = select_transpose[i][k];
                end
                
                // Suppress lower priority multicasts
                for (j = i + 1; j < NUM_PORTS; j = j + 1) begin
                    for (k = 0; k < NUM_PORTS; k = k + 1) begin
                        if (mcast_valid_transpose[j][k] && (select_internal[k] != 0)) begin
                            mcast_valid_transpose[j] = 0;
                        end
                    end
                end
            end
        end
        
        // Step 4: Transpose valid matrix for output-centric view
        for (i = 0; i < NUM_PORTS; i = i + 1) begin
            for (j = 0; j < NUM_PORTS; j = j + 1) begin
                valid_internal[i][j] = valid_transpose[j][i];
            end
        end
        
        // Step 5: Calculate select IDs for multicast selections
        for (i = 0; i < NUM_PORTS; i = i + 1) begin
            if (select_internal[i] != 0) begin
                select_id_internal[i] = one_hot_to_bin(select_internal[i]);
            end
        end
    end
    
    // Instantiate round-robin arbiters for unicast
    genvar g;
    generate
        for (g = 0; g < NUM_PORTS; g = g + 1) begin : arbiter_gen
            ARBITER #(.SIZE(NUM_PORTS)) u_arbiter (
                .clk(clk),
                .rst(rst),
                .valid_in(valid_internal[g]),
                .select_out(arbitrated_unicast_select[g])
            );
        end
    endgenerate
    
    // Unicast arbitration for unselected outputs
    reg [NUM_PORTS-1:0] final_select [NUM_PORTS-1:0];
    reg [Port_ID_WIDTH-1:0] final_select_id [NUM_PORTS-1:0];
    
    always @(*) begin
        // Initialize final outputs with multicast selections
        for (i = 0; i < NUM_PORTS; i = i + 1) begin
            final_select[i] = select_internal[i];
            final_select_id[i] = select_id_internal[i];
        end
        
        // Apply unicast arbitration for outputs not selected by multicast
        for (i = 0; i < NUM_PORTS; i = i + 1) begin
            if ((select_internal[i] == 0) && (valid_internal[i] != 0)) begin
                // For unicast, if there's only one valid request, select it directly
                if ((valid_internal[i] & (valid_internal[i] - 1)) == 0) begin
                    // Only one bit set in valid_internal[i]
                    final_select[i] = valid_internal[i];
                    final_select_id[i] = one_hot_to_bin(valid_internal[i]);
                end else begin
                    // Multiple requests - use round-robin arbiter
                    final_select[i] = arbitrated_unicast_select[i];
                    final_select_id[i] = one_hot_to_bin(arbitrated_unicast_select[i]);
                end
            end
        end
    end
    
    // Output assignments
    assign valid_out0 = valid_internal[0];
    assign valid_out1 = valid_internal[1];
    assign valid_out2 = valid_internal[2];
    assign valid_out3 = valid_internal[3];
    assign valid_out4 = valid_internal[4];
    
    assign select_out0 = final_select[0];
    assign select_out1 = final_select[1];
    assign select_out2 = final_select[2];
    assign select_out3 = final_select[3];
    assign select_out4 = final_select[4];
    
    assign select_id_out0 = final_select_id[0];
    assign select_id_out1 = final_select_id[1];
    assign select_id_out2 = final_select_id[2];
    assign select_id_out3 = final_select_id[3];
    assign select_id_out4 = final_select_id[4];

endmodule