`timescale 1ns / 10ps

//////////////////////////////////////////////////////////////////////////////////
//
// Company:
// Engineer:
//
// Create Date: 2025/08/01
// Design Name: testbench
// Module Name: tb_Top
// Project Name:
// Target Devices:
// Tool Versions:
// Description: Final, robust testbench for the hybrid router.
//
// Dependencies: top.v
//
// Revision:
// Revision 14.00 - Changed 'bit' data type to 'reg' for better
//                Verilog-2001 compatibility.
//
//////////////////////////////////////////////////////////////////////////////////

module tb_Top;

    // Parameters
    parameter CLK_PERIOD = 20;
    parameter NUM_PORTS = 5;
    parameter FLIT_WIDTH = 66;
    parameter GRID_WIDTH = 4;
    parameter GRID_HEIGHT = 5;
    parameter NUM_NOC_ROUTERS = GRID_WIDTH * GRID_HEIGHT; // 20

    // Flit Types
    parameter BODY = 2'b00;
    parameter HEAD = 2'b01;
    parameter TAIL = 2'b10;

    // Testbench signals
    reg clk = 1'b0;
    reg rst;
    reg [63:0] data_header, data_body, data_tail;
    reg [NUM_NOC_ROUTERS-1:0] noc_mask;
    reg [NUM_NOC_ROUTERS-1:0] noc_mask1;
    reg [NUM_NOC_ROUTERS-1:0] noc_mask2;
    integer i;

    // Inputs to DUT
    reg [FLIT_WIDTH-1:0] flit_in_0, flit_in_1, flit_in_2, flit_in_3, flit_in_4;
    reg [NUM_PORTS-1:0] in_valid;
    reg [NUM_PORTS-1:0] out_ready;
    reg [(36*NUM_PORTS)-1:0] NoPRouteLUT_flat;
    reg [(NUM_NOC_ROUTERS*NUM_PORTS)-1:0] NoCRouteLUT_flat;
    reg [5:0] nop_id;
    
    reg pkt1_ok, pkt2_ok;
    reg [63:0] expected_tail_1 = 64'h1;
    reg [63:0] expected_tail_2 = 64'h2;

    // Outputs from DUT
    wire [FLIT_WIDTH-1:0] flit_out_0, flit_out_1, flit_out_2, flit_out_3, flit_out_4;
    
    wire [NUM_PORTS-1:0] out_valid;
    wire [NUM_PORTS-1:0] in_ready;

    // DUT Instance
    top dut (
        .clk(clk), .rst(rst),
        .flit_in_0(flit_in_0), .flit_in_1(flit_in_1), .flit_in_2(flit_in_2), .flit_in_3(flit_in_3), .flit_in_4(flit_in_4),
        .in_valid(in_valid),
        .NoPRouteLUT_flat(NoPRouteLUT_flat),
        .NoCRouteLUT_flat(NoCRouteLUT_flat),
        .nop_id(nop_id),
        .flit_out_0(flit_out_0), .flit_out_1(flit_out_1), .flit_out_2(flit_out_2), .flit_out_3(flit_out_3), .flit_out_4(flit_out_4),
        .out_valid(out_valid),
        .out_ready(5'b11111),
        .in_ready(in_ready)
    );

    // Clock generation
    always #(CLK_PERIOD / 2) clk = ~clk;

    // Main stimulus block
    initial begin

        // ===================================================================
        // Test 1: Unicast Packet
        // ===================================================================
        $display("\n[TEST 1] Unicast (only one packet)");
        initialize_sim(0);
        hardcode_lut_for_router7_user_spec();
        apply_reset();
        
        @(posedge clk);
        @(posedge clk);
        @(posedge clk);
        @(posedge clk);
        @(posedge clk);
        @(posedge clk);
        @(posedge clk);
        
        
        data_header = {7'b0, 1'b0, 45'b0, 6'b0, 5'd1}; // Unicast, Dest NoP=0, Dest NoC=1
        data_body   = 64'hAAAAAAAAAAAAAAAA;
        data_tail   = 64'h0;
        $display("Time: %0t - Sending Unicast Packet to Dest 1 (expect WEST/Port 1).", $time);

         #1 in_valid = 5'b00010;
         flit_in_1 = {HEAD, data_header};
        @(posedge clk);
         #1 flit_in_1 = {BODY, data_body};
        @(posedge clk);
         #1 flit_in_1 = {TAIL, data_tail};
        @(posedge clk);
         #1 in_valid = 5'b0;
        flit_in_1 = 0;
        wait_for_cycles(5);

        // ===================================================================
        // Test 2: Multicast Packet
        // ===================================================================
        $display("\n[TEST 2] Multicast Test (Only one packet)");
        initialize_sim(0);
        hardcode_lut_for_router7_user_spec();
        apply_reset();

        noc_mask = (1 << 1) | (1 << 19);
        data_header = {7'b0, 1'b1, 36'd1, noc_mask}; // Multicast, NoP mask=0, NoC mask for 1 & 19
        data_body = 64'hBBBBBBBBBBBBBBBB;
        data_tail = 64'h0;
        $display("Time: %0t - Sending Multicast Packet to Dests 1 & 19 (expect EAST/Port 0 and WEST/Port 1).", $time);
    
        #1 in_valid = 5'b00010;
        flit_in_1 = {HEAD, data_header};
        @(posedge clk);
        #1 flit_in_1 = {BODY, data_body};
        @(posedge clk);
        #1 flit_in_1 = {TAIL, data_tail};
        @(posedge clk);
        #1 in_valid = 5'b0;
        flit_in_1 = 0;
        wait_for_cycles(5);

        // ===================================================================
        // Test 3: Concurrent Unicast & Unicast Injection (Diff Src & Diff Dest)
        // ===================================================================
        $display("\n[TEST 3] Multiple Unicast - Diff Src & Diff Dest");
        initialize_sim(0);
        hardcode_lut_for_router7_user_spec();
        apply_reset();
        // during the parallel injection process.
        fork
            begin : thread1_injector // [FIX] Named the begin block
                reg [63:0] ucast_header_1, ucast_body_1, ucast_tail_1;
                $display("Time: %0t - [Thread 1] Sending Unicast Packet to Dest 17 (expect SOUTH/Port 3).", $time);
                ucast_header_1 = {7'b0, 1'b0, 45'b0, 6'b0, 5'd17}; // Unicast to Dest 17
                ucast_body_1   = 64'hCCCCCCCCCCCCCCCC;
                ucast_tail_1   = 64'h1; // Use unique tail data for verification
                
                @(posedge clk); // Stagger injection slightly to avoid race conditions at time 0
                #1 in_valid = 5'b00110; // Activate ports 1 and 2
                flit_in_1 = {HEAD, ucast_header_1};
                @(posedge clk);
                #1 flit_in_1 = {BODY, ucast_body_1};
                @(posedge clk);
                #1 flit_in_1 = {TAIL, ucast_tail_1};
                @(posedge clk);
                #1 flit_in_1 = 0;
            end

            // --- Thread 2: Inject Unicast Packet into Port 2 ---
            begin : thread2_injector
                reg [63:0] ucast_header_2, ucast_body_2, ucast_tail_2;
                $display("Time: %0t - [Thread 2] Sending Unicast Packet to Dest 1 (expect WEST/Port 1).", $time);
                ucast_header_2 = {7'b0, 1'b0, 45'b0, 6'b0, 5'd1}; // Unicast to Dest 1
                ucast_body_2   = 64'hDDDDDDDDDDDDDDDD;
                ucast_tail_2   = 64'h2; // Use unique tail data for verification

                @(posedge clk); // Stagger injection slightly
                #1 flit_in_2 = {HEAD, ucast_header_2};
                @(posedge clk);
                #1 flit_in_2 = {BODY, ucast_body_2};
                @(posedge clk);
                #1 flit_in_2 = {TAIL, ucast_tail_2};
                @(posedge clk);
                #1 flit_in_2 = 0;
            end
        join 
        
        #1 in_valid = 5'b0;     
        // Wait for both packets to be processed and exit the router
        wait_for_cycles(15);

        // ===================================================================
        // Test 4: Concurrent Unicast & Unicast Injection (Diff Src & Same Dest)
        // ===================================================================
        $display("\n[TEST 4] Multiple Unicast - Diff Src & Same Dest");
        initialize_sim(0);
        hardcode_lut_for_router7_user_spec();
        apply_reset();
        fork
            // --- Thread 1: Inject Unicast Packet from Port 1 to Dest 3 (-> Out Port 0) ---
            begin : thread3_injector
                reg [63:0] ucast_header_3, ucast_body_3, ucast_tail_3;
                $display("Time: %0t - [Thread 1] Sending Unicast Packet to Dest 3 (competing for Port 0).", $time);
                               
                ucast_header_3 = {7'b0, 1'b0, 45'b0, 6'b0, 5'd3}; // Unicast to Dest 3
                ucast_body_3   = 64'hCCCCCCCCCCCCCCCC;
                ucast_tail_3   = 64'h1; // Unique tail data

                @(posedge clk);
                #1 in_valid = 5'b00010;
                flit_in_1 = {HEAD, ucast_header_3};
                @(posedge clk);
                #1 flit_in_1 = {BODY, ucast_body_3};
                @(posedge clk);
                #1 flit_in_1 = {TAIL, ucast_tail_3};
                @(posedge clk);
                #1 flit_in_1 = 0;
                in_valid[1] = 1'b0;
            end

            // --- Thread 2: Inject Unicast Packet from Port 2 to Dest 19 (-> Out Port 0) ---
            begin : thread4_injector           
                reg [63:0] ucast_header_4, ucast_body_4, ucast_tail_4;
                #(CLK_PERIOD * 4);
                $display("Time: %0t - [Thread 2] Sending Unicast Packet to Dest 19 (competing for Port 0).", $time);
                ucast_header_4 = {7'b0, 1'b0, 45'b0, 6'b0, 5'd19}; // Unicast to Dest 19
                ucast_body_4   = 64'hDDDDDDDDDDDDDDDD;
                ucast_tail_4   = 64'h2; // Unique tail data

                @(posedge clk);
                #1 flit_in_2 = {HEAD, ucast_header_4};
                in_valid = 5'b00100;
                @(posedge clk);
                #1 flit_in_2 = {BODY, ucast_body_4};
                @(posedge clk);
                #1 flit_in_2 = {TAIL, ucast_tail_4};
                @(posedge clk);
                #1 flit_in_2 = 0;
                in_valid[2] = 1'b0;
            end
        join
        #1 in_valid = 5'b0;     // De-assert valid signals
        wait_for_cycles(5); // Wait for both packets to be processed sequentially
        // Wait for both packets to be processed sequentially.
        // This will take longer than non-contending tests.
                // ===================================================================
               // Test 5: Concurrent Unicast & Unicast Injection (Same Src & diff Dest)
               // ===================================================================
               $display("\n[TEST 5] Multiple Unicast - (Same Src & diff Dest)");
               initialize_sim(0);
               hardcode_lut_for_router7_user_spec();
               apply_reset();
       
               fork                  
                   begin : thread5_injector
                       reg [63:0] ucast_header_3, ucast_body_3, ucast_tail_3;
                       $display("Time: %0t - [Thread 1] Sending Unicast Packet to Dest 3 (competing for Port 0).", $time);
                       
                       ucast_header_3 = {7'b0, 1'b0, 45'b0, 6'b0, 5'd1}; // Unicast to Dest 3
                       ucast_body_3   = 64'hFFFFFFFFFF;
                       ucast_tail_3   = 64'h3; // Unique tail data
       
                       @(posedge clk);
                       #1 in_valid = 5'b00010;
                       #1 flit_in_1 = {HEAD, ucast_header_3};
                       @(posedge clk);
                       #1 flit_in_1 = {BODY, ucast_body_3};
                       @(posedge clk);
                       #1 flit_in_1 = {TAIL, ucast_tail_3};
                       @(posedge clk);
                   end
       
                   // --- Thread 2: Inject Unicast Packet from Port 2 to Dest 19 (-> Out Port 0) ---
                   begin : thread6_injector
                   
                       reg [63:0] ucast_header_4, ucast_body_4, ucast_tail_4;
                       #(CLK_PERIOD * 4);
                       $display("Time: %0t - [Thread 2] Sending Unicast Packet to Dest 19 (competing for Port 0).", $time);
                       
                       ucast_header_4 = {7'b0, 1'b0, 45'b0, 6'b0, 5'd19}; // Unicast to Dest 19
                       ucast_body_4   = 64'h111111;
                       ucast_tail_4   = 64'h4; // Unique tail data
       
                       @(posedge clk);
                       #1 in_valid = 5'b00010;
                       flit_in_1 = {HEAD, ucast_header_4};
                       @(posedge clk);
                       #1 flit_in_1 = {BODY, ucast_body_4};
                       @(posedge clk);
                       #1 flit_in_1 = {TAIL, ucast_tail_4};
                       @(posedge clk);
                       #1 flit_in_1 = 0;
                   end
               join
               #1 in_valid = 5'b0;     // De-assert valid signals
                wait_for_cycles(10); // Wait for both packets to be processed sequentially
                
              // ===================================================================
               // Test 5: Concurrent Unicast & Unicast Injection (Same Src & diff Dest)
               // ===================================================================
               $display("\n[TEST 6] Multiple Unicast (Same Src & same Dest)");
               initialize_sim(0);
               hardcode_lut_for_router7_user_spec();
               apply_reset();
       
               fork
                   begin : thread10_injector
                       reg [63:0] ucast_header_3, ucast_body_3, ucast_tail_3;
                       $display("Time: %0t - [Thread 1] Sending Unicast Packet to Dest 3 (competing for Port 0).", $time);
                                              
                       ucast_header_3 = {7'b0, 1'b0, 45'b0, 6'b0, 5'd1}; // Unicast to Dest 3
                       ucast_body_3   = 64'hABCDEF;
                       ucast_tail_3   = 64'h3; // Unique tail data
       
                       @(posedge clk);
                       #1 in_valid[1] = 1'b1;
                       flit_in_1 = {HEAD, ucast_header_3};
                       @(posedge clk);
                       #1 flit_in_1 = {BODY, ucast_body_3};
                       @(posedge clk);
                       #1 flit_in_1 = {TAIL, ucast_tail_3};
                       @(posedge clk);
                   end
                          
                   begin : thread11_injector
                   
                       reg [63:0] ucast_header_4, ucast_body_4, ucast_tail_4;
                       #(CLK_PERIOD * 3);
                       $display("Time: %0t - [Thread 2] Sending Unicast Packet to Dest 19 (competing for Port 0).", $time);
                       #1 in_valid[1] = 1'b1;
                       ucast_header_4 = {7'b0, 1'b0, 45'b0, 6'b0, 5'd6}; 
                       ucast_body_4   = 64'h321321;
                       ucast_tail_4   = 64'h4; 
       
                       @(posedge clk);
                       #1 flit_in_1 = {HEAD, ucast_header_4};
                       @(posedge clk);
                       #1 flit_in_1 = {BODY, ucast_body_4};
                       @(posedge clk);
                       #1 flit_in_1 = {TAIL, ucast_tail_4};
                       @(posedge clk);
                   end
               join
               #1 flit_in_1 = 0;
               #1 in_valid = 5'b0;     // De-assert valid signals
                wait_for_cycles(10); // Wait for both packets to be processed sequentially
 
               // ===================================================================
               // [TEST 7] Multiple Unicast - Diff src & Same dest
               // ===================================================================
               $display("\n[TEST 7] Multiple Unicast - Diff src & Same dest");               
               initialize_sim(0);
               hardcode_lut_for_router7_user_spec();
               apply_reset();
               
               @(posedge clk);
               
               #1 in_valid = 5'b00110; // Port 1 and Port 2 valid
               flit_in_1 = {HEAD, {7'b0, 1'b0, 45'b0, 6'b0, 5'd3}};     // Port 1 to Dest 3
               flit_in_2 = {HEAD, {7'b0, 1'b0, 45'b0, 6'b0, 5'd19}};    // Port 2 to Dest 19
               @(posedge clk);
               #1 flit_in_1 = {BODY, 64'hABABABABABABABAB};              
               @(posedge clk);
               #1 flit_in_1 = {TAIL, 64'h1111}; //      tail             
               @(posedge clk);
               #1 flit_in_1 = 0;
               in_valid = 5'b00100;
               @(posedge clk);              
               #1 flit_in_2 = {BODY, 64'hCDCDCDCDCDCDCDCD};
               @(posedge clk);
               #1 flit_in_2 = {TAIL, 64'h2222};
               @(posedge clk);
               #1 in_valid = 5'b00000;
               flit_in_2 = 0;
               
               wait_for_cycles(10);
               
               // ===================================================================
               // Test 8: Uni & Multi - Diff src & Same dest
               // ===================================================================
               $display("\n[TEST 8] Uni & Multi - Diff src & Same dest"); 
               initialize_sim(0);
               hardcode_lut_for_router7_user_spec();
               apply_reset();
               noc_mask = (1 << 2) | (1 << 19);
                             
               @(posedge clk);   
               #1 in_valid = 5'b00110; // Port 1 and Port 2 valid
               flit_in_1 = {HEAD, {7'b0, 1'b0, 45'b0, 6'b0, 5'd3}};     // Port 1 to Dest 3
               flit_in_2 = {HEAD, {7'b0, 1'b1, 36'd1, noc_mask}};    // Port 2 to Dest 19
               @(posedge clk);
               #1 flit_in_2 = {BODY, 64'hABABABABABABABAB};              
               @(posedge clk);
               #1 flit_in_2 = {TAIL, 64'h1111}; //      tail             
               @(posedge clk);
               #1 flit_in_2 = 0;
               in_valid = 5'b00010;
               @(posedge clk);              
               #1 flit_in_1 = {BODY, 64'hCDCDCDCDCDCDCDCD};
               @(posedge clk);
               #1 flit_in_1 = {TAIL, 64'h2222};
               @(posedge clk);
               #1 in_valid = 5'b00000;
               flit_in_1 = 0;  

               wait_for_cycles(15); 
               // ===================================================================
               // Test 9: Multi & Multi - Diff src & Same dest
               // ===================================================================
               $display("\n[TEST 9] Multi & Multi - Diff src & Same dest"); 
               
               initialize_sim(0);
               hardcode_lut_for_router7_user_spec();
               apply_reset();
               noc_mask1 = (1 << 1) | (1 << 19);
               noc_mask2 = (1 << 2) | (1 << 18);              
               @(posedge clk);   
               #1 in_valid = 5'b00110; // Port 1 and Port 2 valid
               flit_in_1 = {HEAD, {7'b0, 1'b1, 36'd1, noc_mask1}};     // Port 1 to Dest 3
               flit_in_2 = {HEAD, {7'b0, 1'b1, 36'd1, noc_mask2}};    // Port 2 to Dest 19
               @(posedge clk);
               #1 flit_in_1 = {BODY, 64'hABABABABABABABAB};              
               @(posedge clk);
               #1 flit_in_1 = {TAIL, 64'h1111}; //      tail             
               @(posedge clk);
               #1 flit_in_1 = 0;
               in_valid = 5'b00100;
               @(posedge clk);              
               #1 flit_in_2 = {BODY, 64'hCDCDCDCDCDCDCDCD};
               @(posedge clk);
               #1 flit_in_2 = {TAIL, 64'h2222};
               @(posedge clk);
               #1 in_valid = 5'b00000;
               flit_in_2 = 0;  

               wait_for_cycles(15);                
        $display("\nAll tests finished.");
        $finish; 
    end

    // Task to hardcode the LUT for Router 7
    task hardcode_lut_for_router7_user_spec;
    begin
        NoCRouteLUT_flat[4:0]   = 5'b00010; // Dest 0
        NoCRouteLUT_flat[9:5]   = 5'b00010; // Dest 1
        NoCRouteLUT_flat[14:10] = 5'b00100; // Dest 2
        NoCRouteLUT_flat[19:15] = 5'b00001; // Dest 3
        NoCRouteLUT_flat[24:20] = 5'b00001; // Dest 4
        NoCRouteLUT_flat[29:25] = 5'b00010; // Dest 5
        NoCRouteLUT_flat[34:30] = 5'b00010; // Dest 6
        NoCRouteLUT_flat[39:35] = 5'b10000; // Dest 7 (Local)
        NoCRouteLUT_flat[44:40] = 5'b00001; // Dest 8
        NoCRouteLUT_flat[49:45] = 5'b00001; // Dest 9
        NoCRouteLUT_flat[54:50] = 5'b00010; // Dest 10
        NoCRouteLUT_flat[59:55] = 5'b00010; // Dest 11
        NoCRouteLUT_flat[64:60] = 5'b01000; // Dest 12
        NoCRouteLUT_flat[69:65] = 5'b00001; // Dest 13
        NoCRouteLUT_flat[74:70] = 5'b00001; // Dest 14
        NoCRouteLUT_flat[79:75] = 5'b00010; // Dest 15
        NoCRouteLUT_flat[84:80] = 5'b00010; // Dest 16
        NoCRouteLUT_flat[89:85] = 5'b01000; // Dest 17
        NoCRouteLUT_flat[94:90] = 5'b00001; // Dest 18
        NoCRouteLUT_flat[99:95] = 5'b00001; // Dest 19
    end
    endtask 

    // --- Helper Tasks ---
    task initialize_sim;
        input [5:0] router_id;
    begin
        nop_id = router_id;
        in_valid = 5'b0;
        flit_in_0 = 0; flit_in_1 = 0; flit_in_2 = 0; flit_in_3 = 0; flit_in_4 = 0;
        NoPRouteLUT_flat = 0; // NoP is disabled
        NoCRouteLUT_flat = 0;
    end
    endtask

    task apply_reset;
    begin
        rst = 1'b0;
        @(posedge clk);
        @(posedge clk);
        rst = 1'b1;
        repeat(2) @(posedge clk);
        rst = 1'b0;
        $display("Time: %0t - Reset released.", $time);
        @(posedge clk);
    end
    endtask

    task send_flit; // Kept for potential single-flit debug usage.
        input [2:0] port;
        input [FLIT_WIDTH-1:0] flit;
    begin
        in_valid = (1 << port);
        case(port)
            0: flit_in_0 = flit;
            1: flit_in_1 = flit;
            2: flit_in_2 = flit;
            3: flit_in_3 = flit;
            4: flit_in_4 = flit;
        endcase
        @(posedge clk);
    end
    endtask

    task wait_for_cycles;
        input integer cycles;
    begin
        repeat(cycles) @(posedge clk);
    end
    endtask

    // Monitor for debugging
    initial begin
        $monitor("Time: %0t | InV: %b | Out0(E):%h Out1(W):%h Out2(N):%h Out3(S):%h Out4(L):%h",
                 $time, in_valid, flit_out_0, flit_out_1, flit_out_2, flit_out_3, flit_out_4);
    end

endmodule