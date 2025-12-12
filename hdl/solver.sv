`timescale 1ns / 1ps
`default_nettype none

module solver #(
    parameter N = 8, // board width
    parameter MAX_SEARCH_DEPTH=15)( 
    input wire clk_in,
    input wire rst_in,
    input wire data_valid_in,
    input wire [0:2*N*N-1] board_in, // row-major order. 0 for no piece, 1 for white, 2 for black
    input wire max_player_in,
    input wire [$clog2(MAX_SEARCH_DEPTH)-1:0] search_depth_in,
    output logic [$clog2(N)-1:0] move_out_row,
    output logic [$clog2(N)-1:0] move_out_col,
    output logic signed [$clog2(MAX_VALUE)+1:0] eval_out, 
    output logic data_valid_out
);

localparam MAX_VALUE = N*N; // max score difference is N^2
localparam MAX_BRANCHING_FACTOR = 32; // NOTE: simulation suggests the max branching factor is about 23. Let our list of moves store 32 moves to be safe.


logic [$clog2(MAX_SEARCH_DEPTH)-1:0] curr_search_depth;

// DEBUG VARIABLES ------------------------------------------------------

logic [31:0] num_visited;
logic [31:0] cycles;

// STACK VARIABLES ------------------------------------------------------

// logic [$clog2(N)-1:0] updated_best_root_move_row;
// logic [$clog2(N)-1:0] updated_best_root_move_col;
logic [$clog2(N)-1:0] best_root_move_row;
logic [$clog2(N)-1:0] best_root_move_col;
logic [$clog2(N)-1:0] curr_root_move_row;
logic [$clog2(N)-1:0] curr_root_move_col;

logic [0:2*N*N-1] pop_board;
logic pop_max_player;
logic [$clog2(MAX_SEARCH_DEPTH)-1:0] pop_depth;
logic revisit_call;
logic signed [$clog2(MAX_VALUE)+1:0] pop_value;
logic signed [$clog2(MAX_VALUE)+1:0] pop_alpha;
logic signed [$clog2(MAX_VALUE)+1:0] pop_beta;
logic [0:N*N-1] pop_moves_to_search;

logic signed [$clog2(MAX_VALUE)+1:0] value; // the value of the current state
logic signed [$clog2(MAX_VALUE)+1:0] updated_value; // the value updated combinationally immediately when we pop
logic signed [$clog2(MAX_VALUE)+1:0] updated_alpha;
logic signed [$clog2(MAX_VALUE)+1:0] updated_beta;
logic alpha_cutoff;
logic beta_cutoff;

logic signed [$clog2(MAX_VALUE)+1:0] heuristic_value; // 1s minus 2s, of the pop_board


// STAAAAACK-------------------------------------------------------------

localparam STACK_DEPTH = MAX_SEARCH_DEPTH+1;

typedef struct packed {
    logic [0:2*N*N-1] flat_board;
    logic max_player;
    logic [$clog2(MAX_SEARCH_DEPTH)-1:0] depth;
    logic revisit_call;
    logic signed [$clog2(MAX_VALUE)+1:0] value;
    logic signed [$clog2(MAX_VALUE)+1:0] alpha;
    logic signed [$clog2(MAX_VALUE)+1:0] beta;
    logic [0:N*N-1] moves_to_search;
} stack_data_t;

stack_data_t stack_top;
stack_data_t stack [STACK_DEPTH-1:0];
logic stack_empty;
logic stack_full;
logic [$clog2(STACK_DEPTH):0] stack_ptr; // the first empty slot

always_comb begin
    stack_top = !stack_empty ? stack[stack_ptr-1] : '0;
end


task automatic pop_stack();
    if (!stack_empty) begin
        pop_board <= stack_top.flat_board;
        pop_max_player <= stack_top.max_player;
        pop_depth <= stack_top.depth;
        revisit_call <= stack_top.revisit_call;
        pop_value <= stack_top.value;
        pop_alpha <= stack_top.alpha;
        pop_beta <= stack_top.beta;
        pop_moves_to_search <= stack_top.moves_to_search;

        stack_ptr <= stack_ptr - 1;
        stack_full <= 0;
        if (stack_ptr == 1) begin
            stack_empty <= 1;
        end
    end
endtask

