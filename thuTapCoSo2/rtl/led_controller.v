`timescale 1ns/1ps
module led_controller(input wire ready, busy, success, error,
    input wire [7:0] data, output wire [3:0] led, output reg r,g,b);
    assign led=data[3:0];
    always @* begin
        r=0; g=0; b=0;
        if(busy) begin r=1; g=1; end
        else if(error) r=1;
        else if(success) g=1;
        else if(ready) b=1;
    end
endmodule
