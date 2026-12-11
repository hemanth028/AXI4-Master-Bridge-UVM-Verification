
class m_axi_driver extends uvm_driver#(m_axi_tx);
	`uvm_component_utils(m_axi_driver)

	`NEW_COMP
	virtual m_axi_intf vif;

	// slave behaviour controls
	int aw_ready_pct = 100;
	int ar_ready_pct = 100;
	int w_ready_pct  = 100;
	int b_dly_min    = 2;
	int b_dly_max    = 2;
	int r_start_dly  = 2;
	int r_gap_max    = 0;
	int rx_ready_pct = 100;
	int okay_pct_b   = 100;
	int okay_pct_r   = 100;
	int back_to_back = 0;

	// slave burst tracking
	int rd_len_q[$];
	int wb_q[$];
	int b_pend = 0;
	int aw_cnt = 0;
	int b_cnt  = 0;
	int ar_cnt = 0;
	int rd_cnt = 0;
	int exp_wr = 0;
	int exp_rd = 0;

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);

		`uvm_info("DRIVER","build_phase of driver",UVM_HIGH)

		if(!uvm_config_db#(virtual m_axi_intf)::get(this,"","VIF",vif)) begin
			`uvm_fatal("DRIVER","failed getting vif")
		end
		else begin
			`uvm_info("DRIVER","successful retrieval of vif",UVM_HIGH)
		end
		void'(uvm_config_db#(int)::get(this,"","aw_ready_pct",aw_ready_pct));
		void'(uvm_config_db#(int)::get(this,"","ar_ready_pct",ar_ready_pct));
		void'(uvm_config_db#(int)::get(this,"","w_ready_pct",w_ready_pct));
		void'(uvm_config_db#(int)::get(this,"","b_dly_min",b_dly_min));
		void'(uvm_config_db#(int)::get(this,"","b_dly_max",b_dly_max));
		void'(uvm_config_db#(int)::get(this,"","r_start_dly",r_start_dly));
		void'(uvm_config_db#(int)::get(this,"","r_gap_max",r_gap_max));
		void'(uvm_config_db#(int)::get(this,"","rx_ready_pct",rx_ready_pct));
		void'(uvm_config_db#(int)::get(this,"","okay_pct_b",okay_pct_b));
		void'(uvm_config_db#(int)::get(this,"","okay_pct_r",okay_pct_r));
		void'(uvm_config_db#(int)::get(this,"","back_to_back",back_to_back));

		if(b_dly_max < b_dly_min)
			b_dly_max = b_dly_min;
	endfunction


	task run_phase(uvm_phase phase);

		vif.drv_cb.user_cmd_valid   <= 0;
		vif.drv_cb.user_tx_valid    <= 0;
		vif.drv_cb.user_rx_ready    <= 0;
		vif.drv_cb.user_start_addr  <= 0;
		vif.drv_cb.user_total_bytes <= 0;
		vif.drv_cb.user_rnw         <= 0;
		vif.drv_cb.user_burst       <= 0;
		vif.drv_cb.user_tx_data     <= 0;
		vif.drv_cb.user_tx_wstrb    <= 0;

<<<<<<< HEAD
       
        vif.drv_cb.m_axi_awready    <= 1'b0;
        vif.drv_cb.m_axi_wready     <= 1'b0;
        vif.drv_cb.m_axi_arready    <= 1'b0;
        vif.drv_cb.m_axi_bvalid     <= 1'b0;
        vif.drv_cb.m_axi_rvalid     <= 1'b0;
=======
		vif.drv_cb.m_axi_awready <= 0;
		vif.drv_cb.m_axi_wready  <= 0;
		vif.drv_cb.m_axi_arready <= 0;
		vif.drv_cb.m_axi_bvalid  <= 0;
		vif.drv_cb.m_axi_bid     <= 0;
		vif.drv_cb.m_axi_bresp   <= 0;
		vif.drv_cb.m_axi_rvalid  <= 0;
		vif.drv_cb.m_axi_rid     <= 0;
		vif.drv_cb.m_axi_rdata   <= 0;
		vif.drv_cb.m_axi_rresp   <= 0;
		vif.drv_cb.m_axi_rlast   <= 0;

		wait(vif.ARESET_n === 1'b1);
		@(vif.drv_cb);

		fork
			aw_channel();
			ar_channel();
			w_channel();
			b_channel();
			r_channel();
			rx_ready_gen();
		join_none
>>>>>>> 3a8f800 (Testing has been done with bug insertions and tb has been improvized with the assistance of ai)

		forever begin
			seq_item_port.get_next_item(req);
			drive_item(req);
			seq_item_port.item_done();
		end
	endtask

	task drive_item(m_axi_tx tx);
		bit [31:0] cur;
		int rem, to4k, bb, len;
		int tot_beats;

		tot_beats = 0;
		cur = tx.user_start_addr;
		rem = tx.user_total_bytes;

<<<<<<< HEAD
       // Command / Address Channel (AW/AR)

        begin : cmd_thread
=======
		// split transaction based on 4KB boundary and maximum burst size
		while(rem > 0) begin
			to4k = 4096 - cur[11:0];
			bb = rem;
>>>>>>> 3a8f800 (Testing has been done with bug insertions and tb has been improvized with the assistance of ai)

			if(to4k < bb) bb = to4k;
			if(bb > 1024) bb = 1024;

<<<<<<< HEAD
            vif.drv_cb.m_axi_awready <= 1'b1;
            vif.drv_cb.m_axi_arready <= 1'b1;
=======
			len = ((bb + (`DATA_WIDTH/8) - 1) / (`DATA_WIDTH/8)) - 1;
			tot_beats = tot_beats + len + 1;
>>>>>>> 3a8f800 (Testing has been done with bug insertions and tb has been improvized with the assistance of ai)

			if(tx.user_rnw) begin
				rd_len_q.push_back(len);
				exp_rd++;
			end
			else begin
				wb_q.push_back(len+1);
				exp_wr++;
			end

			rem = rem - bb;
			if(tx.user_burst != 2'b00)
				cur = cur + bb;
		end

		// send command to DUT
		vif.drv_cb.user_start_addr  <= tx.user_start_addr;
		vif.drv_cb.user_total_bytes <= tx.user_total_bytes;
		vif.drv_cb.user_rnw         <= tx.user_rnw;
		vif.drv_cb.user_burst       <= tx.user_burst;
		vif.drv_cb.user_cmd_valid   <= 1;

		@(vif.drv_cb);
		while(!vif.drv_cb.user_cmd_ready)
			@(vif.drv_cb);

		vif.drv_cb.user_cmd_valid <= 0;

		// send write data
		if(tx.user_rnw == 0) begin
			vif.drv_cb.user_tx_wstrb <= tx.user_tx_wstrb;

			for(int i = 0; i < tot_beats; i++) begin
				if(i < tx.user_tx_data.size())
					vif.drv_cb.user_tx_data <= tx.user_tx_data[i];
				else
					vif.drv_cb.user_tx_data <= $urandom;

				vif.drv_cb.user_tx_valid <= 1;
				@(vif.drv_cb);

				while(!vif.drv_cb.user_tx_ready)
					@(vif.drv_cb);
			end

			vif.drv_cb.user_tx_valid <= 0;
		end

		// wait for transaction completion
		if(back_to_back == 0)
			wait_idle(20000);
	endtask

	// generate random user RX ready
	task rx_ready_gen();
		forever begin
			if($urandom_range(99,0) < rx_ready_pct)
				vif.drv_cb.user_rx_ready <= 1;
			else
				vif.drv_cb.user_rx_ready <= 0;

			@(vif.drv_cb);
		end
	endtask

	//slave side

	// write address channel
	task aw_channel();
		bit rdy;
		forever begin
			rdy = ($urandom_range(99,0) < aw_ready_pct);
			vif.drv_cb.m_axi_awready <= rdy;

			@(vif.drv_cb);

			if(rdy && vif.drv_cb.m_axi_awvalid)
				aw_cnt++;
		end
	endtask

	// read address channel
	task ar_channel();
		bit rdy;

		forever begin
			rdy = ($urandom_range(99,0) < ar_ready_pct);
			vif.drv_cb.m_axi_arready <= rdy;

			@(vif.drv_cb);

			if(rdy && vif.drv_cb.m_axi_arvalid)
				ar_cnt++;
		end
	endtask

	// receive write data and count beats
	task w_channel();
		bit rdy;
		int got;

		got = 0;

		forever begin
			rdy = ($urandom_range(99,0) < w_ready_pct);
			vif.drv_cb.m_axi_wready <= rdy;

			@(vif.drv_cb);

			if(rdy && vif.drv_cb.m_axi_wvalid && wb_q.size() > 0) begin
				got++;

				if(got == wb_q[0]) begin
					got = 0;
					void'(wb_q.pop_front());
					b_pend++;
				end
			end
		end
	endtask


<<<<<<< HEAD
       
        // Data Channel (W/B or R)
        
        begin : data_thread
		            //---------------- WRITE DATA ----------------
            if (req.user_rnw == 1'b0) begin
=======
	// generate write response
	task b_channel();
		int r;
>>>>>>> 3a8f800 (Testing has been done with bug insertions and tb has been improvized with the assistance of ai)

		forever begin
			wait(b_pend > 0);
			b_pend--;

			repeat($urandom_range(b_dly_max,b_dly_min))
				@(vif.drv_cb);

			r = $urandom_range(99,0);

			vif.drv_cb.m_axi_bvalid <= 1;
			vif.drv_cb.m_axi_bid    <= vif.drv_cb.m_axi_awid;

			if(r < okay_pct_b)
				vif.drv_cb.m_axi_bresp <= 2'b00;
			else if(r % 2 == 0)
				vif.drv_cb.m_axi_bresp <= 2'b10;
			else
				vif.drv_cb.m_axi_bresp <= 2'b11;

			@(vif.drv_cb);
			while(!vif.drv_cb.m_axi_bready)
				@(vif.drv_cb);

			vif.drv_cb.m_axi_bvalid <= 0;
			b_cnt++;
		end
	endtask


	// read data channel
	task r_channel();
		int len, started, r;

		started = 0;

		forever begin
			wait(rd_len_q.size() > 0);
			wait(ar_cnt > started);

			len = rd_len_q.pop_front();
			started++;

			repeat(r_start_dly)
				@(vif.drv_cb);

			for(int b = 0; b <= len; b++) begin
				repeat($urandom_range(r_gap_max,0))
					@(vif.drv_cb);

				r = $urandom_range(99,0);

				vif.drv_cb.m_axi_rvalid <= 1;
				vif.drv_cb.m_axi_rid    <= vif.drv_cb.m_axi_arid;
				vif.drv_cb.m_axi_rdata  <= $urandom;

				if(r < okay_pct_r)
					vif.drv_cb.m_axi_rresp <= 2'b00;
				else if(r % 2 == 0)
					vif.drv_cb.m_axi_rresp <= 2'b10;
				else
					vif.drv_cb.m_axi_rresp <= 2'b11;

				if(b == len)
					vif.drv_cb.m_axi_rlast <= 1;
				else
					vif.drv_cb.m_axi_rlast <= 0;

				@(vif.drv_cb);
				while(!vif.drv_cb.m_axi_rready)
					@(vif.drv_cb);

				vif.drv_cb.m_axi_rvalid <= 0;
				vif.drv_cb.m_axi_rlast  <= 0;
			end

			rd_cnt++;
		end
	endtask

endclass

