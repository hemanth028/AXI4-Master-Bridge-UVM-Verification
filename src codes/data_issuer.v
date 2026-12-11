
module axi_w_issuer #(
    parameter DATA_WIDTH = 32
)(
    input  wire                      clk,
    input  wire                      rst_n,
    input  wire                      fifo_cmd_empty,
    input  wire [7:0]                cmd_axi_len,
    output wire                      fifo_cmd_pop,

    input  wire                      fifo_data_empty,
    input  wire [DATA_WIDTH-1:0]     tx_data,
    input  wire [(DATA_WIDTH/8)-1:0] tx_wstrb,
    input  wire [2:0]                cmd_offset,
    output wire                      fifo_data_pop,

    output wire                      WVALID,
    input  wire                      WREADY,
    output wire [DATA_WIDTH-1:0]     WDATA,
    output wire [(DATA_WIDTH/8)-1:0] WSTRB,
    output wire                      WLAST
);
    reg [7:0] beat_counter;

    assign WVALID = (!fifo_cmd_empty) && (!fifo_data_empty);
    wire w_handshake = WVALID && WREADY;

    assign WDATA = tx_data;

    wire [(DATA_WIDTH/8)-1:0] start_wstrb_mask = {(DATA_WIDTH/8){1'b1}} << cmd_offset;
    assign WSTRB = WVALID ? ((beat_counter == 8'd0) ? (tx_wstrb & start_wstrb_mask) : tx_wstrb)
                          : {(DATA_WIDTH/8){1'b0}};

   // assign WLAST = WVALID && (beat_counter == cmd_axi_len);
	`ifdef BUG_2
    	assign WLAST = WVALID && (beat_counter == (cmd_axi_len - 8'd1));
	`else
    	assign WLAST = WVALID && (beat_counter == cmd_axi_len);
	`endif
   // assign fifo_data_pop = w_handshake;
    `ifdef BUG_3
    	assign fifo_data_pop = WVALID;
	`else
    	assign fifo_data_pop = w_handshake;
	`endif
	 assign fifo_cmd_pop  = w_handshake && WLAST;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            beat_counter <= 8'd0;
        else if (w_handshake)
            beat_counter <= WLAST ? 8'd0 : (beat_counter + 1'b1);
    end
endmodule
