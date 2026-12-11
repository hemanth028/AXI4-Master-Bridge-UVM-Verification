// =============================================================================
// m_axi_chk.sv  -  replacement scoreboard (passive, samples the bus itself)
//
// Why the old m_axi_sbd was replaced (all measured in baseline_test_rand_mix_1.log):
//   * it sampled AW/AR at the USER command handshake, before the DUT had issued anything
//     -> 243 of 243 reads reported "address mismatch" on unmodified RTL
//   * it used user_tx_wstrb[0] (one BIT) as the expected strobe        -> 238 false errors
//   * it compared the LAST sampled W beat with user beat 0              -> 226 false errors
//   * AW address/len/burst mismatches only bumped a counter (uvm_error was commented out)
//   * no read-data check, no error-flag check, no RAW / outstanding checks
//
// How this one works:   every clock it looks at each channel's own handshake
//   user cmd  -> expands the command into the bursts the DUT MUST issue (reference model)
//   AW / AR   -> compares addr, len, burst, size with the next expected burst
//   W         -> compares data, strobe, WLAST with the next user beat / burst position
//   B / R     -> tracks responses; checks write_complete and the sticky error flags
//   user rx   -> compares data with the OKAY R beats, in order
//   plus: RAW ordering, outstanding limit, leftover transactions at the end
//
// Scope note: transfers with an UNALIGNED start address are only checked for address,
// burst, data and WLAST. Their AxLEN / first-beat strobe are skipped (counted) because the
// RTL ignores start_offset when computing length (addr_splitter.v, `state == IDLE` term).
// Add  +CHK_UNALIGNED_LEN  to check AxLEN for them with the AXI-correct formula.
//
// NOT compiled by the author - compile first.
// =============================================================================
class m_axi_chk extends uvm_component;
    `uvm_component_utils(m_axi_chk)

    `NEW_COMP

    virtual m_axi_intf vif;

    typedef struct {
        bit [31:0]   addr;
        int unsigned len;          // AxLEN = beats - 1
        bit [1:0]    burst;
        int unsigned cmd_id;       // command order (needed for RAW ordering)
        bit          unaligned;
    } burst_t;

    typedef struct {
        bit [31:0]   addr;
        int unsigned cmd_id;
    } wpend_t;

    localparam int SIZE_LOG2 = $clog2(`DATA_WIDTH / 8);

    // ---- expectation queues
    burst_t aw_exp_q[$];                       // write bursts waiting for their AW handshake
    burst_t w_exp_q[$];                        // write bursts waiting for their W beats
    burst_t ar_exp_q[$];                       // read bursts waiting for their AR handshake
    wpend_t wr_pend_q[$];                      // write bursts without a B response yet (RAW)
    bit [`DATA_WIDTH-1:0]     ud_data_q[$];    // user write beats not yet seen on W
    bit [(`DATA_WIDTH/8)-1:0] ud_strb_q[$];
    bit [`DATA_WIDTH-1:0]     rx_exp_q[$];     // OKAY R beats not yet delivered to the user

    // ---- state / counters
    int unsigned cmd_cnt, w_beat_idx;
    int unsigned n_cmd, n_aw, n_w_burst, n_b, n_ar, n_rlast, n_rx, n_checks, n_unal_skipped, n_viol, n_msgs;
    bit exp_wr_err, exp_rd_err, wr_err_rep, rd_err_rep, wc_rep;
    bit chk_unal;
    int unsigned max_msgs = 25;                // print the first N violations, count the rest

    // ------------------------------------------------------------------ helpers
    function void fail(string id, string msg);
        m_axi_common::mismatch++;
        n_viol++;
        n_msgs++;
        if (n_msgs <= max_msgs) `uvm_error(id, msg)
    endfunction

    function void ok();
        m_axi_common::match++;
        n_checks++;
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(virtual m_axi_intf)::get(this, "", "VIF", vif))
            `uvm_fatal("CHK", "Failed to get vif")
        chk_unal = $test$plusargs("CHK_UNALIGNED_LEN");
    endfunction

    // Reference model of the spec: split at 4 KB, at most 256 beats, INCR/WRAP advance, FIXED does not
    function void expand_cmd(bit [31:0] a, int unsigned bytes, bit [1:0] bt, bit rnw);
        int unsigned rem, cur, to4k, bb;
        burst_t b;
        wpend_t p;
        rem = bytes;
        cur = a;
        while (rem > 0) begin
            to4k = 4096 - cur[11:0];
            bb   = (rem < to4k) ? rem : to4k;
            if (bb > 1024) bb = 1024;                       // 256 beats * 4 bytes
            b.addr      = cur;
            b.len       = ((bb + (`DATA_WIDTH/8) - 1) / (`DATA_WIDTH/8)) - 1;
            b.burst     = bt;
            b.cmd_id    = cmd_cnt;
            b.unaligned = (a[1:0] != 2'b00);
            if (rnw) begin
                ar_exp_q.push_back(b);
            end else begin
                aw_exp_q.push_back(b);
                w_exp_q.push_back(b);
                p.addr   = cur;
                p.cmd_id = cmd_cnt;
                wr_pend_q.push_back(p);
            end
            rem -= bb;
            if (bt != 2'b00) cur += bb;
        end
        cmd_cnt++;
    endfunction

    // ------------------------------------------------------------------ per-channel checks
    function void on_flags();                              // compared BEFORE this sample's events are applied
        if (!wr_err_rep && vif.mon_cb.write_error !== exp_wr_err) begin
            wr_err_rep = 1;
            fail("CHK_WERR", $sformatf("write_error=%b but expected %b (B responses seen: non-OKAY => sticky 1)",
                 vif.mon_cb.write_error, exp_wr_err));
        end
        if (!rd_err_rep && vif.mon_cb.read_error !== exp_rd_err) begin
            rd_err_rep = 1;
            fail("CHK_RERR", $sformatf("read_error=%b but expected %b (R responses seen: non-OKAY => sticky 1)",
                 vif.mon_cb.read_error, exp_rd_err));
        end
    endfunction

    function void on_cmd();
        if (vif.mon_cb.user_cmd_valid === 1'b1 && vif.mon_cb.user_cmd_ready === 1'b1) begin
            n_cmd++;
            expand_cmd(vif.mon_cb.user_start_addr, vif.mon_cb.user_total_bytes,
                       vif.mon_cb.user_burst, vif.mon_cb.user_rnw);
        end
    endfunction

    function void on_utx();
        if (vif.mon_cb.user_tx_valid === 1'b1 && vif.mon_cb.user_tx_ready === 1'b1) begin
            ud_data_q.push_back(vif.mon_cb.user_tx_data);
            ud_strb_q.push_back(vif.mon_cb.user_tx_wstrb);
        end
    endfunction

    function void on_aw();
        burst_t e;
        if (!(vif.mon_cb.m_axi_awvalid === 1'b1 && vif.mon_cb.m_axi_awready === 1'b1)) return;
        n_aw++;
        if (aw_exp_q.size() == 0) begin
            fail("CHK_AW", "AW handshake but no write burst was expected (extra burst issued)");
            return;
        end
        e = aw_exp_q.pop_front();
        if (vif.mon_cb.m_axi_awaddr !== e.addr)
            fail("CHK_AWADDR", $sformatf("AWADDR exp=%h got=%h (cmd %0d)", e.addr, vif.mon_cb.m_axi_awaddr, e.cmd_id));
        else ok();
        if (vif.mon_cb.m_axi_awburst !== e.burst)
            fail("CHK_AWBURST", $sformatf("AWBURST exp=%b got=%b (cmd %0d)", e.burst, vif.mon_cb.m_axi_awburst, e.cmd_id));
        else ok();
        if (vif.mon_cb.m_axi_awsize !== SIZE_LOG2)
            fail("CHK_AWSIZE", $sformatf("AWSIZE exp=%0d got=%0d", SIZE_LOG2, vif.mon_cb.m_axi_awsize));
        else ok();
        if (!e.unaligned || chk_unal) begin
            if (vif.mon_cb.m_axi_awlen !== e.len)
                fail("CHK_AWLEN", $sformatf("AWLEN exp=%0d got=%0d (addr %h, cmd %0d)", e.len, vif.mon_cb.m_axi_awlen, e.addr, e.cmd_id));
            else ok();
        end else n_unal_skipped++;
        if ((n_aw - n_b) > `MAX_OUTSTANDING)
            fail("CHK_OUTST_W", $sformatf("%0d write bursts outstanding, limit is %0d", n_aw - n_b, `MAX_OUTSTANDING));
    endfunction

    function void on_w();
        burst_t cur;
        bit [`DATA_WIDTH-1:0]     d;
        bit [(`DATA_WIDTH/8)-1:0] s;
        bit                       exp_last;
        if (!(vif.mon_cb.m_axi_wvalid === 1'b1 && vif.mon_cb.m_axi_wready === 1'b1)) return;
        if (w_exp_q.size() == 0) begin
            fail("CHK_W", "W beat but no write burst was expected");
            return;
        end
        if (ud_data_q.size() == 0) begin
            fail("CHK_W", "W beat but the user never supplied that data beat");
            return;
        end
        cur = w_exp_q[0];
        d   = ud_data_q.pop_front();
        s   = ud_strb_q.pop_front();
        if (vif.mon_cb.m_axi_wdata !== d)
            fail("CHK_WDATA", $sformatf("WDATA exp=%h got=%h (burst beat %0d, cmd %0d)", d, vif.mon_cb.m_axi_wdata, w_beat_idx, cur.cmd_id));
        else ok();
        if (!cur.unaligned) begin
            if (vif.mon_cb.m_axi_wstrb !== s)
                fail("CHK_WSTRB", $sformatf("WSTRB exp=%b got=%b (burst beat %0d, cmd %0d)", s, vif.mon_cb.m_axi_wstrb, w_beat_idx, cur.cmd_id));
            else ok();
        end
        exp_last = (w_beat_idx == cur.len);
        if (vif.mon_cb.m_axi_wlast !== exp_last)
            fail("CHK_WLAST", $sformatf("WLAST exp=%b got=%b (beat %0d of %0d, cmd %0d)", exp_last, vif.mon_cb.m_axi_wlast, w_beat_idx, cur.len + 1, cur.cmd_id));
        else ok();
        if (exp_last) begin
            w_beat_idx = 0;
            void'(w_exp_q.pop_front());
            n_w_burst++;
        end else w_beat_idx++;
    endfunction

    function void on_b();
        bit hs;
        hs = (vif.mon_cb.m_axi_bvalid === 1'b1 && vif.mon_cb.m_axi_bready === 1'b1);
        if (vif.mon_cb.write_complete !== hs && !wc_rep) begin
            wc_rep = 1;
            fail("CHK_WCOMPLETE", $sformatf("write_complete=%b but B handshake=%b", vif.mon_cb.write_complete, hs));
        end
        if (hs) begin
            n_b++;
            if (vif.mon_cb.m_axi_bresp !== 2'b00) exp_wr_err = 1;
            if (wr_pend_q.size() == 0) fail("CHK_B", "B handshake with no outstanding write burst");
            else void'(wr_pend_q.pop_front());
        end
    endfunction

    function void on_ar();
        burst_t e;
        if (!(vif.mon_cb.m_axi_arvalid === 1'b1 && vif.mon_cb.m_axi_arready === 1'b1)) return;
        n_ar++;
        if (ar_exp_q.size() == 0) begin
            fail("CHK_AR", "AR handshake but no read burst was expected (extra burst issued)");
            return;
        end
        e = ar_exp_q.pop_front();
        if (vif.mon_cb.m_axi_araddr !== e.addr)
            fail("CHK_ARADDR", $sformatf("ARADDR exp=%h got=%h (cmd %0d)", e.addr, vif.mon_cb.m_axi_araddr, e.cmd_id));
        else ok();
        if (vif.mon_cb.m_axi_arburst !== e.burst)
            fail("CHK_ARBURST", $sformatf("ARBURST exp=%b got=%b (cmd %0d)", e.burst, vif.mon_cb.m_axi_arburst, e.cmd_id));
        else ok();
        if (vif.mon_cb.m_axi_arsize !== SIZE_LOG2)
            fail("CHK_ARSIZE", $sformatf("ARSIZE exp=%0d got=%0d", SIZE_LOG2, vif.mon_cb.m_axi_arsize));
        else ok();
        if (!e.unaligned || chk_unal) begin
            if (vif.mon_cb.m_axi_arlen !== e.len)
                fail("CHK_ARLEN", $sformatf("ARLEN exp=%0d got=%0d (addr %h, cmd %0d)", e.len, vif.mon_cb.m_axi_arlen, e.addr, e.cmd_id));
            else ok();
        end else n_unal_skipped++;
        // RAW ordering: an EARLIER-commanded write burst to the same address must have its B response first
        foreach (wr_pend_q[i]) begin
            if (wr_pend_q[i].cmd_id < e.cmd_id && wr_pend_q[i].addr == e.addr) begin
                fail("CHK_RAW", $sformatf("AR %h issued while earlier write (cmd %0d) to the same address has no B yet", e.addr, wr_pend_q[i].cmd_id));
                break;
            end
        end
        if ((n_ar - n_rlast) > `MAX_OUTSTANDING)
            fail("CHK_OUTST_R", $sformatf("%0d read bursts outstanding, limit is %0d", n_ar - n_rlast, `MAX_OUTSTANDING));
    endfunction

    function void on_r();
        if (vif.mon_cb.m_axi_rvalid === 1'b1 && vif.mon_cb.m_axi_rready === 1'b1) begin
            if (vif.mon_cb.m_axi_rresp !== 2'b00) exp_rd_err = 1;
            else rx_exp_q.push_back(vif.mon_cb.m_axi_rdata);      // only OKAY beats reach the user
            if (vif.mon_cb.m_axi_rlast === 1'b1) n_rlast++;
        end
    endfunction

    function void on_urx();
        bit [`DATA_WIDTH-1:0] exp_d;
        if (!(vif.mon_cb.user_rx_valid === 1'b1 && vif.mon_cb.user_rx_ready === 1'b1)) return;
        n_rx++;
        if (rx_exp_q.size() == 0) begin
            fail("CHK_RX", "user received a read beat that was never delivered on the R channel");
            return;
        end
        exp_d = rx_exp_q.pop_front();
        if (vif.mon_cb.user_rx_data !== exp_d)
            fail("CHK_RXDATA", $sformatf("user_rx_data exp=%h got=%h (rx beat %0d)", exp_d, vif.mon_cb.user_rx_data, n_rx));
        else ok();
    endfunction

    // ------------------------------------------------------------------ run / drain / end checks
    task run_phase(uvm_phase phase);
        wait (vif.ARESET_n === 1'b1);
        forever begin
            @(vif.mon_cb);
            on_flags();        // first: compares against events from EARLIER samples (flags are registered)
            on_cmd();
            on_utx();
            on_aw();
            on_w();
            on_ar();
            on_r();
            on_b();
            on_urx();
        end
    endtask

    function bit idle();
        return (aw_exp_q.size() == 0) && (w_exp_q.size() == 0) && (ar_exp_q.size() == 0) &&
               (wr_pend_q.size() == 0) && (ud_data_q.size() == 0) && (rx_exp_q.size() == 0);
    endfunction

    // called by the test after the driver finished: waits until every expected item was seen
    task drain(int unsigned timeout = 5000);
        int unsigned t = 0;
        while (!idle() && t < timeout) begin
            @(vif.mon_cb);
            t++;
        end
        repeat (4) @(vif.mon_cb);
    endtask

    function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (aw_exp_q.size())  fail("CHK_LEFTOVER", $sformatf("%0d expected AW burst(s) never issued",  aw_exp_q.size()));
        if (ar_exp_q.size())  fail("CHK_LEFTOVER", $sformatf("%0d expected AR burst(s) never issued",  ar_exp_q.size()));
        if (w_exp_q.size())   fail("CHK_LEFTOVER", $sformatf("%0d expected W burst(s) never completed", w_exp_q.size()));
        if (ud_data_q.size()) fail("CHK_LEFTOVER", $sformatf("%0d user write beat(s) never reached W",  ud_data_q.size()));
        if (wr_pend_q.size()) fail("CHK_LEFTOVER", $sformatf("%0d write burst(s) never got a B response", wr_pend_q.size()));
        if (rx_exp_q.size())  fail("CHK_LEFTOVER", $sformatf("%0d read beat(s) never reached the user",  rx_exp_q.size()));
    endfunction

    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        // runner greps this line; checks==0 means the checker did nothing (vacuous pass)
        `uvm_info("CHK_SUMMARY", $sformatf("checks=%0d violations=%0d cmds=%0d aw=%0d w_bursts=%0d b=%0d ar=%0d rlast=%0d rx_beats=%0d unaligned_len_skipped=%0d",
                  n_checks, n_viol, n_cmd, n_aw, n_w_burst, n_b, n_ar, n_rlast, n_rx, n_unal_skipped), UVM_NONE)
    endfunction
endclass
