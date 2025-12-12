`default_nettype none
// we kind of have to assume power of 2 though
module board_boundary #(parameter DIM=8)
(
    // top left: 1, top right: 2, bottom left: 3, bottom right: 4
    input wire [3:0][10:0] corner_x_in,
    input wire [3:0][9:0]  corner_y_in,
    // should be parameterizable, but whatever, hardcoding for now
    // one more bit because * 2 effectively
    output logic [11:0] x_min_out,
    output logic [11:0] x_max_out,
    output logic [10:0] y_min_out,
    output logic [10:0] y_max_out,
    output logic [$clog2(1280 / 8):0] x_space_out,
    output logic [$clog2(720 / 8):0] y_space_out
);
    // idea is to just take average of the pieces to figure out x and y boundaries

    // 1 2 3 4 (top left clockwise)
    // idx 0 - 0 and 2 to find x_min
    // idx 1 - 0 and 1 to find y_min
    // idx 2 - 2 and 3 to find x_max
    // idx 3 - 1 and 3 to find y_max
    // combinational for now

    always_comb begin
        x_min_out = ({1'b0, corner_x_in[0]} + {1'b0, corner_x_in[2]}) >> 1;
        y_min_out = ({1'b0, corner_y_in[0]} + {1'b0, corner_y_in[1]}) >> 1;
        x_max_out = ({1'b0, corner_x_in[1]} + {1'b0, corner_x_in[3]}) >> 1;
        y_max_out = ({1'b0, corner_y_in[2]} + {1'b0, corner_y_in[3]}) >> 1;
        x_space_out = (x_max_out - x_min_out) >> $clog2(DIM);
        y_space_out = (y_max_out - y_min_out) >> $clog2(DIM);
    end

endmodule

`default_nettype wire