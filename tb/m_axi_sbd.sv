class m_axi_sbd extends uvm_scoreboard;
	`uvm_component_utils(m_axi_sbd)

	`NEW_COMP
	virtual m_axi_intf vif;

	// what the dut is expected to do, filled when the user gives a command
	bit [31:0] aw_addr_q[$];	// address of every write burst
	int        aw_len_q[$];		// awlen of every write burst
	int        w_len_q[$];		// same lens, used to find the last beat of a write burst
	bit [31:0] ar_addr_q[$];	// address of every read burst
	int        ar_len_q[$];		// arlen of every read burst

	bit [`DATA_WIDTH-1:0] wdata_q[$];	// data given by the user for writes
	bit [`DATA_WIDTH-1:0] rdata_q[$];	// data that came on r channel, user should get the same

	int beat_no = 0;		// beat number inside the write burst
	bit exp_wr_err = 0;		// what write_error should be
	bit exp_rd_err = 0;		// what read_error should be
	bit wr_err_done = 0;		// so the flag error is printed only once
	bit rd_err_done = 0;

	int cmds = 0;
	int checks = 0;
	int violations = 0;

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		if(!uvm_config_db#(virtual m_axi_intf)::get(this,"","VIF",vif))begin
			`uvm_fatal("SBD","failed getting vif")
		end
	endfunction

	// every compare ends up in one of these two
	function void good();
		m_axi_common::match++;
		checks++;
	endfunction

	function void bad(string id,string msg);
		`uvm_error(id,msg)
		m_axi_common::mismatch++;
		violations++;
	endfunction

	// look at the bus on every clock
	task run_phase(uvm_phase phase);
		wait(vif.ARESET_n === 1'b1);
		forever begin
			@(vif.mon_cb);
			check_flags();		// first, the flags change one clock after the response
			get_command();
			get_write_data();
			check_aw();
			check_w();
			check_ar();
			get_r_data();
			check_b();
			check_user_rx();
		end
	endtask

	function void get_command();
		bit [31:0] cur;
		int rem, to4k, bb, len;
		if(vif.mon_cb.user_cmd_valid && vif.mon_cb.user_cmd_ready)begin
			cmds++;
			cur = vif.mon_cb.user_start_addr;
			rem = vif.mon_cb.user_total_bytes;
			while(rem > 0)begin
				to4k = 4096 - cur[11:0];
				bb = rem;
				if(to4k < bb) bb = to4k;	// stop at 4kb boundary
				if(bb > 1024) bb = 1024;	// max 256 beats
				len = ((bb + (`DATA_WIDTH/8) - 1) / (`DATA_WIDTH/8)) - 1;
				if(vif.mon_cb.user_rnw)begin
					ar_addr_q.push_back(cur);
					ar_len_q.push_back(len);
				end
				else begin
					aw_addr_q.push_back(cur);
					aw_len_q.push_back(len);
					w_len_q.push_back(len);
				end
				rem = rem - bb;
				if(vif.mon_cb.user_burst != 2'b00) cur = cur + bb;				end
		end
	endfunction

	// user gives one write data beat
	function void get_write_data();
		if(vif.mon_cb.user_tx_valid && vif.mon_cb.user_tx_ready)begin
			wdata_q.push_back(vif.mon_cb.user_tx_data);
		end
	endfunction

	// write address channel, compare with the expected burst
	// (!== is used so that x also gives an error)
	function void check_aw();
		bit [31:0] e_addr;
		int e_len;
		if(vif.mon_cb.m_axi_awvalid && vif.mon_cb.m_axi_awready)begin
			if(aw_addr_q.size() == 0)begin
				bad("SBD_AW","aw burst came but no write was expected");
			end
			else begin
				e_addr = aw_addr_q.pop_front();
				e_len  = aw_len_q.pop_front();
				if(vif.mon_cb.m_axi_awaddr !== e_addr)
					bad("SBD_AWADDR",$sformatf("awaddr expected %h got %h",e_addr,vif.mon_cb.m_axi_awaddr));
				else
					good();
				if(vif.mon_cb.m_axi_awlen !== e_len)
					bad("SBD_AWLEN",$sformatf("awlen expected %0d got %0d (addr %h)",e_len,vif.mon_cb.m_axi_awlen,e_addr));
				else
					good();
			end
		end
	endfunction

	function void check_w();
		bit [`DATA_WIDTH-1:0] e_data;
		bit last;
		if(vif.mon_cb.m_axi_wvalid && vif.mon_cb.m_axi_wready)begin
			if(wdata_q.size() == 0 || w_len_q.size() == 0)begin
				bad("SBD_W","w beat came but no data or burst was expected");
			end
			else begin
				e_data = wdata_q.pop_front();
				if(vif.mon_cb.m_axi_wdata !== e_data)
					bad("SBD_WDATA",$sformatf("wdata expected %h got %h",e_data,vif.mon_cb.m_axi_wdata));
				else
					good();
				if(beat_no == w_len_q[0]) last = 1'b1;
				else last = 1'b0;
				if(vif.mon_cb.m_axi_wlast !== last)
					bad("SBD_WLAST",$sformatf("wlast expected %b got %b (beat %0d)",last,vif.mon_cb.m_axi_wlast,beat_no));
				else
					good();
				if(last)begin
					beat_no = 0;
					void'(w_len_q.pop_front());
				end
				else
					beat_no++;
			end
		end
	endfunction

	function void check_ar();
		bit [31:0] e_addr;
		int e_len;
		if(vif.mon_cb.m_axi_arvalid && vif.mon_cb.m_axi_arready)begin
			if(ar_addr_q.size() == 0)begin
				bad("SBD_AR","ar burst came but no read was expected");
			end
			else begin
				e_addr = ar_addr_q.pop_front();
				e_len  = ar_len_q.pop_front();
				if(vif.mon_cb.m_axi_araddr !== e_addr)
					bad("SBD_ARADDR",$sformatf("araddr expected %h got %h",e_addr,vif.mon_cb.m_axi_araddr));
				else
					good();
				if(vif.mon_cb.m_axi_arlen !== e_len)
					bad("SBD_ARLEN",$sformatf("arlen expected %0d got %0d (addr %h)",e_len,vif.mon_cb.m_axi_arlen,e_addr));
				else
					good();
			end
		end
	endfunction

	function void get_r_data();
		if(vif.mon_cb.m_axi_rvalid && vif.mon_cb.m_axi_rready)begin
			if(vif.mon_cb.m_axi_rresp !== 2'b00)
				exp_rd_err = 1'b1;
			else
				rdata_q.push_back(vif.mon_cb.m_axi_rdata);
		end
	endfunction

	function void check_b();
		if(vif.mon_cb.m_axi_bvalid && vif.mon_cb.m_axi_bready)begin
			if(vif.mon_cb.m_axi_bresp !== 2'b00)
				exp_wr_err = 1'b1;
		end
	endfunction

	function void check_user_rx();
		bit [`DATA_WIDTH-1:0] e_data;
		if(vif.mon_cb.user_rx_valid && vif.mon_cb.user_rx_ready)begin
			if(rdata_q.size() == 0)begin
				bad("SBD_RX","user got read data that never came on r channel");
			end
			else begin
				e_data = rdata_q.pop_front();
				if(vif.mon_cb.user_rx_data !== e_data)
					bad("SBD_RXDATA",$sformatf("user_rx_data expected %h got %h",e_data,vif.mon_cb.user_rx_data));
				else
					good();
			end
		end
	endfunction

	function void check_flags();
		if(vif.mon_cb.write_error !== exp_wr_err && wr_err_done == 0)begin
			wr_err_done = 1;
			bad("SBD_WERR",$sformatf("write_error is %b but should be %b",vif.mon_cb.write_error,exp_wr_err));
		end
		if(vif.mon_cb.read_error !== exp_rd_err && rd_err_done == 0)begin
			rd_err_done = 1;
			bad("SBD_RERR",$sformatf("read_error is %b but should be %b",vif.mon_cb.read_error,exp_rd_err));
		end
	endfunction

	task drain(int timeout = 5000);
		int t;
		t = 0;
		while(!(aw_addr_q.size()==0 && w_len_q.size()==0 && ar_addr_q.size()==0 && wdata_q.size()==0 && rdata_q.size()==0) && t < timeout)begin
			@(vif.mon_cb);
			t++;
		end
		repeat(4) @(vif.mon_cb);
	endtask

	// anything still waiting at the end means the dut never did it
	function void check_phase(uvm_phase phase);
		super.check_phase(phase);
		if(aw_addr_q.size() != 0) bad("SBD_LEFT",$sformatf("%0d write bursts never came on aw",aw_addr_q.size()));
		if(ar_addr_q.size() != 0) bad("SBD_LEFT",$sformatf("%0d read bursts never came on ar",ar_addr_q.size()));
		if(w_len_q.size() != 0)   bad("SBD_LEFT",$sformatf("%0d write bursts not finished on w",w_len_q.size()));
		if(wdata_q.size() != 0)   bad("SBD_LEFT",$sformatf("%0d write data beats never came on w",wdata_q.size()));
		if(rdata_q.size() != 0)   bad("SBD_LEFT",$sformatf("%0d read data beats never reached the user",rdata_q.size()));
	endfunction

	function void report_phase(uvm_phase phase);
		super.report_phase(phase);
		`uvm_info("CHK_SUMMARY",$sformatf("checks=%0d violations=%0d cmds=%0d",checks,violations,cmds),UVM_NONE)
	endfunction

endclass
