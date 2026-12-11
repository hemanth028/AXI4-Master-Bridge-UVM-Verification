class m_axi_env extends uvm_env;
	`uvm_component_utils(m_axi_env)

	`NEW_COMP

	m_axi_agent agent;

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		agent=new("agent",this);
	endfunction
endclass
