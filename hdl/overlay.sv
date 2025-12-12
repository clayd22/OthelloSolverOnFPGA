module overlay #(parameter N = 8)
(
    input wire clk_in,
    input wire rst_in,

    // Video input signals
    input wire [23:0]   video_in,    // 24-bit RGB video input
    input wire [10:0] hcount_in,
    input wire [9:0]  vcount_in,
    input wire valid_in,
    // don't use for now
    input wire tabulate_in,

    input wire [0:2*N*N-1]   board_in,    // the current state of the game board. row major order, leftmost bit to rightmost bit. 00 no piece, 01 white, 10 black

    // the below signals can only be possibly updated when a new frame hits
    input wire [10:0] board_x_left_in, // coords of the edges of the board
    input wire [10:0] board_x_right_in,
    input wire [9:0] board_y_top_in,
    input wire [9:0] board_y_bottom_in,
    input wire [10:0] x_space_in,
    input wire [9:0] y_space_in,
    input wire board_boundary_valid_in,

    input wire [$clog2(N)-1:0] potential_piece_row_in, // Coords of the piece being potentially played 
    input wire [$clog2(N)-1:0] potential_piece_col_in, 
    input wire [10:0] potential_piece_x_in,
    input wire [9:0]  potential_piece_y_in,
    input wire potential_piece_valid_in, 

    // valid move, these signals need to be held
    input wire move_valid_in, // 1 if the move will be legal, 0 otherwise
    input wire solver_working_in,
    input wire game_over_in,

    // Video output signals
    output logic [23:0]   video_out   // 24-bit RGB video output
);
    localparam [23:0] INVALID_COLOR = 24'hFF0000; // Red color
    localparam [23:0] VALID_COLOR = 24'h00FF00; // Green color
    localparam [23:0] SOLVING = 24'hd4d4d4; // lighter grey
    localparam [23:0] GRIDLINE = 24'h808080; // grey
    localparam [23:0] WHITE_PIECE = 24'hFFFFFF; 
    localparam [23:0] BLACK_PIECE = 24'h000000; 
    localparam [23:0] GREEN_BG = 24'h2c783a;
    localparam [23:0] BROWN_BORDER = 24'h6e491e;
    localparam GREEN_ADJUST = 60;

    typedef enum logic {ALIVE, DEAD} state_t;

    state_t state;

    logic [10:0] board_x_left;
    logic [10:0] board_x_right;
    logic [9:0] board_y_top;
    logic [9:0] board_y_bottom;
    logic [10:0] x_space;
    logic [9:0] y_space;
    logic board_boundary_valid;

    logic [10:0] hcount_p;
    logic [9:0] vcount_p;

    // 0 to 7, extra bits to prevent overflow
    logic [$clog2(N):0] curr_x_coord, curr_x_coord_p;
    logic [$clog2(N):0] curr_y_coord, curr_y_coord_p;

    logic [10:0] curr_square_left_x, curr_square_left_x_p;
    logic [9:0] curr_square_top_y, curr_square_top_y_p;
    logic [11:0] curr_square_center_x;
    logic [10:0] curr_square_center_y;

    logic [10:0] next_square_left_x;
    logic [9:0] next_square_top_y;
    logic [10:0] next_square_center_x;
    logic [9:0] next_square_center_y;

    // after 7 coords, draw the boundaries
    assign next_square_left_x = (curr_square_left_x + x_space);
    assign next_square_top_y = (curr_square_top_y + y_space);

    logic [$clog2(N)-1:0] potential_piece_row;
    logic [$clog2(N)-1:0] potential_piece_col;
    logic [10:0] potential_piece_x;
    logic [9:0]  potential_piece_y;
    logic potential_piece_valid;

    logic [10:0] circle_x_component;
    logic [21:0] circle_x_component_squared;
    logic [9:0]  circle_y_component;
    logic [20:0] circle_y_component_squared;
    logic [10:0] radius;
    logic [22:0] radius_squared;

    assign circle_x_component = ((curr_square_center_x > hcount_in)?(curr_square_center_x - hcount_in):(hcount_in - curr_square_center_x));
    assign circle_y_component = ((curr_square_center_y > vcount_in)?(curr_square_center_y - vcount_in):(vcount_in - curr_square_center_y));
    assign radius_squared = radius * radius;
    logic in_circle;

    logic piece_in_board;
    assign piece_in_board = (potential_piece_x >= board_x_left && potential_piece_x <= board_x_right
        && potential_piece_y >= board_y_top && potential_piece_y <= board_y_bottom);

    logic [23:0] video;

    pipeline #(.K(3), .SIZE(11)) hcount_pl(.clk_in(clk_in), .rst_in(rst_in), .val_in(hcount_in), .val_out(hcount_p));
    pipeline #(.K(3), .SIZE(10)) vcount_pl(.clk_in(clk_in), .rst_in(rst_in), .val_in(vcount_in), .val_out(vcount_p));
    pipeline #(.K(2), .SIZE($clog2(N)+1)) curr_x_pl(
        .clk_in(clk_in), .rst_in(rst_in), .val_in(curr_x_coord), .val_out(curr_x_coord_p));
    pipeline #(.K(2), .SIZE($clog2(N)+1)) curr_y_pl(
        .clk_in(clk_in), .rst_in(rst_in), .val_in(curr_y_coord), .val_out(curr_y_coord_p));
    pipeline #(.K(2), .SIZE(11)) curr_square_left_x_pl(
        .clk_in(clk_in), .rst_in(rst_in), .val_in(curr_square_left_x), .val_out(curr_square_left_x_p));
    pipeline #(.K(2), .SIZE(10)) curr_square_top_y_pl(
        .clk_in(clk_in), .rst_in(rst_in), .val_in(curr_square_top_y), .val_out(curr_square_top_y_p));

    always_comb begin
        if (!valid_in || !board_boundary_valid) begin
            video = video_in;
        end else begin
            // priority order: solver working, valid/invalid, game state, grid lines
            if (curr_x_coord_p <= 7 && curr_y_coord_p <= 7 && in_circle) begin
                if (potential_piece_valid && curr_y_coord_p == potential_piece_row && curr_x_coord_p == potential_piece_col && piece_in_board && !game_over_in) begin
                    if (solver_working_in) begin
                        video = SOLVING;
                    end else if (move_valid_in) begin
                        video = VALID_COLOR;
                    end else begin
                        video = INVALID_COLOR;
                    end
                end else begin
                    case (board_in[2 * (curr_y_coord_p * N + curr_x_coord_p) +: 2])
                        2'b01: begin 
                            video = WHITE_PIECE; 
                        end 
                        2'b10: begin 
                            video = BLACK_PIECE; 
                        end
                        default: begin
                            // video = GREEN_BG;
                            // make the image slightly greener by decreasing the R, B values a bit
                            video = video_in;
                            if (video[23:16] > GREEN_ADJUST) begin
                                video[23:16] = video[23:16] - GREEN_ADJUST;
                            end else begin
                                video[23:16] = 0;
                            end
                            if (video[7:0] > GREEN_ADJUST) begin
                                video[7:0] = video[7:0] - GREEN_ADJUST;
                            end else begin
                                video[7:0] = 0;
                            end
                        end
                    endcase
                end
            end else begin
                if ((hcount_p == board_x_left && vcount_p >= board_y_top && vcount_p <= board_y_bottom)
                    || (hcount_p == board_x_right && vcount_p >= board_y_top && vcount_p <= board_y_bottom)
                    || (vcount_p == board_y_top && hcount_p >= board_x_left && hcount_p <= board_x_right)
                    || (vcount_p == board_y_bottom && hcount_p >= board_x_left && hcount_p <= board_x_right)) begin
                    video = BROWN_BORDER;
                end else if ((curr_x_coord_p <= 8 && hcount_p == curr_square_left_x_p && vcount_p >= board_y_top && vcount_p <= board_y_bottom) 
                    || (curr_y_coord_p <= 8 && vcount_p == curr_square_top_y && hcount_p >= board_x_left && hcount_p <= board_x_right)) begin
                    video = GRIDLINE;
                end else begin
                    if (hcount_p > board_x_left && hcount_p < board_x_right && vcount_p > board_y_top && vcount_p < board_y_bottom) begin // in board but not a piece or gridline
                        // video = GREEN_BG; // green background
                        // make the image slightly greener by decreasing the R, B values a bit
                        video = video_in;
                        if (video[23:16] > GREEN_ADJUST) begin
                            video[23:16] = video[23:16] - GREEN_ADJUST;
                        end else begin
                            video[23:16] = 0;
                        end
                        if (video[7:0] > GREEN_ADJUST) begin
                            video[7:0] = video[7:0] - GREEN_ADJUST;
                        end else begin
                            video[7:0] = 0;
                        end
                    end else begin
                        video = video_in;
                    end
                end
            end
        end
    end

    // Overlay logic
    always_ff @(posedge clk_in) begin
        video_out <= video;
        circle_x_component_squared <= circle_x_component * circle_x_component;
        circle_y_component_squared <= circle_y_component * circle_y_component;
        in_circle <= (circle_x_component_squared + circle_y_component_squared <= radius_squared);
        // $display("state: %d potential_piece_valid: %d board_boundary_valid: %d", state, potential_piece_valid, board_boundary_valid);
        if (rst_in || tabulate_in) begin
            board_boundary_valid <= 0;
            potential_piece_valid <= 0;
            state <= DEAD;         
        end else begin
            if (potential_piece_valid_in) begin
                potential_piece_row <= potential_piece_row_in;
                potential_piece_col <= potential_piece_col_in;
                potential_piece_x <= potential_piece_x_in;
                potential_piece_y <= potential_piece_y_in;
                potential_piece_valid <= 1;
            end
            if (state == DEAD) begin
                // we should never receive more data when not in the blank period (i think...)
                if (board_boundary_valid_in) begin
                    board_x_left <= board_x_left_in;
                    board_x_right <= board_x_left_in + (x_space_in << 3);
                    board_y_top <= board_y_top_in;
                    board_y_bottom <= board_y_top_in + (y_space_in << 3);;
                    x_space <= x_space_in;
                    y_space <= y_space_in;

                    curr_square_left_x <= board_x_left_in;
                    curr_square_top_y <= board_y_top_in;
                    curr_square_center_x <= (board_x_left_in + board_x_left_in + x_space_in) >> 1;
                    curr_square_center_y <= (board_y_top_in + board_y_top_in + y_space_in) >> 1;

                    curr_x_coord <= 0;
                    curr_y_coord <= 0;

                    radius <= (x_space_in > y_space_in)?((y_space_in - 1 - (y_space_in >> 3)) >> 1):((x_space_in - (x_space_in >> 3)) >> 1);

                    board_boundary_valid <= 1;
                    state <= ALIVE;
                end
            end else begin
                $display("hcount: %d vcount: %d x_space: %d y_space: %d curr_x_coord: %d curr_y_coord: %d curr_square_left_x: %d curr_square_top_y: %d curr_square_center_x: %d curr_square_center_y: %d", 
                    hcount_in, vcount_in, x_space, y_space,
                    curr_x_coord, curr_y_coord, curr_square_left_x, curr_square_top_y, curr_square_center_x, curr_square_center_y);
                $display("in square: %d", ((curr_x_coord <= 7 && hcount_in > curr_square_left_x && hcount_in < curr_square_left_x + x_space) &&
                    (curr_y_coord <= 7 && vcount_in > curr_square_top_y && vcount_in < curr_square_top_y + y_space)));
                $display("circle x com: %d, circle y com: %d, circle x com^2: %d, circle y com^2: %d, radius^2: %d", 
                    circle_x_component, circle_y_component, circle_x_component_squared, circle_y_component_squared, radius_squared);
                if (hcount_in == 1280) begin
                    // reset
                    curr_x_coord <= 0;
                    curr_square_left_x <= board_x_left;
                    curr_square_center_x <= (board_x_left + board_x_left + x_space) >> 1;
                    if (vcount_in + 1 == next_square_top_y && curr_y_coord < 8) begin
                        curr_square_top_y <= next_square_top_y;
                        curr_square_center_y <= (next_square_top_y + next_square_top_y + y_space) >> 1;
                        curr_y_coord <= curr_y_coord + 1;
                    end
                end else if (hcount_in + 1 == next_square_left_x && curr_x_coord < 8) begin
                    curr_square_left_x <= next_square_left_x;
                    curr_square_center_x <= (next_square_left_x + next_square_left_x + x_space) >> 1;
                    curr_x_coord <= curr_x_coord + 1;
                end
            end
        end
    end

endmodule