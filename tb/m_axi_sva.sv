module m_axi_sva #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32,
    parameter ID_WIDTH   = 4
)(
    input wire                  clk,
    input wire                  rst_n,

    input wire                  m_axi_awvalid,
    input wire                  m_axi_awready,
    input wire [ADDR_WIDTH-1:0] m_axi_awaddr,
    input wire [7:0]            m_axi_awlen,
    input wire [2:0]            m_axi_awsize,
    input wire [1:0]            m_axi_awburst,

    input wire                  m_axi_wvalid,
    input wire                  m_axi_wready,
    input wire [DATA_WIDTH-1:0] m_axi_wdata,
    input wire [(DATA_WIDTH/8)-1:0] m_axi_wstrb,
    input wire                  m_axi_wlast,

    input wire                  m_axi_arvalid,
    input wire                  m_axi_arready,
    input wire [ADDR_WIDTH-1:0] m_axi_araddr,
    input wire [7:0]            m_axi_arlen,
    input wire [2:0]            m_axi_arsize,
    input wire [1:0]            m_axi_arburst,

    input wire                  m_axi_bvalid,
    input wire                  m_axi_bready,
    input wire [1:0]            m_axi_bresp,

    input wire                  m_axi_rvalid,
    input wire                  m_axi_rready,
    input wire [DATA_WIDTH-1:0] m_axi_rdata,
    input wire [1:0]            m_axi_rresp,
    input wire                  m_axi_rlast,

    input wire                  raw_hazard,
    input wire                  aw_cmd_push,
    input wire                  aw_cmd_pop,
    input wire                  aw_cmd_full,
    input wire                  aw_cmd_empty
);
    default clocking def_clk @(posedge clk);
    endclocking
    default disable iff (!rst_n);

    //AW channel
    property aw_stability;
        (m_axi_awvalid && !m_axi_awready) |=>
            (m_axi_awvalid && $stable(m_axi_awaddr) && $stable(m_axi_awlen) &&
             $stable(m_axi_awsize) && $stable(m_axi_awburst));
    endproperty
    assert_aw_stability: assert property (aw_stability)
        else $error("SVA ERROR: AW signals not stable while AWVALID && !AWREADY");

    wire [ADDR_WIDTH-1:0] aw_end_addr = m_axi_awaddr + (m_axi_awlen << m_axi_awsize);
    property aw_4kb_crossing;
        m_axi_awvalid |-> (m_axi_awaddr[31:12] == aw_end_addr[31:12]);
    endproperty
    assert_aw_4kb_crossing: assert property (aw_4kb_crossing)
        else $error("SVA ERROR: AW burst crosses a 4KB boundary");

    //AR channel
    property ar_stability;
        (m_axi_arvalid && !m_axi_arready) |=>
            (m_axi_arvalid && $stable(m_axi_araddr) && $stable(m_axi_arlen) &&
             $stable(m_axi_arsize) && $stable(m_axi_arburst));
    endproperty
    assert_ar_stability: assert property (ar_stability)
        else $error("SVA ERROR: AR signals not stable while ARVALID && !ARREADY");

    wire [ADDR_WIDTH-1:0] ar_end_addr = m_axi_araddr + (m_axi_arlen << m_axi_arsize);
    property ar_4kb_crossing;
        m_axi_arvalid |-> (m_axi_araddr[31:12] == ar_end_addr[31:12]);
    endproperty
    assert_ar_4kb_crossing: assert property (ar_4kb_crossing)
        else $error("SVA ERROR: AR burst crosses a 4KB boundary");

    //W channel
    property p_wlast_assert;
        (m_axi_wvalid && m_axi_wready &&
         (dut.w_driver_inst.beat_counter == dut.w_driver_inst.cmd_axi_len)) |-> m_axi_wlast;
    endproperty
    assert_wlast: assert property (p_wlast_assert)
        else $error("SVA ERROR: WLAST missing on the last beat");

    property p_wlast_only_last;
        (m_axi_wvalid && m_axi_wlast) |->
            (dut.w_driver_inst.beat_counter == dut.w_driver_inst.cmd_axi_len);
    endproperty
    assert_wlast_only_last: assert property (p_wlast_only_last)
        else $error("SVA ERROR: WLAST asserted before the last beat");

    property p_wcount_reset;
        (m_axi_wvalid && m_axi_wready && m_axi_wlast) |=> (dut.w_driver_inst.beat_counter == 8'd0);
    endproperty
    assert_wcount_reset: assert property (p_wcount_reset)
        else $error("SVA ERROR: W beat counter not cleared after WLAST");

    property w_stability;
        (m_axi_wvalid && !m_axi_wready) |=>
            (m_axi_wvalid && $stable(m_axi_wdata) && $stable(m_axi_wstrb) && $stable(m_axi_wlast));
    endproperty
    assert_w_stability: assert property (w_stability)
        else $error("SVA ERROR: W signals not stable while WVALID && !WREADY");

    // B channel
    property b_stability;
        (m_axi_bvalid && !m_axi_bready) |=> (m_axi_bvalid && $stable(m_axi_bresp));
    endproperty
    assert_b_stability: assert property (b_stability)
        else $error("SVA ERROR: BVALID/BRESP changed before BREADY");
	
    // Design intent: master never back-pressures the B channel
    assert_bready_high: assert property (m_axi_bready)
        else $error("SVA ERROR: BREADY dropped (design expects it tied high)");

    //R channel
    property r_stability;
        (m_axi_rvalid && !m_axi_rready) |=>
            (m_axi_rvalid && $stable(m_axi_rdata) && $stable(m_axi_rresp) && $stable(m_axi_rlast));
    endproperty
    assert_r_stability: assert property (r_stability)
        else $error("SVA ERROR: R signals changed while RVALID && !RREADY");

    //RAW hazard
    property p_raw_hazard_stall;
        (raw_hazard && !$past(m_axi_arvalid && !m_axi_arready)) |-> !m_axi_arvalid;
    endproperty
    assert_raw_hazard_stall: assert property (p_raw_hazard_stall)
        else $error("SVA ERROR: new ARVALID presented during an active RAW hazard");

<<<<<<< HEAD
	property aw_4kb_crossing;
    	@(posedge clk) disable iff (!rst_n)
   		m_axi_awvalid |-> (m_axi_awaddr[31:12] == aw_end_addr[31:12]);
	endproperty
	
	assert_aw_4kb_crossing: assert property (aw_4kb_crossing)
		//$display("within the 4KB boundary......");
		else $error("SVA ERROR:4KB Boundary !!!!");
	
	property ar_stability;
    @(posedge clk) disable iff (!rst_n)
    	(m_axi_arvalid && !m_axi_arready) |=>(m_axi_arvalid && $stable(m_axi_araddr) && $stable(m_axi_arlen) && $stable(m_axi_arsize) && $stable(m_axi_arburst));
	endproperty
	assert_ar_stability: assert property (ar_stability)
   		 else $error("SVA ERROR: AR address or control signals changed prematurely!");
	 
	property p_wcount_reset;
        (m_axi_wvalid && m_axi_wready && m_axi_wlast) |=> (dut.w_driver_inst.beat_counter == 8'd0);
    endproperty
    assert_wcount_reset: assert property (p_wcount_reset)
        else $error("SVA ERROR: W beat counter not cleared after WLAST");
		
	property w_stability;
        (m_axi_wvalid && !m_axi_wready) |=>
            (m_axi_wvalid && $stable(m_axi_wdata) && $stable(m_axi_wstrb) && $stable(m_axi_wlast));
    endproperty
    assert_w_stability: assert property (w_stability)
=======
    //AW command FIFO
    property p_aw_cmd_no_overflow;
        aw_cmd_full |-> !aw_cmd_push;
    endproperty
    assert_aw_cmd_no_overflow: assert property (p_aw_cmd_no_overflow)
        else $error("SVA ERROR: Write Command FIFO overflow (push while full)");
>>>>>>> 3a8f800 (Testing has been done with bug insertions and tb has been improvized with the assistance of ai)

    property p_aw_cmd_no_underflow;
        aw_cmd_empty |-> !aw_cmd_pop;
    endproperty
    assert_aw_cmd_no_underflow: assert property (p_aw_cmd_no_underflow)
        else $error("SVA ERROR: Write Command FIFO underflow (pop while empty)");

endmodule
