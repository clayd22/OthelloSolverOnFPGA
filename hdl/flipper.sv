`timescale 1ns / 1ps
`default_nettype none

// update the board after a move.
// does not check for legality.

module flipper  #(
    parameter N=8)( // board width
    input wire clk_in,
    input wire rst_in,
    input wire [0:2*N*N-1] board_in, // // L-R, T-B: 0 for no piece, 1 for white, 2 for black
    input wire max_player_in,
    input wire [$clog2(N)-1:0] move_in_row, 
    input wire [$clog2(N)-1:0] move_in_col, 
    output logic [0:2*N*N-1] board_out // // L-R, T-B: 0 for no piece, 1 for white, 2 for black
    );

    logic [$clog2(N)-1:0] row;
    logic [$clog2(N)-1:0] col;

    logic [1:0] player_color; // 1 if white, 2 if black
    logic [1:0] opp_color;
    assign player_color = (max_player_in) ? 2'b01 : 2'b10;
    assign opp_color = (max_player_in) ? 2'b10 : 2'b01;

    assign row = move_in_row;
    assign col = move_in_col;

    // all combinations
    logic [N*N-1:0] flipmap [8:0];
    logic [N*N-1:0] flip;
    generate
        for (genvar i = -1; i < 2; i++) begin
            for (genvar j = -1; j < 2; j++) begin
                if (i == 0 && j == 0) begin
                end else begin
                    logic [N-3:0] dist_good;
                    always_comb begin
                        dist_good = {N-3{1'b0}};
                        flipmap[(i + 1) * 3 + (j + 1)] = {N*N{1'b0}};
                        for (integer distance = 2; distance < N; distance++) begin
                            if (row + i*distance >= 0 && row + i*distance < N && col + j*distance >= 0 && col + j*distance < N) begin
                                dist_good[distance - 2] = 1;
                                for (integer step = 1; step < distance; step++) begin
                                    dist_good[distance - 2] = dist_good[distance - 2] & (board_in[2 * ((row + i * step) * N + (col + j * step)) +: 2] == opp_color);
                                    // $display("%d %d %d %d %d %d %d (%d, %d)\n", row, col, i, j, distance, dist_good, board_in[2 * ((row + i * step) * N + (col + j * step)) +: 2],(row + i * step),(col + j * step));
                                end
                                dist_good[distance - 2] = dist_good[distance - 2] & (board_in[2 * ((row + i * distance) * N + (col + j * distance)) +: 2] == player_color);
                                // $display("%d %d %d %d %d %d %d (%d, %d)\n", row, col, i, j, distance, dist_good, board_in[2 * ((row + i * distance) * N + (col + j * distance)) +: 2], (row + i * distance),(col + j * distance));
                            end else begin
                                dist_good[distance - 2] = 0;
                            end
                            if (dist_good[distance - 2]) begin
                                for (integer to_flip = 1; to_flip < distance; to_flip++) begin
                                    flipmap[(i + 1) * 3 + (j + 1)][(row + i * to_flip) * N + (col + j * to_flip)] = flipmap[(i + 1) * 3 + (j + 1)][(row + i * to_flip) * N + (col + j * to_flip)] | 1;
                                    // $display("flipmap: %d %d %d %d %d", dist_good[distance - 2], (i + 1) * 3 + (j + 1), (row + i * to_flip), (col + j * to_flip), distance);
                                end
                            end
                        end
                    end
                end
            end
        end
    endgenerate

    always_comb begin
        flip = {N*N{1'b0}};
        flip[row * N + col] = 1;
        for (integer i = 0; i < N; i++) begin
            for (integer j = 0; j < N; j++) begin
                for (integer k = 0; k < 9; k++) begin
                    if (k != 4) begin
                        flip[i * N + j] = flip[i * N + j] | (flipmap[k][i * N + j]);
                    end
                end
            end
        end
    end

    always_comb begin
        for (integer i = 0; i < N; i++) begin
            for (integer j = 0; j < N; j++) begin
                board_out[2 * (i * N + j) +: 2] = (flip[i * N + j])?player_color:board_in[2 * (i * N + j) +: 2];
            end
        end
    end

endmodule

`default_nettype wire
