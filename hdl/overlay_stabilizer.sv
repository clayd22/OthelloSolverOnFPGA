`timescale 1ns / 1ps
`default_nettype none

module overlay_stabilizer (
    input wire clk_in,                  // Clock signal
    input wire rst_in,                  // Reset signal
    input wire [10:0] board_x_left_in, // Input signals
    input wire [10:0] board_x_right_in,
    input wire [9:0] board_y_top_in,
    input wire [9:0] board_y_bottom_in,
    input wire [10:0] x_space_in,
    input wire [9:0] y_space_in,
    input wire [10:0] x_pcom_in,
    input wire [9:0] y_pcom_in,
    input wire [2:0] x_coord_in,
    input wire [2:0] y_coord_in,
    input wire valid_corner_in,
    input wire valid_piece_in,

    output logic [10:0] board_x_left_out, // Filtered outputs
    output logic [10:0] board_x_right_out,
    output logic [9:0] board_y_top_out,
    output logic [9:0] board_y_bottom_out,
    output logic [10:0] x_space_out,
    output logic [9:0] y_space_out,
    output logic [10:0] x_pcom_out,
    output logic [9:0] y_pcom_out,
    output logic [2:0] x_coord_out,
    output logic [2:0] y_coord_out,
    output logic valid_corner_out,
    output logic valid_piece_out
);

    
    logic [10:0] prev_board_x_left, prev_board_x_right, next_board_x_left, next_board_x_right;
    logic [9:0] prev_board_y_top, prev_board_y_bottom, next_board_y_top, next_board_y_bottom;
    logic [10:0] prev_x_space, next_x_space;
    logic [9:0] prev_y_space, next_y_space;
    logic [10:0] prev_x_pcom, next_x_pcom;
    logic [9:0] prev_y_pcom, next_y_pcom;
    logic [2:0] prev_x_coord, next_x_coord;
    logic [2:0] prev_y_coord, next_y_coord;
    logic has_piece_prev, has_corner_prev;

    assign next_board_x_left = 20'(board_x_left_in + prev_board_x_left + prev_board_x_left + prev_board_x_left) >> 2;
    assign next_board_x_right = 20'(board_x_right_in + prev_board_x_right+ prev_board_x_right + prev_board_x_right) >> 2;
    assign next_board_y_top = 20'(board_y_top_in + prev_board_y_top + prev_board_y_top + prev_board_y_top) >> 2;
    assign next_board_y_bottom = 20'(board_y_bottom_in + prev_board_y_bottom + prev_board_y_bottom + prev_board_y_bottom) >> 2;
    assign next_x_space = 20'(x_space_in + prev_x_space + prev_x_space + prev_x_space) >> 2;
    assign next_y_space = 20'(y_space_in + prev_y_space + prev_y_space + prev_y_space) >> 2;
    assign next_x_pcom = 20'(x_pcom_in + prev_x_pcom + prev_x_pcom + prev_x_pcom) >> 2;
    assign next_y_pcom = 20'(y_pcom_in + prev_y_pcom + prev_y_pcom + prev_y_pcom) >> 2;
    assign next_x_coord = 6'(x_coord_in + prev_x_coord + prev_x_coord + prev_x_coord) >> 2;
    assign next_y_coord = 6'(y_coord_in + prev_y_coord + prev_y_coord + prev_y_coord) >> 2;

    always @(posedge clk_in) begin
        if (rst_in) begin

            board_x_left_out <= 0;
            board_x_right_out <= 0;
            board_y_top_out <= 0;
            board_y_bottom_out <= 0;
            x_space_out <= 0;
            y_space_out <= 0;
            x_pcom_out <= 0;
            y_pcom_out <= 0;
            x_coord_out <= 0;
            y_coord_out <= 0;

            valid_corner_out <= 0;
            valid_piece_out <= 0;

            prev_board_x_left <= 0;
            prev_board_x_right <= 0;
            prev_board_y_top <= 0;
            prev_board_y_bottom <= 0;
            prev_x_space <= 0;
            prev_y_space <= 0;
            prev_x_pcom <= 0;
            prev_y_pcom <= 0;
            prev_x_coord <= 0;
            prev_y_coord <= 0;

            has_piece_prev <= 0;
            has_corner_prev <= 0;
        end else begin
            valid_piece_out <= valid_piece_in;
            valid_corner_out <= valid_corner_in;
            if (valid_piece_in) begin
                x_pcom_out <= x_pcom_in;
                y_pcom_out <= y_pcom_in;
                x_coord_out <= x_coord_in;
                y_coord_out <= y_coord_in;
                // this stabiliziation should happen in recognition, else coords become disjoint from actual com
                // if (has_piece_prev) begin
                //     x_pcom_out <= next_x_pcom;
                //     y_pcom_out <= next_y_pcom;
                //     x_coord_out <= next_x_coord;
                //     y_coord_out <= next_y_coord;
                //     prev_x_pcom <= next_x_pcom;
                //     prev_y_pcom <= next_y_pcom;
                //     prev_x_coord <= next_x_coord;
                //     prev_y_coord <= next_y_coord;                    
                // end else begin
                //     x_pcom_out <= x_pcom_in;
                //     y_pcom_out <= y_pcom_in;
                //     x_coord_out <= x_coord_in;
                //     y_coord_out <= y_coord_in;
                //     prev_x_pcom <= x_pcom_in;
                //     prev_y_pcom <= y_pcom_in;
                //     prev_x_coord <= x_coord_in;
                //     prev_y_coord <= y_coord_in;
                //     has_piece_prev <= 1;
                // end
            end
            if (valid_corner_in) begin
                if (has_corner_prev) begin
                    board_x_left_out <= next_board_x_left;
                    board_x_right_out <= next_board_x_right;
                    board_y_top_out <= next_board_y_top;
                    board_y_bottom_out <= next_board_y_bottom;
                    x_space_out <= next_x_space;
                    y_space_out <= next_y_space;
                    prev_board_x_left <= next_board_x_left;
                    prev_board_x_right <= next_board_x_right;
                    prev_board_y_top <= next_board_y_top;
                    prev_board_y_bottom <= next_board_y_bottom;
                    prev_x_space <= next_x_space;
                    prev_y_space <= next_y_space;
                end else begin
                    board_x_left_out <= board_x_left_in;
                    board_x_right_out <= board_x_right_in;
                    board_y_top_out <= board_y_top_in;
                    board_y_bottom_out <= board_y_bottom_in;
                    x_space_out <= x_space_in;
                    y_space_out <= y_space_in;
                    prev_board_x_left <= board_x_left_in;
                    prev_board_x_right <= board_x_right_in;
                    prev_board_y_top <= board_y_top_in;
                    prev_board_y_bottom <= board_y_bottom_in;
                    prev_x_space <= x_space_in;
                    prev_y_space <= y_space_in;
                    has_corner_prev <= 1;
                end
            end
        end
    end
endmodule

`default_nettype wire
