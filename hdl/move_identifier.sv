`default_nettype none
module move_identifier #(parameter DIM=8)
(
    input wire clk_in,
    input wire rst_in,
    input wire [10:0] x_in,
    input wire [9:0]  y_in,
    // for the center of mass
    input wire valid_piece_in,
    input wire [10:0] min_x_in,
    input wire [9:0] min_y_in,
    input wire [10:0] max_x_in,
    input wire [9:0] max_y_in,
    // for the board pieces
    input wire valid_board_in,

    output logic [$clog2(DIM)-1:0] x_out,
    output logic [$clog2(DIM)-1:0] y_out,
    output logic valid_out
);
    typedef enum logic [1:0] {RECEIVING, COMPUTING} move_id_state_t;
    move_id_state_t state;

    logic [10:0] x;
    logic [9:0] y;

    logic [10:0] min_x;
    logic [9:0] min_y;
    logic [10:0] max_x;
    logic [9:0] max_y;

    logic [$clog2(DIM)-1:0] coord_x;
    logic [$clog2(DIM)-1:0] coord_y;

    logic divide_valid_in;
    logic divide_valid_x, divide_error_x, divide_success_x;
    logic divide_valid_y, divide_error_y, divide_success_y;

    divider divide_x(
        .clk_in(clk_in),
        .rst_in(rst_in),
        .dividend_in((x - min_x) << $clog2(DIM)),
        .divisor_in(max_x - min_x),
        .data_valid_in(divide_valid_in),
        .quotient_out(coord_x),
        .remainder_out(),
        .data_valid_out(divide_valid_x),
        .error_out(divide_error_x),
        .busy_out()
    );

    divider divide_y(
        .clk_in(clk_in),
        .rst_in(rst_in),
        .dividend_in((y - min_y) << $clog2(DIM)),
        .divisor_in(max_y - min_y),
        .data_valid_in(divide_valid_in),
        .quotient_out(coord_y),
        .remainder_out(),
        .data_valid_out(divide_valid_y),
        .error_out(divide_error_y),
        .busy_out()
    );

    logic valid_board, valid_piece;

    always_ff @(posedge clk_in) begin
        if (rst_in) begin
            state <= RECEIVING;
            divide_valid_in <= 0;
            valid_board <= 0;
            valid_piece <= 0;
            valid_out <= 0;
            divide_success_x <= 0;
            divide_success_y <= 0;
        end else begin
            case (state)
                RECEIVING: begin
                    valid_out <= 0;
                    if (valid_board_in) begin
                        valid_board <= 1;
                        min_x <= min_x_in;
                        min_y <= min_y_in;
                        max_x <= max_x_in;
                        max_y <= max_y_in;
                    end
                    if (valid_piece_in) begin
                        valid_piece <= 1;
                        x <= x_in;
                        y <= y_in;
                    end
                    if (valid_board && valid_piece) begin
                        valid_board <= 0;
                        valid_piece <= 0;
                        state <= COMPUTING;
                        divide_valid_in <= 1;
                    end
                end
                COMPUTING: begin
                    divide_valid_in <= 0;
                    if (divide_valid_x) begin
                        divide_success_x <= 1;
                    end
                    if (divide_valid_y) begin
                        divide_success_y <= 1;
                    end
                    if (divide_success_x && divide_success_y) begin
                        if (!divide_error_x && !divide_error_y) begin
                            x_out <= coord_x;
                            y_out <= coord_y;
                            valid_out <= 1;
                        end
                            divide_success_x <= 0;
                            divide_success_y <= 0;
                        state <= RECEIVING;
                    end
                end
            endcase
        end
    end
endmodule
`default_nettype wire