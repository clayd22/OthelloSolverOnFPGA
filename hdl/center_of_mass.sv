`default_nettype none
module center_of_mass (
    input wire clk_in,
    input wire rst_in,
    input wire [10:0] x_in,
    input wire [9:0]  y_in,
    input wire valid_in,
    input wire tabulate_in,
    output logic [10:0] x_out,
    output logic [9:0] y_out,
    output logic valid_out
);
    typedef enum logic [2:0] {COUNTING, DIVIDING, DONE} com_state_t;
    com_state_t state;

    logic [31:0] valid_x_sum;
    logic [31:0] valid_y_sum;
    logic [31:0] pixels_seen;

    logic [31:0] com_x;
    logic [31:0] com_y;

    logic divide_valid_in;
    logic divide_valid_x, divide_busy_x, divide_error_x, seen_valid_x;
    logic divide_valid_y, divide_busy_y, divide_error_y, seen_valid_y;

    divider divide_x(
        .clk_in(clk_in),
        .rst_in(rst_in),
        .dividend_in(valid_x_sum),
        .divisor_in(pixels_seen),
        .data_valid_in(divide_valid_in),
        .quotient_out(com_x),
        .remainder_out(),
        .data_valid_out(divide_valid_x),
        .error_out(divide_error_x),
        .busy_out(divide_busy_x)
    );

    assign x_out = com_x[10:0];

    divider divide_y(
        .clk_in(clk_in),
        .rst_in(rst_in),
        .dividend_in(valid_y_sum),
        .divisor_in(pixels_seen),
        .data_valid_in(divide_valid_in),
        .quotient_out(com_y),
        .remainder_out(),
        .data_valid_out(divide_valid_y),
        .error_out(divide_error_y),
        .busy_out(divide_busy_y)
    );
    assign y_out = com_y[9:0];

    always_ff @(posedge clk_in) begin
        if (rst_in || state == DONE) begin
            valid_x_sum <= 0;
            valid_y_sum <= 0;
            pixels_seen <= 0;
            state <= COUNTING;
            valid_out <= 0;
            divide_valid_in <= 0;
            seen_valid_x <= 0;
            seen_valid_y <= 0;
        end else begin
            case (state)
                COUNTING: begin
                    if (tabulate_in) begin
                        divide_valid_in <= 1;
                        state <= DIVIDING;
                    end else if (valid_in) begin
                        valid_x_sum <= valid_x_sum + x_in;
                        valid_y_sum <= valid_y_sum + y_in;
                        pixels_seen <= pixels_seen + 1;
                    end
                end
                DIVIDING: begin
                    divide_valid_in <= 0;
                    if (divide_valid_x) begin
                        seen_valid_x <= 1;
                    end
                    if (divide_valid_y) begin
                        seen_valid_y <= 1;
                    end
                    // if both not busy, then check
                    if (seen_valid_x && seen_valid_y) begin
                        // $display("%d %d", divide_error_x, divide_error_y);
                        if (!divide_error_x && !divide_error_y) begin
                            valid_out <= 1;
                        end
                        state <= DONE;
                    end
                end
            endcase
        end
    end
endmodule
`default_nettype wire