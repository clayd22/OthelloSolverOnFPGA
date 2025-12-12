`timescale 1ns / 1ps
`default_nettype none

module legal_moves #(
    parameter N=8, // board width
    parameter MAX_BRANCHING_FACTOR=32)( 
    input wire clk_in,
    input wire rst_in,
    input wire [0:2*N*N-1] board_in, // L-R, T-B: 0 for no piece, 1 for white, 2 for black
    input wire max_player_in,
    output logic [0:N*N-1] legal_moves_out
    );

    logic [1:0] player_color; // 1 if white, 2 if black
    logic [1:0] opp_color;
    assign player_color = (max_player_in) ? 2'b01 : 2'b10;
    assign opp_color = (max_player_in) ? 2'b10 : 2'b01;

    logic failed;
    logic signed [$clog2(N):0] curr_i;
    logic signed [$clog2(N):0] curr_j;

    generate
        for (genvar i = 0; i < N; i++) begin
            for (genvar j = 0; j < N; j++) begin
                square_check #(.I(i), .J(j)) check
                (
                    .board_in(board_in),
                    .player_in(player_color),
                    .opp_player_in(opp_color),
                    .legal_move(legal_moves_out[i * N + j])
                );
            end
        end
    endgenerate

endmodule

module square_check #(parameter I = 0, J = 0, N = 8)
(
    input wire [0:2*N*N-1] board_in,
    input wire [1:0] player_in,
    input wire [1:0] opp_player_in,
    output logic legal_move
);
    logic square_good;

    logic  dir_good [8:0];

    generate
        for (genvar i = -1; i < 2; i++) begin: row_dir_check
            for (genvar j = -1; j < 2; j++) begin: col_dir_check
                if (i == 0 && j == 0) begin
                    // assign dir_good[4] = 0;
                end else begin
                    logic [N-2:0] dist_good;
                    for (genvar distance = 2; distance < N; distance++) begin: dist_check
                        always_comb begin
                            if (I + i*distance >= 0 && I + i*distance < N && J + j*distance >= 0 && J + j*distance < N) begin
                                dist_good[distance - 2] = 1;
                                for (integer step = 1; step < distance; step++) begin
                                    dist_good[distance - 2] &= board_in[2 * ((I + i * step) * N + (J + j * step)) +: 2] == opp_player_in;
                                end
                                dist_good[distance - 2] &= board_in[2 * ((I + i * distance) * N + (J + j * distance)) +: 2] == player_in;
                            end else begin
                                dist_good[distance - 2] = 0;
                            end
                        end
                    end
                    always_comb begin
                        dir_good[(i+1) * 3 + (j+1)] = 0;
                        for (integer distance = 2; distance < N; distance++) begin
                            dir_good[(i+1) * 3 + (j+1)] |= dist_good[distance-2];
                        end
                    end
                end
            end
        end
    endgenerate

    always_comb begin
        square_good = 0;
        // for the 0, 0 case because iverilog is dumb
        dir_good[4] = 0;
        for (integer i = 0; i < 9; i++) begin
            square_good |= dir_good[i];
        end
    end

    assign legal_move = square_good & (board_in[2*(I * N + J) +: 2] == 0);

endmodule


`default_nettype wire