task automatic try_pop_else_return();
    if (stack_empty) begin // nothing to pop
        $display("DONE, visited %d nodes", num_visited);
        // $display("best move %d %d, value %d", best_root_move_row, 
        // best_root_move_col, value);
        if ((pop_max_player && (value > pop_value)) || (!pop_max_player && (value < pop_value))) begin
            $display("RETURNING AND UPDATING BEST MOVE %d %d", curr_root_move_row, curr_root_move_col);
            move_out_row <= curr_root_move_row;
            move_out_col <= curr_root_move_col;
        end else begin
            move_out_row <= best_root_move_row;
            move_out_col <= best_root_move_col;
        end

        if (!has_legal_moves) begin // we were already in a leaf state
            eval_out <= heuristic_value;
        end else begin
            eval_out <= updated_value;
        end
        data_valid_out <= 1;
        solve_state <= IDLE;
    end else begin
        pop_stack();
    end
endtask

task automatic push_stack(
    input logic [0:2*N*N-1] flat_board,
    input logic max_player,
    input logic [$clog2(MAX_SEARCH_DEPTH)-1:0] depth,
    input logic revisit,
    input logic signed [$clog2(MAX_VALUE)+1:0] value,
    input logic signed [$clog2(MAX_VALUE)+1:0] alpha,
    input logic signed [$clog2(MAX_VALUE)+1:0] beta,
    input logic [0:N*N-1] moves_to_search
    );
    // $display("pushing to stack: \n   max_player: %d \n   depth: %d \n   value: %d \n   alpha: %d \n   beta: %d \n   ind_to_search: %d", max_player, depth, value, alpha, beta, ind_to_search);
    if (!stack_full) begin
        stack_data_t push_data;
        push_data.flat_board = flat_board;
        push_data.max_player = max_player;
        push_data.depth = depth;
        push_data.revisit_call = revisit;
        push_data.value = value;
        push_data.alpha = alpha;
        push_data.beta = beta;
        push_data.moves_to_search = moves_to_search;

        stack[stack_ptr] <= push_data;
        stack_ptr <= stack_ptr + 1;
        stack_empty <= 0;
        if (stack_ptr == MAX_SEARCH_DEPTH-1) begin
            stack_full <= 1;
        end
    end
endtask


// set the next loops variables to a child node, on a first visit.
task automatic push_and_pop_bypass();
    // $display("PAPB FIRST VISIT: next legal moves: %b", next_legal_moves);
    // $display("depth %d", pop_depth);
    pop_board <= next_board;
    pop_max_player <= !pop_max_player;
    pop_depth <= pop_depth + 1;
    revisit_call <= 0;
    pop_alpha <= updated_alpha;
    pop_beta <= updated_beta;
    pop_moves_to_search <= 0; // moves FROM the CHILD node                 
    pop_value <= pop_max_player ? MAX_VALUE : -MAX_VALUE;
endtask

// LEGAL MOVES AND COMBINATIONAL UPDATING----------------------------------------------

logic [0:N*N-1] moves_to_sort; // the moves to search, from which the first will be the next move we check
logic [0:N*N-1] updated_moves_to_search; // the moves to search after the current move is played

logic [0:N*N-1] legal_moves; // legal moves from this position
// logic [$clog2(MAX_BRANCHING_FACTOR)-1:0] num_legal_moves;
logic has_legal_moves;

legal_moves #(.N(N), .MAX_BRANCHING_FACTOR(MAX_BRANCHING_FACTOR)) legal_moves_curr (
    .clk_in(clk_in),
    .rst_in(rst_in),
    .board_in(pop_board),
    .max_player_in(pop_max_player),
    .legal_moves_out(legal_moves)
);

assign has_legal_moves = legal_moves != 0;

logic [$clog2(N)-1:0] next_move_row; // combinational output of the sorter
logic [$clog2(N)-1:0] next_move_col; 
logic [$clog2(N)-1:0] next_move_row_pipe; // stored after finding the moves - input to flipper
logic [$clog2(N)-1:0] next_move_col_pipe; 
logic [0:2*N*N-1] next_board; // the board after the next move is played

// use this to determine the next move to play, given the current legal moves
move_sorter #(.N(N), .MAX_BRANCHING_FACTOR(MAX_BRANCHING_FACTOR)) move_sorter_inst (
    .moves_to_try(moves_to_sort), 
    .move_row(next_move_row),
    .move_col(next_move_col)
);

