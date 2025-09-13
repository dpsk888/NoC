module crossbar_traversal #(
    parameter NUM_PORTS = 5,
    parameter LOG_NUM_PORTS = $clog2(NUM_PORTS),     
    parameter MCAST_DEST_WIDTH = 16, 
    parameter FLIT_WIDTH = 66
)(
    input  [FLIT_WIDTH-1:0] flit_in_0,
    input  [FLIT_WIDTH-1:0] flit_in_1,
    input  [FLIT_WIDTH-1:0] flit_in_2,
    input  [FLIT_WIDTH-1:0] flit_in_3,
    input  [FLIT_WIDTH-1:0] flit_in_4,

    input                  is_push_0,
    input                  is_push_1,
    input                  is_push_2,
    input                  is_push_3,
    input                  is_push_4,

    input  [LOG_NUM_PORTS-1:0] select_id_0,
    input  [LOG_NUM_PORTS-1:0] select_id_1,
    input  [LOG_NUM_PORTS-1:0] select_id_2,
    input  [LOG_NUM_PORTS-1:0] select_id_3,
    input  [LOG_NUM_PORTS-1:0] select_id_4,

    input                  is_mcast_0,
    input                  is_mcast_1,
    input                  is_mcast_2,
    input                  is_mcast_3,
    input                  is_mcast_4,

    input                  is_local_mask_0,
    input                  is_local_mask_1,
    input                  is_local_mask_2,
    input                  is_local_mask_3,
    input                  is_local_mask_4,

    input  [MCAST_DEST_WIDTH-1:0] mcast_mask_local_0,
    input  [MCAST_DEST_WIDTH-1:0] mcast_mask_local_1,
    input  [MCAST_DEST_WIDTH-1:0] mcast_mask_local_2,
    input  [MCAST_DEST_WIDTH-1:0] mcast_mask_local_3,
    input  [MCAST_DEST_WIDTH-1:0] mcast_mask_local_4,

    input  [MCAST_DEST_WIDTH-1:0] mcast_mask_remote_0,
    input  [MCAST_DEST_WIDTH-1:0] mcast_mask_remote_1,
    input  [MCAST_DEST_WIDTH-1:0] mcast_mask_remote_2,
    input  [MCAST_DEST_WIDTH-1:0] mcast_mask_remote_3,
    input  [MCAST_DEST_WIDTH-1:0] mcast_mask_remote_4,

    output  [FLIT_WIDTH-1:0] flit_out_0,
    output  [FLIT_WIDTH-1:0] flit_out_1,
    output  [FLIT_WIDTH-1:0] flit_out_2,
    output  [FLIT_WIDTH-1:0] flit_out_3,
    output  [FLIT_WIDTH-1:0] flit_out_4
);

integer i, k;
reg [MCAST_DEST_WIDTH-1:0] route [0:4];
wire [1:0] flit_id [NUM_PORTS-1:0];
wire [0:0] is_header [NUM_PORTS-1:0];  // 1비트 header flag

// 내부 배열로 변환
wire [FLIT_WIDTH-1:0] flit_in     [0:NUM_PORTS-1];
wire                 is_push     [0:NUM_PORTS-1];
wire [LOG_NUM_PORTS-1:0] select_id [0:NUM_PORTS-1];
wire                 is_mcast    [0:NUM_PORTS-1];
wire [NUM_PORTS-1 : 0]                is_local_mask [0:NUM_PORTS-1];
wire [MCAST_DEST_WIDTH-1:0] mcast_mask_local [0:NUM_PORTS-1];
wire [MCAST_DEST_WIDTH-1:0] mcast_mask_remote [0:NUM_PORTS-1];
reg  [FLIT_WIDTH-1:0] flit_out   [0:NUM_PORTS-1];

assign flit_in[0] = flit_in_0; 
assign flit_in[1] = flit_in_1; 
assign flit_in[2] = flit_in_2;
assign flit_in[3] = flit_in_3; 
assign flit_in[4] = flit_in_4;

assign is_push[0] = is_push_0; 
assign is_push[1] = is_push_1; 
assign is_push[2] = is_push_2;
assign is_push[3] = is_push_3; 
assign is_push[4] = is_push_4;

assign select_id[0] = select_id_0; 
assign select_id[1] = select_id_1;
assign select_id[2] = select_id_2; 
assign select_id[3] = select_id_3;
assign select_id[4] = select_id_4;

assign is_mcast[0] = is_mcast_0; 
assign is_mcast[1] = is_mcast_1;
assign is_mcast[2] = is_mcast_2; 
assign is_mcast[3] = is_mcast_3;
assign is_mcast[4] = is_mcast_4;

assign is_local_mask[0] = is_local_mask_0;
assign is_local_mask[1] = is_local_mask_1;
assign is_local_mask[2] = is_local_mask_2;
assign is_local_mask[3] = is_local_mask_3;
assign is_local_mask[4] = is_local_mask_4;

assign mcast_mask_local[0] = mcast_mask_local_0; 
assign mcast_mask_local[1] = mcast_mask_local_1;
assign mcast_mask_local[2] = mcast_mask_local_2; 
assign mcast_mask_local[3] = mcast_mask_local_3;
assign mcast_mask_local[4] = mcast_mask_local_4;

