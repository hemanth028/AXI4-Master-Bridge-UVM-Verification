//modified
class m_axi_sbd extends uvm_scoreboard;
    `uvm_component_utils(m_axi_sbd)
    `NEW_COMP

    virtual m_axi_intf vif;

    // Expected write information
    bit [31:0] aw_addr_q[$];
    int aw_len_q[$];
    bit [`DATA_WIDTH-1:0] wdata_q[$];

    // Expected read information
    bit [31:0] ar_addr_q[$];
    int ar_len_q[$];
    bit [`DATA_WIDTH-1:0] rdata_q[$];

    int beat_no = 0;

    bit exp_wr_err = 0;
    bit exp_rd_err = 0;

    int checks = 0;
    int errors = 0;

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db#(virtual m_axi_intf)::get(this, "", "VIF", vif))
            `uvm_fatal("SBD", "Failed to get VIF")
    endfunction


    // Record a successful comparison
    function void good();
        checks++;
        m_axi_common::match++;
    endfunction


    // Record a failed comparison
    function void bad(string msg);
        errors++;
        m_axi_common::mismatch++;
        `uvm_error("SBD", msg)
    endfunction


    task run_phase(uvm_phase phase);

        wait(vif.ARESET_n == 1'b1);

        forever begin
            @(vif.mon_cb);

            get_command();
            get_write_data();

            check_aw();
            check_w();
            check_ar();

            get_r_data();
            check_b();

            check_user_rx();
            check_errors();
        end

    endtask


    // Store expected address and burst length
    function void get_command();

        int bytes_per_beat;
        int remaining;
        int burst_bytes;
        int burst_len;
        bit [31:0] addr;

        bytes_per_beat = `DATA_WIDTH / 8;

        if (vif.mon_cb.user_cmd_valid &&
            vif.mon_cb.user_cmd_ready) begin

            addr = vif.mon_cb.user_start_addr;
            remaining = vif.mon_cb.user_total_bytes;

            while (remaining > 0) begin

                // Limit burst to 256 beats
                burst_bytes = remaining;

                if (burst_bytes > 256 * bytes_per_beat)
                    burst_bytes = 256 * bytes_per_beat;

                // Do not cross 4KB boundary
                if (burst_bytes > (4096 - addr[11:0]))
                    burst_bytes = 4096 - addr[11:0];

                burst_len = (burst_bytes + bytes_per_beat - 1)
                            / bytes_per_beat - 1;

                if (vif.mon_cb.user_rnw) begin
                    ar_addr_q.push_back(addr);
                    ar_len_q.push_back(burst_len);
                end
                else begin
                    aw_addr_q.push_back(addr);
                    aw_len_q.push_back(burst_len);
                end

                remaining = remaining - burst_bytes;

                if (vif.mon_cb.user_burst != 2'b00)
                    addr = addr + burst_bytes;

                else
                    break;

            end
        end

    endfunction


    // Store user write data
    function void get_write_data();

        if (vif.mon_cb.user_tx_valid &&
            vif.mon_cb.user_tx_ready) begin

            wdata_q.push_back(vif.mon_cb.user_tx_data);

        end

    endfunction


    // Check write address channel
    function void check_aw();

        if (vif.mon_cb.m_axi_awvalid &&
            vif.mon_cb.m_axi_awready) begin

            if (aw_addr_q.size() == 0) begin
                bad("Unexpected AW transaction");
            end
            else begin

                if (vif.mon_cb.m_axi_awaddr !== aw_addr_q.pop_front())
                    bad("AWADDR mismatch");
                else
                    good();

                if (vif.mon_cb.m_axi_awlen !== aw_len_q.pop_front())
                    bad("AWLEN mismatch");
                else
                    good();

            end

        end

    endfunction


    // Check write data and WLAST
    function void check_w();

        bit expected_last;

        if (vif.mon_cb.m_axi_wvalid &&
            vif.mon_cb.m_axi_wready) begin

            if (wdata_q.size() == 0) begin
                bad("Unexpected write data");
            end
            else begin

                if (vif.mon_cb.m_axi_wdata !== wdata_q.pop_front())
                    bad("WDATA mismatch");
                else
                    good();

            end

            // Check last beat of burst
            if (beat_no == aw_len_q[0])
                expected_last = 1;
            else
                expected_last = 0;

            if (vif.mon_cb.m_axi_wlast !== expected_last)
                bad("WLAST mismatch");
            else
                good();

            if (expected_last)
                beat_no = 0;
            else
                beat_no++;

        end

    endfunction


    // Check read address channel
    function void check_ar();

        if (vif.mon_cb.m_axi_arvalid &&
            vif.mon_cb.m_axi_arready) begin

            if (ar_addr_q.size() == 0) begin
                bad("Unexpected AR transaction");
            end
            else begin

                if (vif.mon_cb.m_axi_araddr !== ar_addr_q.pop_front())
                    bad("ARADDR mismatch");
                else
                    good();

                if (vif.mon_cb.m_axi_arlen !== ar_len_q.pop_front())
                    bad("ARLEN mismatch");
                else
                    good();

            end

        end

    endfunction


    // Capture data received from AXI R channel
    function void get_r_data();

        if (vif.mon_cb.m_axi_rvalid &&
            vif.mon_cb.m_axi_rready) begin

            if (vif.mon_cb.m_axi_rresp != 2'b00)
                exp_rd_err = 1;

            else
                rdata_q.push_back(vif.mon_cb.m_axi_rdata);

        end

    endfunction


    // Check AXI write response
    function void check_b();

        if (vif.mon_cb.m_axi_bvalid &&
            vif.mon_cb.m_axi_bready) begin

            if (vif.mon_cb.m_axi_bresp != 2'b00)
                exp_wr_err = 1;

        end

    endfunction


    // Compare AXI read data with user read data
    function void check_user_rx();

        if (vif.mon_cb.user_rx_valid &&
            vif.mon_cb.user_rx_ready) begin

            if (rdata_q.size() == 0) begin
                bad("Unexpected user read data");
            end
            else begin

                if (vif.mon_cb.user_rx_data !== rdata_q.pop_front())
                    bad("Read data mismatch");
                else
                    good();

            end

        end

    endfunction


    // Check error outputs
    function void check_errors();

        if (vif.mon_cb.write_error !== exp_wr_err)
            bad("Write error mismatch");

        if (vif.mon_cb.read_error !== exp_rd_err)
            bad("Read error mismatch");

    endfunction


    // Check pending transactions at the end
    function void check_phase(uvm_phase phase);

        super.check_phase(phase);

        if (aw_addr_q.size() != 0)
            bad("Write address transactions are pending");

        if (ar_addr_q.size() != 0)
            bad("Read address transactions are pending");

        if (wdata_q.size() != 0)
            bad("Write data transactions are pending");

        if (rdata_q.size() != 0)
            bad("Read data transactions are pending");

    endfunction


    function void report_phase(uvm_phase phase);

        super.report_phase(phase);

        `uvm_info("SBD",
            $sformatf("Total checks = %0d, Errors = %0d",
            checks, errors), UVM_NONE)

    endfunction

endclass