flipper #(.N(N)) flipper_inst (
    .clk_in(clk_in),
    .rst_in(rst_in),
    .board_in(pop_board),
    .max_player_in(pop_max_player),
    .move_in_row(next_move_row_pipe),
    .move_in_col(next_move_col_pipe),
    .board_out(next_board)
);

logic signed [$clog2(MAX_VALUE)+1:0] col_val [N-1:0];

generate
    for (genvar i = 0; i < N; i=i+1) begin
        always_comb begin
            col_val[i] = 0;
            for (int j = 0; j < N; j=j+1) begin
                if (pop_board[2*(i*N+j) +: 2] == 2'b01) begin
                    col_val[i] += 1;
                end else if (pop_board[2*(i*N+j) +: 2] == 2'b10) begin
                    col_val[i] -= 1;
                end
            end
        end
    end
endgenerate

always_comb begin
    heuristic_value = 0;
    for (int i = 0; i < N; i++) begin
        heuristic_value += col_val[i];
    end

    if (revisit_call) begin
        moves_to_sort = pop_moves_to_search;
    end else begin
        moves_to_sort = legal_moves;
    end

    // pop moves to search will now be set to legal moves in the first cycle of a first visit.
    // on a revisit, it will be set py popping the stack.
    updated_moves_to_search = pop_moves_to_search;
    updated_moves_to_search[next_move_row_pipe*N + next_move_col_pipe] = 0; // remove the move we are about to play from the list of moves to search

    updated_alpha = pop_alpha;
    updated_beta = pop_beta;
    updated_value = value;
    // updated_best_root_move_row = best_root_move_row;
    // updated_best_root_move_col = best_root_move_col;
    alpha_cutoff = 0;
    beta_cutoff = 0;

    if (revisit_call) begin
        if (pop_max_player) begin
            if (value < pop_value) begin
                updated_value = pop_value; // not an improvement, revert to pop value
            end
            
            if (updated_value > pop_beta) begin
                // Prune the branch (beta cutoff)
                beta_cutoff = 1;
            end else begin
                if (updated_value > pop_alpha) begin
                    updated_alpha = value;
                end
            end
        end else begin
            if (value > pop_value) begin
                updated_value = pop_value;
            end

            if (updated_value < pop_alpha) begin
                // Prune the branch (alpha cutoff)
                alpha_cutoff = 1;
            end else begin
                if (updated_value < pop_beta) begin
                    updated_beta = value;
                end
            end
        end
    end 
end


// MAIN LOGIC AND LOOP  ----------------------------------------------------------------

logic [1:0] solve_state; // IDLE, INIT, BUSY
logic skipped_turn; // true if we have already tried skipping a turn because that player had no moves
localparam IDLE = 0;
localparam INIT = 1;
localparam BUSY = 2;

logic node_state; // either finding legal moves and getting the next move or flipping
localparam FIND_LEGAL_MOVES_AND_SORT = 0;
localparam FLIP = 1;

always_ff @(posedge clk_in) begin
    if (rst_in) begin
        value <= 0;
        solve_state <= IDLE;

        stack_ptr <= 0;
        stack_empty <= 1;
        stack_full <= 0;
    end

    case (solve_state)
        IDLE: begin
            data_valid_out <= 0;
            if (data_valid_in) begin // start a solve
                num_visited <= 0;
                cycles <= 0;

                curr_search_depth <= search_depth_in;
                value <= max_player_in ? -MAX_VALUE : MAX_VALUE;

                // if there are no legal moves, this will return 0,0 as the move and the score as eval.
                best_root_move_row <= 0;
                best_root_move_col <= 0;

                pop_board <= board_in;
                pop_max_player <= max_player_in;
                pop_depth <= 0; // root is at depth 0, leaves are curr_search_depth
                revisit_call <= 0;
                pop_value <= max_player_in ? -MAX_VALUE : MAX_VALUE;
                pop_alpha <= -MAX_VALUE;
                pop_beta <= MAX_VALUE;

                skipped_turn <= 0;
                solve_state <= INIT;
                node_state <= FIND_LEGAL_MOVES_AND_SORT;
            end
        end
        INIT: begin
            data_valid_out <= 0;
            
            pop_moves_to_search <= legal_moves;
            curr_root_move_row <= next_move_row;
            curr_root_move_col <= next_move_col;

            $display("INIT: legal moves %b", legal_moves);
            solve_state <= BUSY;
        end
        BUSY: begin
            data_valid_out <= 0;
            cycles <= cycles + 1;

            if (revisit_call) begin
                case (node_state)
                    FIND_LEGAL_MOVES_AND_SORT: begin
                        if (pop_depth == 0) begin // root
                            $display("REVISIING ROOT");
                            if ((pop_max_player && (value > pop_value)) || (!pop_max_player && (value < pop_value))) begin
                                $display("UPDATING BEST MOVE %d %d", curr_root_move_row, curr_root_move_col);
                                best_root_move_row <= curr_root_move_row;
                                best_root_move_col <= curr_root_move_col;
                            end
                            curr_root_move_row <= next_move_row;
                            curr_root_move_col <= next_move_col;
                        end else begin
                            $display("REVISITING NON-ROOT");
                        end

                        if (~alpha_cutoff && ~beta_cutoff && (pop_moves_to_search != 0)) begin
                            // dont change moves to search, since these come straight from the stack
                            next_move_col_pipe <= next_move_col;
                            next_move_row_pipe <= next_move_row;
                            node_state <= FLIP;
                        end else begin // we hit a cutoff or have visited every child.
                            value <= updated_value;
                            try_pop_else_return();
                            node_state <= FIND_LEGAL_MOVES_AND_SORT;
                        end
                    end
                    FLIP: begin    
                        // $display("FLIP RE: next move pipe: %d %d", next_move_col_pipe, next_move_row_pipe);
                        // $display("FLIP RE: updated moves: %b", updated_moves_to_search);
                        // $display("FLIP RE: pop     moves: %b", pop_moves_to_search);
                        push_stack( // a repeated revisit call
                            pop_board,
                            pop_max_player,
                            pop_depth,
                            1, // revisit call
                            updated_value,
                            updated_alpha,
                            updated_beta,
                            updated_moves_to_search // the pop_moves_to_search, with the current move removed
                        );
                        push_and_pop_bypass();
                        node_state <= FIND_LEGAL_MOVES_AND_SORT;
                    end
                endcase
            end else begin // first visit
                case (node_state)
                    FIND_LEGAL_MOVES_AND_SORT: begin // find legal moves, check for skip turn, check leaf
                        if ((!has_legal_moves) && !skipped_turn) begin // curr player has no legal moves. skip them
                            // $display("No moves for player. skipping turn.");
                            pop_max_player <= !pop_max_player;
                            pop_value <= pop_max_player ? MAX_VALUE : -MAX_VALUE;
                            skipped_turn <= 1;
                        end else if (pop_depth == curr_search_depth || (!has_legal_moves)) begin // leaf node
                            $display("LEAF NODE");
                            skipped_turn <= 0;
                            num_visited <= num_visited + 1;
                            value <= heuristic_value; // 1s - 2s of the pop_board
                            try_pop_else_return();
                            node_state <= FIND_LEGAL_MOVES_AND_SORT; // going to a revisit call
                        end else  begin // save legal moves, visit a child
                            num_visited <= num_visited + 1;
                            $display("FIRST VISIT WITH CHILDREN");
                            
                            pop_moves_to_search <= legal_moves;
                            next_move_row_pipe <= next_move_row;
                            next_move_col_pipe <= next_move_col;

                            node_state <= FLIP; // we have the legal moves and first move, visit the first child
                        end
                    end
                    FLIP: begin // we have the legal moves found, visit the first child
                        // $display("FLIP FIRST: next move pipe: %d %d", next_move_col_pipe, next_move_row_pipe);
                        // $display("FLIP FIRST: updated moves: %b", updated_moves_to_search);
                        push_stack( // the revisit call
                            pop_board,
                            pop_max_player,
                            pop_depth,
                            1,
                            pop_value,
                            pop_alpha,
                            pop_beta,
                            updated_moves_to_search
                        );
                        push_and_pop_bypass();
                        value <= max_player_in ? -MAX_VALUE : MAX_VALUE;
                        node_state <= FIND_LEGAL_MOVES_AND_SORT;
                    end
                endcase
            end
        end
    endcase
end



endmodule





`default_nettype wire
