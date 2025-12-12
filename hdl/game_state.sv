`timescale 1ns / 1ps
`default_nettype none

module game_state #(parameter N = 8, parameter LEGAL_MOVES = 32)
(
    input wire clk_in,
    input wire rst_in,
    input wire data_valid_in,
    input wire [$clog2(N)-1:0] move_row_in,
    input wire [$clog2(N)-1:0] move_col_in,
    output logic [0:2*N*N-1] board_out,
    // if legal_moves_out == 0, wait a cycle for the turn to be skipped
    output logic [0:N*N-1] legal_moves_out,
    // 0 for black, 1 for white
    output logic next_player_out,
    output logic error_out,
    output logic game_over
);
    localparam WHITE = 1;
    localparam BLACK = 0;

    logic player;
    assign next_player_out = player;

    logic [0:2*N*N-1] board, next_board;
    assign board_out = board;

    legal_moves #(.N(N), .MAX_BRANCHING_FACTOR(LEGAL_MOVES)) legal_moves_curr (
        .clk_in(clk_in),
        .rst_in(rst_in),
        .board_in(board),
        .max_player_in(player),
        .legal_moves_out(legal_moves_out)
    );

    flipper #(.N(N)) flipper_inst (
        .clk_in(clk_in),
        .rst_in(rst_in),
        .board_in(board),
        .max_player_in(player),
        .move_in_row(move_row_in),
        .move_in_col(move_col_in),
        .board_out(next_board)
    );

    logic skipped_turn;

    always_ff @(posedge clk_in) begin
        if(rst_in) begin
            // set board to starting position
            for (integer i = 0; i < N; i++) begin
                for (integer j = 0; j < N; j++) begin
                    if ((i == 3 && j == 3) || (i == 4 && j == 4)) begin
                        board[2 * (i * N + j) +: 2] <= 2'b01;
                    end else if ((i == 3 && j == 4 || i == 4 && j == 3)) begin
                        board[2 * (i * N + j) +: 2] <= 2'b10;
                    end else begin
                        board[2 * (i * N + j) +: 2] <= 0;
                    end
                end
            end
            player <= BLACK;
            error_out <= 0;
            skipped_turn <= 0;
            game_over <= 0;
        end else begin
            if (!game_over) begin
                if (legal_moves_out == 0) begin // flip the player if no legal moves
                    if (!skipped_turn) begin
                        player <= ~player;
                        skipped_turn <= 1;
                    end else begin
                        // game over, neither player has legal moves
                        game_over <= 1;
                    end
                end else begin // there are legal moves - take input and update
                    skipped_turn <= 0;
                    if (data_valid_in) begin
                        if (legal_moves_out[move_row_in * N + move_col_in] == 1) begin
                            board <= next_board;
                            error_out <= 0;
                            player <= ~player;
                        end else begin// not a legal move
                            error_out <= 1;
                        end
                    end
                end
            end
        end
    end

endmodule


`default_nettype wire
