`timescale 1ns / 1ps
`default_nettype none

module tree_add #(parameter ELEMS = 8, parameter WIDTH = 8)(
    input wire  [WIDTH-1:0] items [ELEMS-1:0],
    output logic [WIDTH-1:0] sum
);

    generate
        if (ELEMS == 1) begin
            assign sum = items[0];
        end else if (ELEMS == 2) begin
            assign sum = items[0] + items[1];
        end else begin
            logic [WIDTH-1:0] sum1;
            logic [WIDTH-1:0] sum2;
            logic [WIDTH-1:0] items1 [ELEMS/2-1:0];
            logic [WIDTH-1:0] items2 [ELEMS-1-ELEMS/2:0];
            always_comb begin
                for (int i = 0; i < ELEMS / 2; i=i+1) begin
                    items1[i] = items[i];
                end
                for (int i = ELEMS/2; i < ELEMS; i=i+1) begin
                    items2[i-ELEMS/2] = items[i];
                end
            end
            tree_add #(.WIDTH(WIDTH), .ELEMS(ELEMS / 2)) add1 (
                .items(items1),
                .sum(sum1)
            );

            tree_add #(.WIDTH(WIDTH), .ELEMS(ELEMS - (ELEMS / 2))) add2 (
                .items(items2),
                .sum(sum2)
            );

            assign sum = sum1 + sum2;
        end
    endgenerate

endmodule

module tree_add_signed #(parameter ELEMS = 8, parameter WIDTH = 8)(
    input wire signed [WIDTH-1:0] items [ELEMS-1:0],
    output logic signed [WIDTH-1:0] sum
);

    generate
        if (ELEMS == 1) begin
            assign sum = items[0];
        end else if (ELEMS == 2) begin
            assign sum = items[0] + items[1];
        end else begin
            logic signed [WIDTH-1:0] sum1;
            logic signed [WIDTH-1:0] sum2;
            logic signed [WIDTH-1:0] items1 [ELEMS/2-1:0];
            logic signed [WIDTH-1:0] items2 [ELEMS-1-ELEMS/2:0];
            always_comb begin
                for (int i = 0; i < ELEMS / 2; i++) begin
                    items1[i] = items[i];
                end
                for (int i = ELEMS/2; i < ELEMS; i++) begin
                    items2[i-ELEMS/2] = items[i];
                end
            end

            tree_add_signed #(.WIDTH(WIDTH), .ELEMS(ELEMS / 2)) add1 (
                .items(items1),
                .sum(sum1)
            );

            tree_add_signed #(.WIDTH(WIDTH), .ELEMS(ELEMS - (ELEMS / 2))) add2 (
                .items(items2),
                .sum(sum2)
            );

            assign sum = sum1 + sum2;
        end
    endgenerate

endmodule

`default_nettype wire