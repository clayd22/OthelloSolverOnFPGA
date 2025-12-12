`timescale 1ns / 1ps
`default_nettype none

module pipeline #(parameter K=2, SIZE=8)(
  input wire clk_in,
  input wire rst_in,
  input wire[SIZE-1:0] val_in,
  output logic[SIZE-1:0] val_out
);
  generate
    if (K == 1) begin
      always_ff @(posedge clk_in) begin
        if (rst_in) begin
          val_out <= 0;
        end else begin
          val_out <= val_in;
        end
      end
    end else begin
      logic [SIZE-1:0] val_temp [K-1:0];
      initial begin
        for (integer i = 0; i < K - 1; i++) begin
          val_temp[i] <= 0;
        end
      end
      always_ff @(posedge clk_in) begin
        if (rst_in) begin
          val_temp[0] <= 0;
          for (integer i = 1; i < (K-1); i++) begin
            val_temp[i] <= 0;
          end
          val_out <= 0;
        end else begin
          val_temp[0] <= val_in;
          for (integer i = 1; i < (K-1); i++) begin
            val_temp[i] <= val_temp[i-1];
          end
          val_out <= val_temp[K-2];
        end
      end
    end  
  endgenerate
endmodule

`default_nettype wire