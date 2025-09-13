//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2025/07/20 23:06:28
// Design Name: 
// Module Name: Compute_Route
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: Synthesizable route computation logic for a 5-port router.
//              This version has been refactored for correct synthesis by
//              separating combinational and sequential logic.
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Revision 1.00 - Refactored for synthesizability.
// Revision 1.10 - Restructured the combinational logic.
// Revision 1.20 - Moved all procedural block variable declarations to the module scope.
// Revision 1.30 - Changed sequential array assignment to a for-loop for better compatibility.
// Revision 1.40 - Corrected tail flit handling logic to prevent premature route clearing.
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module compute_route #(
    parameter NUM_PORTS = 5,              // E/W/S/N/Local
    parameter LOG_NUM_PORTS = 3,          // log2(5) = 3
    parameter FLIT_WIDTH = 66,
    parameter NOP_MCAST_WIDTH = 36,       // NoP multicast bits
    parameter NOC_MCAST_WIDTH = 20,       // NoC multicast bits
    parameter NOP_UCAST_WIDTH = 6,        // NoP unicast bits (log2(36))
    parameter NOC_UCAST_WIDTH = 5,        // NoC unicast bits (log2(20))
    parameter MCAST_DEST_WIDTH = 56,      // 36 + 20
    parameter UCAST_DEST_WIDTH = 11       // 6 + 5
)(
    input wire clk,
    input wire rst,
    
    // Current router's NoP ID
    input  wire [NOP_UCAST_WIDTH-1:0]  nop_id,
    
    // Input ports
    input  wire [FLIT_WIDTH-1:0]       flit_in_0,
    input  wire [FLIT_WIDTH-1:0]       flit_in_1,
    input  wire [FLIT_WIDTH-1:0]       flit_in_2,
    input  wire [FLIT_WIDTH-1:0]       flit_in_3,
    input  wire [FLIT_WIDTH-1:0]       flit_in_4,
    input  wire [NUM_PORTS-1:0]        in_valid,
    
    // Flattened Look-Up Tables (LUTs)
    input  wire [NOP_MCAST_WIDTH*NUM_PORTS-1:0] NoPRouteLUT_flat,
    input  wire [NOC_MCAST_WIDTH*NUM_PORTS-1:0] NoCRouteLUT_flat,
    
    // Per-port destination vector outputs
    output wire [NUM_PORTS-1:0]        out_dest_0,
    output wire [NUM_PORTS-1:0]        out_dest_1,
    output wire [NUM_PORTS-1:0]        out_dest_2,
    output wire [NUM_PORTS-1:0]        out_dest_3,
    output wire [NUM_PORTS-1:0]        out_dest_4,

    // Per-port multicast flag output (1 bit per port)
    output wire [NUM_PORTS-1:0]        is_mcast
);

    // Flit type definitions
    localparam FLIT_TYPE_BODY = 2'b00;
    localparam FLIT_TYPE_HEAD = 2'b01;
    localparam FLIT_TYPE_TAIL = 2'b10;
    localparam FLIT_TYPE_SNGL = 2'b11; // Single-flit packet

    // --- Internal Wires and Registers ---

    wire [FLIT_WIDTH-1:0] flit_in [0:NUM_PORTS-1];
    wire [NUM_PORTS-1:0] NoPRouteLUT [0:NOP_MCAST_WIDTH-1];
    wire [NUM_PORTS-1:0] NoCRouteLUT [0:NOC_MCAST_WIDTH-1];

    // State-holding registers
    reg [NUM_PORTS-1:0] route_reg [0:NUM_PORTS-1];
    reg [NUM_PORTS-1:0] is_mcast_reg;

    // Combinational logic outputs, representing the 'next' state for registers.
    reg [NUM_PORTS-1:0] route_next [0:NUM_PORTS-1];
    reg [NUM_PORTS-1:0] is_mcast_next;
    
    // Combinational logic for immediate outputs
    reg [NUM_PORTS-1:0] out_dest_combo [0:NUM_PORTS-1];
    reg [NUM_PORTS-1:0] is_mcast_combo;


    wire [NOP_MCAST_WIDTH-1:0] nop_mask;

    // Local variables for calculation within the combinational always block.
    // Declared here at the module scope for standard synthesizable code.
    integer port_idx, dest_idx;
    reg [1:0] flit_type;
    reg is_header;
    reg is_tail;
    reg [NUM_PORTS-1:0]       calculated_route;
    reg                       calculated_mcast_flag;
    reg [NOP_MCAST_WIDTH-1:0] NoP_out_dest_mcast;
    reg [NOC_MCAST_WIDTH-1:0] NoC_out_dest_mcast;
    reg is_local_nop_mcast;
    reg is_remote_nop_mcast;
    reg [NOP_UCAST_WIDTH-1:0] NoP_out_dest_ucast;
    reg [NOC_UCAST_WIDTH-1:0] NoC_out_dest_ucast;
    reg is_local_nop_ucast;

    // --- Structural Assignments ---

    assign flit_in[0] = flit_in_0;
    assign flit_in[1] = flit_in_1;
    assign flit_in[2] = flit_in_2;
    assign flit_in[3] = flit_in_3;
    assign flit_in[4] = flit_in_4;

    assign out_dest_0 = out_dest_combo[0];
    assign out_dest_1 = out_dest_combo[1];
    assign out_dest_2 = out_dest_combo[2];
    assign out_dest_3 = out_dest_combo[3];
    assign out_dest_4 = out_dest_combo[4];
    assign is_mcast = is_mcast_combo;

    assign nop_mask = ~(1'b1 << nop_id);

    genvar i;
    generate
        for (i = 0; i < NOP_MCAST_WIDTH; i = i + 1) begin : nop_lut_gen
            assign NoPRouteLUT[i] = NoPRouteLUT_flat[i*NUM_PORTS +: NUM_PORTS];
        end
        for (i = 0; i < NOC_MCAST_WIDTH; i = i + 1) begin : noc_lut_gen
            assign NoCRouteLUT[i] = NoCRouteLUT_flat[i*NUM_PORTS +: NUM_PORTS];
        end
    endgenerate


    // --- Combinational Logic: Calculate next state and outputs ---
    always @(*) begin
        // Iterate over each port and determine its next state and output independently.
        for (port_idx = 0; port_idx < NUM_PORTS; port_idx = port_idx + 1) begin
            
            // Default behavior:
            // - Next state for registers holds the current state.
            // - Combinational output shows the current stored route.
            // This prevents latches and defines behavior for BODY flits.
            route_next[port_idx] = route_reg[port_idx];
            is_mcast_next[port_idx] = is_mcast_reg[port_idx];
            out_dest_combo[port_idx] = route_reg[port_idx];
            is_mcast_combo[port_idx] = is_mcast_reg[port_idx];

            if (in_valid[port_idx]) begin
                flit_type = flit_in[port_idx][65:64];
                is_header = (flit_type == FLIT_TYPE_HEAD) || (flit_type == FLIT_TYPE_SNGL);
                is_tail   = (flit_type == FLIT_TYPE_TAIL) || (flit_type == FLIT_TYPE_SNGL);

                // A) HEADER or SINGLE-FLIT: Calculate a new route
                if (is_header) begin
                    calculated_route = 'b0;
                    calculated_mcast_flag = 1'b0;

                    // A.1) Multicast Packet
                    if (flit_in[port_idx][56]) begin
                        NoP_out_dest_mcast = flit_in[port_idx][55:20];
                        NoC_out_dest_mcast = flit_in[port_idx][19:0];
                        is_local_nop_mcast = NoP_out_dest_mcast[nop_id];
                        is_remote_nop_mcast = |(NoP_out_dest_mcast & nop_mask);

                        if (is_local_nop_mcast) begin
                            for (dest_idx = 0; dest_idx < NOC_MCAST_WIDTH; dest_idx = dest_idx + 1) begin
                                if (NoC_out_dest_mcast[dest_idx]) begin
                                    calculated_route = calculated_route | NoCRouteLUT[dest_idx];
                                end
                            end
                        end
                        if (is_remote_nop_mcast) begin
                            for (dest_idx = 0; dest_idx < NOP_MCAST_WIDTH; dest_idx = dest_idx + 1) begin
                                if (NoP_out_dest_mcast[dest_idx]) begin
                                    if (NoPRouteLUT[dest_idx] != (1'b1 << port_idx)) begin
                                        calculated_route = calculated_route | NoPRouteLUT[dest_idx];
                                    end
                                end
                            end
                        end
                        calculated_mcast_flag = 1'b1;
                    end
                    // A.2) Unicast Packet
                    else begin
                        NoP_out_dest_ucast = flit_in[port_idx][10:5];
                        NoC_out_dest_ucast = flit_in[port_idx][4:0];
                        is_local_nop_ucast = (NoP_out_dest_ucast == nop_id);
                        
                        if (is_local_nop_ucast) begin
                            calculated_route = NoCRouteLUT[NoC_out_dest_ucast];
                        end else begin
                            calculated_route = NoPRouteLUT[NoP_out_dest_ucast];
                        end
                        calculated_mcast_flag = 1'b0;
                    end

                    // For a header, both the immediate output and the next state are the newly calculated route.
                    out_dest_combo[port_idx] = calculated_route;
                    is_mcast_combo[port_idx] = calculated_mcast_flag;
                    route_next[port_idx] = calculated_route;
                    is_mcast_next[port_idx] = calculated_mcast_flag;
                end
                // B) TAIL or SINGLE-FLIT: Clear the internal state for the *next* cycle.
                else if (is_tail) begin
                    // The output for the tail flit remains the current route (set by default).
                    // Only the next state is cleared.
                    route_next[port_idx] = 5'b0;
                    is_mcast_next[port_idx] = 1'b0;
                end
                // C) BODY: Do nothing, the default assignments at the top of the loop handle it.
            end
        end
    end

        integer j;
    // --- Sequential Logic: State Update ---
    always @(posedge clk or posedge rst) begin

        if (rst) begin
            for (j = 0; j < NUM_PORTS; j = j + 1) begin
                route_reg[j] <= 5'b0;
            end
            is_mcast_reg <= 5'b0;
        end else begin
            // Use a for-loop for array assignment for maximum compatibility.
            for (j = 0; j < NUM_PORTS; j = j + 1) begin
                route_reg[j] <= route_next[j];
            end
            is_mcast_reg <= is_mcast_next;
        end
    end

endmodule