assign mcast_mask_remote[0] = mcast_mask_remote_0; 
assign mcast_mask_remote[1] = mcast_mask_remote_1;
assign mcast_mask_remote[2] = mcast_mask_remote_2; 
assign mcast_mask_remote[3] = mcast_mask_remote_3;
assign mcast_mask_remote[4] = mcast_mask_remote_4;

assign    flit_out_0 = flit_out[0];
assign    flit_out_1 = flit_out[1];
assign    flit_out_2 = flit_out[2];
assign    flit_out_3 = flit_out[3];
assign    flit_out_4 = flit_out[4];

generate
genvar j;
        for (j = 0; j < NUM_PORTS; j = j + 1) begin : FLIT_ID_EXTRACT
      assign flit_id[j] = flit_in[j][65:64];            // data의 첫 2bit이 filt_id라고 가정
               assign is_header[j] = (flit_id[j] == 2'b1);  // Encoding: BODY: 0, HEAD:1, TAIL : 2, SNGL : 3 
     end
endgenerate

/*always@(*) begin
   for (i = 0; i < NUM_PORTS; i = i + 1) begin
            if(is_push[i]) begin   //  is_push[i] == 1 일 때
               route[i] = flit_in[select_id[i]][MCAST_DEST_WIDTH - 1 : 0]; 
               if((is_header[select_id[i]] == 1'b1) & (is_mcast[select_id[i]])) begin // 헤더면서, 멀티캐스트일 때
                     if(is_local_mask[select_id[i]][i]) begin     // 갈 수 있는 경로일 때
                           route[i] = route[i] & mcast_mask_local[i];
                     end
                     else begin                                      // 못가는 경로일 때
                           route[i] = route[i] & mcast_mask_remote[i];
                     end
               end
            end
   end
end

always@(*) begin
   for (i = 0; i < NUM_PORTS; i = i + 1) begin 
            if (is_push[i]) begin
               if(!is_mcast[i]) begin      // 유니캐스트일 때
                     flit_out[i] = flit_in[select_id[i]];  // filt_in의 값이 그대로 flit_out으로 나감
               end
               else if (is_header[select_id[i]] == 1'h1 & is_mcast[select_id[i]]) begin   // 헤더면서, 멀티캐스트일 때
                   flit_out[i][FLIT_WIDTH-1:MCAST_DEST_WIDTH] = flit_in[select_id[i]][FLIT_WIDTH-1:MCAST_DEST_WIDTH];  // 데이터 유실 있어서 경로 데이터의의 앞 데이터 넣어줌
                   flit_out[i][MCAST_DEST_WIDTH-1:0] = route[i];   // 경로를 filt_out에 넣어줌
               end
               else begin               // body나 tail이면서, 멀티캐스트일 때 flit_out 값 보존
                     flit_out[i] = flit_out[i];
               end
      end
            else begin         // is_push[i] == 0 일 때
               flit_out[i] = 'h0;
            end
      end
end*/
always@(*) begin
     // --- 해결책: route의 기본값을 먼저 할당하여 래치 방지 ---
    for (i = 0; i < NUM_PORTS; i = i + 1) begin
        route[i] = 'h0; // 혹은 다른 적절한 기본값
    end
    // --------------------------------------------------------

    for (i = 0; i < NUM_PORTS; i = i + 1) begin
        if(is_push[i]) begin //  is_push[i] == 1 일 때
            // 여기부터는 기존 코드와 동일합니다.
            route[i] = flit_in[select_id[i]][MCAST_DEST_WIDTH - 1 : 0];
            if((is_header[select_id[i]] == 1'b1) & (is_mcast[select_id[i]])) begin // 헤더면서, 멀티캐스트일 때
                if(is_local_mask[select_id[i]][i]) begin // 갈 수 있는 경로일 때
                    route[i] = route[i] & mcast_mask_local[i];
                end
                else begin // 못가는 경로일 때
                    route[i] = route[i] & mcast_mask_remote[i];
                end
            end
        end
    end
end
// 수정된 두 번째 always 블록
always@(*) begin
    // 기본값 할당 (래치 방지)
    for (k = 0; k < NUM_PORTS; k = k + 1) begin
        flit_out[k] = 'h0; // 혹은 is_push[i]가 0일 때의 값
    end
    
    for (i = 0; i < NUM_PORTS; i = i + 1) begin
        if (is_push[i]) begin
            if(!is_mcast[i]) begin
                flit_out[i] = flit_in[select_id[i]];
            end
            else if (is_header[select_id[i]] == 1'b1 && is_mcast[select_id[i]]) begin
                flit_out[i][FLIT_WIDTH-1:MCAST_DEST_WIDTH] = flit_in[select_id[i]][FLIT_WIDTH-1:MCAST_DEST_WIDTH];
                flit_out[i][MCAST_DEST_WIDTH-1:0] = route[i];
            end
            else begin // body나 tail이면서, 멀티캐스트일 때
                // body/tail은 헤더가 선택한 경로를 따라가야 하므로 flit_in을 그대로 전달
                flit_out[i] = flit_in[select_id[i]];
            end
        end
    end
end
endmodule
