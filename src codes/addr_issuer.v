
module addr_issuer #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32,
    parameter ID_WIDTH   = 4,
    parameter ID_VALUE   = 4'b0000
)(
    input  wire                    clk,
    input  wire                    rst_n,

    input  wire                    fifo_empty,      // empty || stall || hazard
    input  wire [ADDR_WIDTH-1:0]   cmd_addr,
    input  wire [7:0]              cmd_axi_len,
    output wire                    fifo_pop,
    input  wire [1:0]              cmd_burst,

    output wire [ID_WIDTH-1:0]     AXID,
    output wire                    AXVALID,
    input  wire                    AXREADY,
    output wire [ADDR_WIDTH-1:0]   AXADDR,
    output wire [7:0]              AXLEN,
    output wire [2:0]              AXSIZE,
    output wire [1:0]              AXBURST,
    output wire [3:0]              AXCACHE,
    output wire [2:0]              AXPROT
);
    assign AXSIZE  = $clog2(DATA_WIDTH / 8);
    assign AXID    = ID_VALUE;
    assign AXBURST = cmd_burst;
    assign AXCACHE = 4'b0011;
    assign AXPROT  = 3'b000;

    assign AXADDR  = cmd_addr;
    assign AXLEN   = cmd_axi_len;

    reg ax_pending;                              // VALID was shown and not yet accepted
    assign AXVALID = ax_pending | ~fifo_empty;

    wire ax_handshake = AXVALID & AXREADY;
    assign fifo_pop = ax_handshake;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) ax_pending <= 1'b0;
        else        ax_pending <= AXVALID & ~AXREADY;
    end
endmodule
