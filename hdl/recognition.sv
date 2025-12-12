`default_nettype none
module recognition
(
    input wire clk_in,
    input wire rst_in,
    input wire [10:0] hcount_in,
    input wire [9:0]  vcount_in,
    input wire new_frame_in,
    input wire valid_corner_in,
    input wire valid_piece_in,

    // bounding box
    output logic[10:0] x_min_out,
    output logic[10:0] x_max_out,
    output logic[9:0] y_min_out,
    output logic[9:0] y_max_out,
    // grid spacing up to the max limits
    output logic[10:0] x_space_out,
    output logic[9:0] y_space_out,
    // coordinates of piece on board
    output logic [$clog2(8):0] x_out,
    output logic [$clog2(8):0] y_out,
    // actual com coordinates for debugging
    output logic[10:0] coord_x_out,
    output logic[9:0] coord_y_out,
    // when both board and piece are valid - fine to sync, we have enough time in blank and sync periods
    output logic valid_corner_out,
    output logic valid_piece_out
);
    logic [10:0] coord_x_calc, prev_coord_x, coord_x, weighted_coord_x;
    logic [9:0] coord_y_calc, prev_coord_y, coord_y, weighted_coord_y;
    logic has_prev_coord; 
    logic valid_piece_initial, valid_piece;

    assign weighted_coord_x = 20'(coord_x_calc + prev_coord_x + prev_coord_x + prev_coord_x) >> 2;
    assign weighted_coord_y = 20'(coord_y_calc + prev_coord_y + prev_coord_y + prev_coord_y) >> 2;

    center_of_mass com_m(
        .clk_in(clk_in),
        .rst_in(rst_in),
        .x_in(hcount_in),
        .y_in(vcount_in),
        .valid_in(valid_piece_in),
        .tabulate_in(new_frame_in),
        .x_out(coord_x_calc),
        .y_out(coord_y_calc),
        .valid_out(valid_piece_initial)
    );

    logic [3:0][10:0] x_corner;
    logic [3:0][9:0] y_corner;

    k_means_4_center_of_mass #(.THRESHOLD_X(10), .THRESHOLD_Y(8)) kmeans(
        .clk_in(clk_in),
        .rst_in(rst_in),
        .x_in(hcount_in),
        .y_in(vcount_in),
        .valid_in(valid_corner_in),
        .tabulate_in(new_frame_in),
        .x_out(x_corner),
        .y_out(y_corner),
        .processing_out(),
        .valid_out(valid_corner_out)
    );

    board_boundary boundary(
        .corner_x_in(x_corner),
        .corner_y_in(y_corner),
        .x_min_out(x_min_out),
        .x_max_out(x_max_out),
        .y_min_out(y_min_out),
        .y_max_out(y_max_out),
        .x_space_out(x_space_out),
        .y_space_out(y_space_out)
    );

    move_identifier move_ident(
        .clk_in(clk_in),
        .rst_in(rst_in),
        .x_in(coord_x),
        .y_in(coord_y),
        .valid_piece_in(valid_piece),
        .min_x_in(x_min_out),
        .min_y_in(y_min_out),
        .max_x_in(x_max_out),
        .max_y_in(y_max_out),
        .valid_board_in(valid_corner_out),

        // last thing in these calculations, wire to output
        .x_out(x_out),
        .y_out(y_out),
        .valid_out(valid_piece_out)
    );

    always_ff @(posedge clk_in) begin
        if (rst_in) begin
            coord_x <= 0;
            coord_y <= 0;
            valid_piece <= 0;
            has_prev_coord <= 0;
        end
        valid_piece <= valid_piece_initial;
        if (valid_piece_initial) begin
            if (has_prev_coord) begin
                coord_x <= weighted_coord_x;
                coord_y <= weighted_coord_y;
                prev_coord_x <= weighted_coord_x;
                prev_coord_y <= weighted_coord_y;
            end else begin
                coord_x <= coord_x_calc;
                coord_y <= coord_y_calc;
                prev_coord_x <= coord_x_calc;
                prev_coord_y <= coord_y_calc;
                has_prev_coord <= 1;
            end
        end
        // move_identifier depends on com and kmeans, so this should never race
        if (valid_piece) begin
            coord_x_out <= coord_x;
            coord_y_out <= coord_y;
        end
    end
endmodule
`default_nettype wire
