class base_seq extends uvm_sequence#(m_axi_tx);
    `uvm_object_utils(base_seq)

    `NEW_OBJ

    int count;
    m_axi_tx tx, tx_t;

    task pre_body();
    endtask

    task post_body();
    endtask

    function void get_count();
        if (!uvm_config_db#(int)::get(get_sequencer(), "", "count", count)) count = 1;
    endfunction
endclass


class seq_wr extends base_seq;
    `uvm_object_utils(seq_wr)
    `NEW_OBJ

    task body();
        get_count();
        repeat (count) begin
            `uvm_do_with(req, {
                req.user_rnw         == 1'b0;
                req.user_total_bytes == 6;
                req.user_burst inside {2'b10};
                req.m_axi_rid        == 0;
            })
            `uvm_info("SEQ_WR", $sformatf("WRITE: burst=%0b bytes=%0d", req.user_burst, req.user_total_bytes), UVM_HIGH)
        end
        tx_t = m_axi_tx::type_id::create("tx_t");
        tx_t.copy(req);
    endtask
endclass

class seq_rd extends base_seq;
    `uvm_object_utils(seq_rd)
    `NEW_OBJ

    task body();
        get_count();
        repeat (count) begin
            `uvm_do_with(req, {
                req.user_rnw         == 1'b1;
                req.user_burst inside {2'b00};
                req.user_total_bytes == 6;
            })
        end
        tx_t = m_axi_tx::type_id::create("tx_t");
        tx_t.copy(req);
    endtask
endclass


class seq_rand extends base_seq;
    `uvm_object_utils(seq_rand)
    `NEW_OBJ

    int rnw_mode = 2;
    int lo       = 1;
    int hi       = 128;

    task body();
        get_count();
        repeat (count) begin
            `uvm_do_with(req, {
                if (local::rnw_mode != 2) user_rnw == (local::rnw_mode == 1);
                user_total_bytes inside {[local::lo : local::hi]};
            })
        end
    endtask
endclass

class seq_wr_rand  extends seq_rand;
    `uvm_object_utils(seq_wr_rand)
    `NEW_OBJ
    task pre_body(); rnw_mode = 0; endtask
endclass

class seq_rd_rand  extends seq_rand;
    `uvm_object_utils(seq_rd_rand)
    `NEW_OBJ
    task pre_body(); rnw_mode = 1; endtask
endclass

class seq_mix_rand extends seq_rand;
    `uvm_object_utils(seq_mix_rand)
    `NEW_OBJ
    task pre_body(); rnw_mode = 2; endtask
endclass

class seq_flood_wr extends seq_rand;
    `uvm_object_utils(seq_flood_wr)
    `NEW_OBJ
    task pre_body(); rnw_mode = 0; lo = 1; hi = 16; endtask
endclass

class seq_flood_rd extends seq_rand;
    `uvm_object_utils(seq_flood_rd)
    `NEW_OBJ
    task pre_body(); rnw_mode = 1; lo = 1; hi = 64; endtask
endclass

class seq_flood_mix extends seq_rand;
    `uvm_object_utils(seq_flood_mix)
    `NEW_OBJ
    task pre_body(); rnw_mode = 2; lo = 1; hi = 32; endtask
endclass


class seq_4k_cross extends base_seq;
    `uvm_object_utils(seq_4k_cross)
    `NEW_OBJ

    task body();
        get_count();
        repeat (count) begin
            `uvm_do_with(req, {
                user_start_addr[1:0] == 2'b00;
                user_total_bytes inside {[8:128]};
                user_start_addr[11:0] + user_total_bytes > 4096;   // forces a split
            })
        end
    endtask
endclass

class seq_big extends base_seq;
    `uvm_object_utils(seq_big)
    `NEW_OBJ

    task body();
        get_count();
        repeat (count) begin
            `uvm_do_with(req, {
                user_start_addr[1:0] == 2'b00;
                user_total_bytes == 6000;
            })
        end
    endtask
endclass
class seq_edge extends base_seq;
    `uvm_object_utils(seq_edge)
    `NEW_OBJ

    task body();
        get_count();
        repeat (count) begin
            `uvm_do_with(req, {
                user_start_addr[1:0] == 2'b00;
                user_total_bytes inside {1, 2, 3, 4, 5, 7, 8, 9, 15, 16, 17, 63, 64, 65, 127, 128};
            })
        end
    endtask
endclass


class seq_unaligned extends base_seq;
    `uvm_object_utils(seq_unaligned)
    `NEW_OBJ

    task body();
        get_count();
        repeat (count) begin
            `uvm_do_with(req, {
                user_start_addr[1:0] != 2'b00;
                user_total_bytes inside {[1:64]};
                user_start_addr[11:0] + user_total_bytes <= 4096;
            })
        end
    endtask
endclass


class seq_raw extends base_seq;
    `uvm_object_utils(seq_raw)
    `NEW_OBJ

    task body();
        bit [31:0] a;
        get_count();
        repeat (count) begin
            a = ($urandom & 32'hFFFF_F000) | ($urandom_range(32'h700, 0) & 32'h0000_0FFC);
            `uvm_do_with(req, { user_rnw == 1'b0; user_start_addr == local::a; user_total_bytes inside {[1:64]}; })
            `uvm_do_with(req, { user_rnw == 1'b1; user_start_addr == local::a; user_total_bytes inside {[1:64]}; })
        end
    endtask
endclass
