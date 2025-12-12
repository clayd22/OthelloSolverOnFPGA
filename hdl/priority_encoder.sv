`timescale 1ns / 1ps
`default_nettype none

module priority_encoder #(parameter width=64) (
    input wire [width-1:0] data,
    output logic [$clog2(width)-1:0] index
);
// return the index of the first 1 in the data, from the left. 
    logic [width-1:0] reversed;
    logic [$clog2(width)-1:0] temp;
    always_comb begin
        for (int i = 0; i < width; i++) begin
            reversed[i] = data[width - i - 1];
        end
    end
    prenc_helper #(.WIDTH(width)) enc(
        .data(reversed),
        .index(temp),
        .valid()
    );

    assign index = width - 1 - temp;

endmodule

// https://web.archive.org/web/20090715180749/https://www.beyond-circuits.com/wordpress/2009/01/recursive-modules/
// recursive priority encoder to help optimize
module prenc_helper #(parameter WIDTH = 64) (
    input wire [WIDTH-1:0] data,
    output logic [$clog2(WIDTH)-1:0] index,
    output logic valid
);

generate
    if (WIDTH == 2) begin
        always_comb begin
            index = data[1];
            valid = (|data[1:0]);
        end
    // odd case
    end else if (WIDTH & 1) begin
        localparam width = 2 ** ($clog2(WIDTH) + 1);
        prenc_helper #(.WIDTH(width)) enc(
            .data({{(width - WIDTH){1'b0}}, data}),
            .index(index),
            .valid(valid)
        );
    end else begin
        logic [$clog2(WIDTH)-2:0] idx_high;
        logic [$clog2(WIDTH)-2:0] idx_low;
        logic valid_high, valid_low;
        localparam width = WIDTH / 2;
        prenc_helper #(.WIDTH(width)) enc_high(
            .data(data[WIDTH-1:WIDTH/2]),
            .index(idx_high),
            .valid(valid_high)
        );
        prenc_helper #(.WIDTH(width)) enc_low(
            .data(data[WIDTH/2-1:0]),
            .index(idx_low),
            .valid(valid_low)
        );

        always_comb begin
            valid = valid_high | valid_low;
            index = valid_high ? {1'b1,idx_high} : {1'b0,idx_low};
        end
    end
endgenerate

endmodule

`default_nettype wire