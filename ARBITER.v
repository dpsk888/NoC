`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2025/07/28 13:19:16
// Design Name: 
// Module Name: ARBITER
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
//////////////////////////////////////////////////////////////////////////////////
// ARBITER 모듈 (수정됨)
//////////////////////////////////////////////////////////////////////////////////
module ARBITER #(
    parameter SIZE = 5
) (
    input wire clk,
    input wire rst,
    input wire [SIZE-1:0] valid_in,
    output wire [SIZE-1:0] select_out
);
    // one-hot 포인터: 현재 가장 높은 우선순위를 가진 포트를 가리킴
    reg [SIZE-1:0] priority_ptr;

    // 우선순위 포인터 업데이트 로직
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            priority_ptr <= 1'b1; // 리셋 시, 0번 포트가 가장 높은 우선순위를 가짐
        end else if (|select_out) begin // 유효한 선택이 있었을 경우에만 업데이트
            // 현재 선택된 포트의 다음 포트로 우선순위를 넘김 (wrap-around 포함)
            priority_ptr <= (select_out == (1 << (SIZE-1))) ? 1'b1 : (select_out << 1);
        end
    end

    // 조합적인 중재 로직
    // 우선순위가 높은 그룹과 낮은 그룹으로 요청을 나눔
    wire [SIZE-1:0] priority_mask_lo = priority_ptr - 1;
    wire [SIZE-1:0] priority_mask_hi = ~priority_mask_lo;

    wire [SIZE-1:0] req_hi = valid_in & priority_mask_hi; // 우선순위가 높거나 같은 요청들
    wire [SIZE-1:0] req_lo = valid_in & priority_mask_lo; // 우선순위가 낮은 요청들 (wrap-around)

    // 높은 그룹에 요청이 있으면 그 그룹을, 없으면 낮은 그룹을 선택
    wire [SIZE-1:0] granted_group = |req_hi ? req_hi : req_lo;

    // 선택된 그룹 내에서 가장 우선순위가 높은(LSB) 요청 하나만 선택
    assign select_out = granted_group & (~granted_group + 1);

endmodule
