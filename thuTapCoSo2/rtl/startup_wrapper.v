`timescale 1ns/1ps
// SIMULATION uses an explicit EOS and CCLK handover model, not a vendor black box.
module startup_wrapper #(parameter integer SIMULATION=0)(
    input wire clk, reset_n, user_sclk, output wire eos, output wire sim_cclk);
    generate if(SIMULATION) begin: model
        reg [3:0] count=0;
        reg eos_reg=0;
        integer handover=0;
        always @(posedge clk) begin
            if(!eos_reg) begin
                if(count==10) eos_reg<=1;
                else count<=count+1'b1;
            end
        end
        // Handover is a configuration event; a controller reset does not restart it.
        always @(negedge user_sclk) if(eos_reg && handover<3) handover=handover+1;
        assign eos=eos_reg;
        assign sim_cclk=(handover>=3) ? user_sclk : 1'b0;
    end else begin: hardware
        STARTUPE2 #(.PROG_USR("FALSE"),.SIM_CCLK_FREQ(0.0)) startup(
            .CFGCLK(),.CFGMCLK(),.EOS(eos),.PREQ(),.CLK(1'b0),
            .GSR(1'b0),.GTS(1'b0),.KEYCLEARB(1'b1),.PACK(1'b0),
            .USRCCLKO(user_sclk),.USRCCLKTS(1'b0),
            .USRDONEO(1'b1),.USRDONETS(1'b0));
        assign sim_cclk=1'b0;
    end endgenerate
endmodule
