class base_test extends uvm_test;
	`uvm_component_utils(base_test)

	`NEW_COMP
	m_axi_env env;

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		env=new("env",this);
		uvm_top.set_timeout(3ms,0);	// if a test gets stuck it ends with a fatal
		`uvm_info("base_test","build_phase of base_test",UVM_HIGH)
	endfunction

	function void end_of_elaboration_phase(uvm_phase phase);
		super.end_of_elaboration_phase(phase);
		uvm_top.print_topology();
	endfunction

	// to set the driver values
	function void knob(string n,int v);
		uvm_config_db#(int)::set(this,"*",n,v);
	endfunction

	// slave with delays and back pressure but only okay responses
	function void random_slave();
		knob("aw_ready_pct",70);  knob("ar_ready_pct",70);  knob("w_ready_pct",70);
		knob("b_dly_max",6);      knob("r_start_dly",3);    knob("r_gap_max",3);
		knob("rx_ready_pct",70);  knob("okay_pct_b",100);   knob("okay_pct_r",100);
	endfunction


endclass

class test_wr extends base_test;
	`uvm_component_utils(test_wr)
	`NEW_COMP
	task run_phase(uvm_phase phase);
		seq_wr seq;
		seq=seq_wr::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",1);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_rd extends base_test;
	`uvm_component_utils(test_rd)
	`NEW_COMP
	task run_phase(uvm_phase phase);
		seq_rd seq;
		seq=seq_rd::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",1);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_rand_wr extends base_test;
	`uvm_component_utils(test_rand_wr)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		random_slave();
	endfunction
	task run_phase(uvm_phase phase);
		seq_wr_rand seq;
		seq=seq_wr_rand::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",60);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_rand_rd extends base_test;
	`uvm_component_utils(test_rand_rd)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		random_slave();
	endfunction
	task run_phase(uvm_phase phase);
		seq_rd_rand seq;
		seq=seq_rd_rand::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",60);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_rand_mix extends base_test;
	`uvm_component_utils(test_rand_mix)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		random_slave();
	endfunction
	task run_phase(uvm_phase phase);
		seq_mix_rand seq;
		seq=seq_mix_rand::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",500);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_4k extends base_test;
	`uvm_component_utils(test_4k)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		random_slave();
	endfunction
	task run_phase(uvm_phase phase);
		seq_4k_cross seq;
		seq=seq_4k_cross::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",40);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_big extends base_test;
	`uvm_component_utils(test_big)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		random_slave();
		knob("aw_ready_pct",90);
		knob("w_ready_pct",90);
		knob("ar_ready_pct",90);
		knob("rx_ready_pct",90);
		knob("r_gap_max",1);
	endfunction
	task run_phase(uvm_phase phase);
		seq_big seq;
		seq=seq_big::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",2);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_edge extends base_test;
	`uvm_component_utils(test_edge)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		random_slave();
	endfunction
	task run_phase(uvm_phase phase);
		seq_edge seq;
		seq=seq_edge::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",60);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_unaligned extends base_test;
	`uvm_component_utils(test_unaligned)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		random_slave();
	endfunction
	task run_phase(uvm_phase phase);
		seq_unaligned seq;
		seq=seq_unaligned::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",30);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_err_resp extends base_test;
	`uvm_component_utils(test_err_resp)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		random_slave();
		knob("okay_pct_b",30);	// most responses are errors
		knob("okay_pct_r",30);
	endfunction
	task run_phase(uvm_phase phase);
		seq_mix_rand seq;
		seq=seq_mix_rand::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",60);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_stress_wr extends base_test;
	`uvm_component_utils(test_stress_wr)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		knob("back_to_back",1);
		knob("aw_ready_pct",20);
		knob("w_ready_pct",30);
		knob("b_dly_min",50);
		knob("b_dly_max",300);	// b comes late so 4 writes become outstanding
		knob("okay_pct_b",100);
	endfunction
	task run_phase(uvm_phase phase);
		seq_flood_wr seq;
		seq=seq_flood_wr::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",60);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_stress_rd extends base_test;
	`uvm_component_utils(test_stress_rd)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		knob("back_to_back",1);
		knob("ar_ready_pct",30);
		knob("r_start_dly",40);
		knob("r_gap_max",5);
		knob("rx_ready_pct",10);	// user reads slowly so rx fifo gets full
		knob("okay_pct_r",100);
	endfunction
	task run_phase(uvm_phase phase);
		seq_flood_rd seq;
		seq=seq_flood_rd::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",40);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_stress_mix extends base_test;
	`uvm_component_utils(test_stress_mix)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		knob("back_to_back",1);
		knob("aw_ready_pct",40);
		knob("ar_ready_pct",40);
		knob("w_ready_pct",50);
		knob("b_dly_min",10);
		knob("b_dly_max",80);
		knob("r_start_dly",10);
		knob("r_gap_max",4);
		knob("rx_ready_pct",40);
		knob("okay_pct_b",80);
		knob("okay_pct_r",80);
	endfunction
	task run_phase(uvm_phase phase);
		seq_flood_mix seq;
		seq=seq_flood_mix::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",80);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

class test_raw extends base_test;
	`uvm_component_utils(test_raw)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		knob("aw_ready_pct",30);
		knob("b_dly_min",20);
		knob("b_dly_max",60);
		knob("ar_ready_pct",80);
		knob("r_start_dly",3);
	endfunction
	task run_phase(uvm_phase phase);
		seq_raw seq;
		seq=seq_raw::type_id::create("seq");
		uvm_config_db#(int)::set(this,"*","count",50);
		phase.raise_objection(this);
		seq.start(env.agent.sqr);
		env.agent.drv.wait_idle(200000);	// wait till dut is done
		env.sbd.drain(5000);	// wait till checker is done
		phase.drop_objection(this);
	endtask
endclass

// same as test_raw but commands go back to back, this one fails right now
// (dut only remembers the latest write for the raw hazard)
class test_raw_b2b extends test_raw;
	`uvm_component_utils(test_raw_b2b)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		knob("back_to_back",1);
	endfunction
endclass

// one write and one read at a time, so only one write is in flight
class test_raw_pair extends test_raw;
	`uvm_component_utils(test_raw_pair)
	`NEW_COMP
	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		knob("back_to_back",1);
	endfunction
	task run_phase(uvm_phase phase);
		seq_raw seq;
		uvm_config_db#(int)::set(this,"*","count",1);
		phase.raise_objection(this);
		repeat(20)begin
			seq=seq_raw::type_id::create("seq");
			seq.start(env.agent.sqr);
			env.agent.drv.wait_idle(200000);
		end
		env.sbd.drain(5000);
		phase.drop_objection(this);
	endtask
endclass
