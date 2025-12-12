`timescale 1ns / 1ps
`default_nettype none

// controls the game state module
module state_controller #(parameter N = 8)
(
    input wire clk_in,
    input wire rst_in,
    // the black move
    input wire [$clog2(N)-1:0] black_move_row_in,
    input wire [$clog2(N)-1:0] black_move_col_in,
    input wire black_move_in,
    // the white move
    input wire [$clog2(N)-1:0] white_move_row_in,
    input wire [$clog2(N)-1:0] white_move_col_in,
    input wire white_move_in,
    // confirm the player move
    input wire player_confirm_move_in,
    // state of the board
    output logic [0:2*N*N-1] board_out,
    // to signal if the player move is valid
    output logic valid_player_move_out,
    // to signal if the solver is busy
    output logic solver_busy_out,
    // to kick off the solver
    output logic solver_start_out,
    // scores
    output logic [$clog2(N*N):0] score_white_out,
    output logic [$clog2(N*N):0] score_black_out,
    output logic game_over_out,
    // error for debugging
    output logic error_out
);
    localparam WHITE = 1;
    localparam BLACK = 0;
    localparam player_color = BLACK; // the human player color
    typedef enum logic [1:0] {ACCEPTING_MOVE, PRE_CHECK, POST_CHECK} state_t;
    state_t state;

    logic turn;
    logic valid_move_update; // one cycle high when we give a valid move to the game state

    logic [0:N*N-1] legal_moves;
    logic black_legal, white_legal;
    assign black_legal = legal_moves[black_move_row_in * N + black_move_col_in];
    assign white_legal = legal_moves[white_move_row_in * N + white_move_col_in];

    logic [$clog2(N)-1:0] move_row;
    logic [$clog2(N)-1:0] move_col;
    logic game_over;
    assign game_over_out = game_over;
    game_state #(.N(8), .LEGAL_MOVES(32)) game
    (
        .clk_in(clk_in),
        .rst_in(rst_in),
        .data_valid_in(valid_move_update),
        .move_row_in(move_row),
        .move_col_in(move_col),
        .board_out(board_out),
        // this is combinational
        .legal_moves_out(legal_moves),
        .next_player_out(turn),
        .game_over(game_over),
        .error_out(error_out)
    );

    logic [$clog2(N):0] score_white_temp [N-1:0];
    logic [$clog2(N):0] score_black_temp [N-1:0];
    always_comb begin
        for (int i = 0; i < N; i++) begin // tree add - each row first, then sum row sums
            score_white_temp[i] = 0;
            score_black_temp[i] = 0;
            for (int j = 0; j < N; j++) begin
                score_white_temp[i] += (board_out[2*(i * N + j) +: 2] == 2'b01)?1:0;
                score_black_temp[i] += (board_out[2*(i * N + j) +: 2] == 2'b10)?1:0;
            end
        end
        score_white_out = 0;
        score_black_out = 0;
        for (int i = 0; i < N; i++) begin
            score_white_out += score_white_temp[i];
            score_black_out += score_black_temp[i];
        end
    end

    always_ff @(posedge clk_in) begin
        if(rst_in) begin
            state <= ACCEPTING_MOVE;
            solver_busy_out <= 0;
            solver_start_out <= 0;
            valid_move_update <= 0;
        end else if (game_over) begin
            solver_busy_out <= 0;
            solver_start_out <= 0;
            valid_move_update <= 0;
            valid_player_move_out <= 0;
        end else begin
            case (state)
                ACCEPTING_MOVE: begin
                    // PRE_CHECK and POST_CHECK states should make sure ACCEPTING_MOVE has legal moves to work with. If not, it will skip a turn.
                    solver_start_out <= 0;
                    if (turn == BLACK) begin
                        if (black_move_in) begin
                            if (black_legal) begin
                                move_row <= black_move_row_in; // give the input move to the game state
                                move_col <= black_move_col_in;
                                valid_player_move_out <= (turn == player_color);

                                if (turn == player_color) begin
                                    if (player_confirm_move_in) begin // player confirmed their move
                                        valid_move_update <= 1; // tell game state to update
                                        state <= PRE_CHECK; // let the game state start updating
                                    end
                                end else begin // it is the solver's turn
                                    valid_move_update <= 1;
                                    state <= PRE_CHECK;
                                end
                            end else begin // not a legal move
                                valid_player_move_out <= 0;
                                valid_move_update <= 0;
                            end
                        end else begin // no move given yet
                            valid_player_move_out <= 0;
                            valid_move_update <= 0;
                            solver_busy_out <= (player_color == WHITE);
                        end
                    end else begin // move == WHITE
                        if (white_move_in) begin
                            if (white_legal) begin
                                move_row <= white_move_row_in;
                                move_col <= white_move_col_in;
                                valid_player_move_out <= (turn == player_color);

                                if (turn == player_color) begin
                                    if (player_confirm_move_in) begin
                                        valid_move_update <= 1;
                                        state <= PRE_CHECK;
                                    end
                                end else begin
                                    valid_move_update <= 1;
                                    state <= PRE_CHECK;
                                end
                            end else begin
                                valid_player_move_out <= 0;
                                valid_move_update <= 0;
                            end
                        end else begin
                            valid_player_move_out <= 0;
                            valid_move_update <= 0;
                            solver_busy_out <= (player_color == BLACK);
                        end
                    end
                end
                PRE_CHECK: begin // allow 1-2 cycles to check if we need to skip a turn
                    valid_player_move_out <= 0;
                    valid_move_update <= 0;
                    solver_busy_out <= 0;
                    if (legal_moves != 0) begin
                        // solver_start_out <= (turn != player_color); 
                        // $display("LEGAL MOVES: %b", legal_moves);
                        // $display("Legal moves, going to POST_CHECK");
                        state <= POST_CHECK;
                    end
                end
                POST_CHECK: begin
                    // $display("POST CHECK LEGAL MOVES: %b", legal_moves);
                    if (legal_moves != 0) begin
                        solver_start_out <= (turn != player_color); // tell the solver to start, if it is not the player's turn
                        state <= ACCEPTING_MOVE;
                    end
                end
            endcase
        end
    end

endmodule

`default_nettype wire