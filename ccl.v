module ccl (
    input clk,
    input rst,
    input en,

    output reg        Img_cen,
    output reg [15:0] Img_addr,
    input      [31:0] Img_Q,

    output reg        Ans_wen,
    output reg [15:0] Ans_addr,
    output reg [31:0] Ans_D,
    input      [31:0] Ans_Q,
    output reg        Ans_cen,

    output done
);
// put your design here


endmodule