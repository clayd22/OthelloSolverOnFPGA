`default_nettype none
module k_means_4_center_of_mass #(parameter THRESHOLD_X=4, parameter THRESHOLD_Y=2, parameter THRESHOLD=3,
    parameter WIDTH=1270, parameter HEIGHT=720)
(
    input wire clk_in,
    input wire rst_in,
    input wire [10:0] x_in,
    input wire [9:0]  y_in,
    // assume valid_in goes high along with when x_in changes
    input wire valid_in,
    input wire tabulate_in,
    // should be parameterizable, but whatever, hardcoding for now
    output logic [3:0][10:0] x_out,
    output logic [3:0][9:0] y_out,
    // high when re-computing centers
    output logic processing_out,
    output logic valid_out
);
// the idea is to process pixels in a stream, and correlate them to a class initially
// keep a running sum of the points in a class, as well as points belonging to a class
// once tabulate_in hits (new frame), compute the new com for each corner, and compare
// to old regions, if within threshold after THRESHOLD amount of frames, send that out
// some inspiration from https://courses.cs.washington.edu/courses/cse591n/07wi/papers/lavenier00fpga.pdf
    localparam SCREEN_AREA = WIDTH * HEIGHT;
    localparam WIDTH_BITS = $clog2(WIDTH) - 1;
    localparam HEIGHT_BITS = $clog2(HEIGHT) - 1;
    localparam X_START = WIDTH / 32;
    localparam Y_START = HEIGHT / 32;

    typedef enum logic [2:0] {STREAMING, COMPUTING, DONE} state_t;

    state_t state;

    logic [WIDTH_BITS:0] centers_x[3:0];
    logic [HEIGHT_BITS:0] centers_y[3:0];

    logic [$clog2(THRESHOLD)-1:0] consistent;
    localparam RESET_LIMIT = 60;
    logic [$clog2(RESET_LIMIT):0] invalid;

    logic [31:0] sum_x[3:0];
    logic [31:0] sum_y[3:0];
    logic [$clog2(SCREEN_AREA)-1:0] count[3:0];

    // 2 stage pipeline - multiply and take the min (and figure out which index) to adjust
    logic valid_data_point;
    logic valid_data_point_p;
    logic [WIDTH_BITS:0] valid_data_x;
    logic [WIDTH_BITS:0] valid_data_x_p;
    logic [HEIGHT_BITS:0] valid_data_y;
    logic [HEIGHT_BITS:0] valid_data_y_p;
    logic [1:0] best_idx;

    assign valid_data_point = valid_in;
    pipeline #(.K(1), .SIZE(1)) valid_data_point_pipeline(
        .clk_in(clk_in), 
        .rst_in(rst_in),
        .val_in (valid_data_point),
        .val_out(valid_data_point_p));

    assign valid_data_x = x_in;
    assign valid_data_y = y_in;
    pipeline #(.K(1), .SIZE(11)) valid_data_x_pipeline(
        .clk_in(clk_in), 
        .rst_in(rst_in),
        .val_in (valid_data_x),
        .val_out(valid_data_x_p));

    pipeline #(.K(1), .SIZE(10)) valid_data_y_pipeline(
        .clk_in(clk_in), 
        .rst_in(rst_in),
        .val_in (valid_data_y),
        .val_out(valid_data_y_p));

    generate
        for (genvar i = 0; i < 4; i = i + 1) begin : euclidean_distance
            // i think 20 bits is needed for max - 1269 * 719, 1 more bit for times 2
            logic [20:0] distance;
            logic [WIDTH_BITS:0] x_diff;
            logic [HEIGHT_BITS:0] y_diff;

            always_comb begin
                x_diff = (x_in > centers_x[i] ? (x_in - centers_x[i]):(centers_x[i] - x_in));
                y_diff = (y_in > centers_y[i] ? (y_in - centers_y[i]):(centers_y[i] - y_in));
            end

            always_ff @(posedge clk_in) begin
                // $display("valid: %b x_diff: %d y_diff: %d distance: %d\n", valid_data_point_p, valid_data_x_p, valid_data_y_p, distance);
                distance <= (x_diff * x_diff) + (y_diff * y_diff);
            end
        end
    endgenerate

    // always combinationally compute best idx
    find_min_idx #(.WIDTH(20)) best_centroid(
        .a(euclidean_distance[0].distance),
        .b(euclidean_distance[1].distance),
        .c(euclidean_distance[2].distance),
        .d(euclidean_distance[3].distance),
        .min_idx(best_idx));

    logic [3:0] divide_valid_in;
    logic [3:0] divide_valid_x, divide_error_x;
    logic [3:0] divide_valid_y, divide_error_y;
    logic [3:0] divide_x_done, divide_y_done, divide_done;
    logic [3:0] divide_x_error, divide_y_error, divide_error;
    logic divide_rst_done_and_error;
    logic [WIDTH_BITS:0] com_x [3:0];
    logic [HEIGHT_BITS:0] com_y [3:0];

    logic [WIDTH_BITS:0] diff_x [3:0];
    logic [HEIGHT_BITS:0] diff_y [3:0];

    generate
        for (genvar i = 0; i < 4; i++)begin : dividers
            divider divide_x(
                .clk_in(clk_in),
                .rst_in(rst_in),
                .dividend_in(sum_x[i]),
                .divisor_in(count[i]),
                .data_valid_in(divide_valid_in[i]),
                .quotient_out(com_x[i]),
                .remainder_out(),
                .data_valid_out(divide_valid_x[i]),
                .error_out(divide_error_x[i]),
                .busy_out()
            );
            divider divide_y(
                .clk_in(clk_in),
                .rst_in(rst_in),
                .dividend_in(sum_y[i]),
                .divisor_in(count[i]),
                .data_valid_in(divide_valid_in[i]),
                .quotient_out(com_y[i]),
                .remainder_out(),
                .data_valid_out(divide_valid_y[i]),
                .error_out(divide_error_y[i]),
                .busy_out()
            );

            assign divide_done[i] = divide_x_done[i] & divide_y_done[i];
            assign divide_error[i] = divide_x_error[i] | divide_y_error[i];

            assign diff_x[i] = (com_x[i] > centers_x[i])?(com_x[i] - centers_x[i]):(centers_x[i] - com_x[i]);
            assign diff_y[i] = (com_y[i] > centers_y[i])?(com_y[i] - centers_y[i]):(centers_y[i] - com_y[i]);

            always_ff @(posedge clk_in) begin
                // rst or new valid input
                if (rst_in || divide_rst_done_and_error) begin
                    divide_x_done[i] <= 0;
                    divide_y_done[i] <= 0;
                    divide_x_error[i] <= 0;
                    divide_y_error[i] <= 0;
                end else begin
                    if (divide_valid_x[i]) begin
                        divide_x_done[i] <= 1;
                    end
                    if (divide_valid_y[i]) begin
                        divide_y_done[i] <= 1;
                    end
                    if (divide_error_x[i]) begin
                        divide_x_error[i] <= 1;
                    end
                    if (divide_error_y[i]) begin
                        divide_y_error[i] <= 1;
                    end
                end
            end
        end
    endgenerate

    logic divide_finished; 
    logic divide_errored;
    assign divide_finished = (divide_done[0] & divide_done[1] 
        & divide_done[2] & divide_done[3]);
    assign divide_errored = (divide_error[0] | divide_error[1] 
        | divide_error[2] | divide_error[3]);

    always_ff @(posedge clk_in) begin
        // idk, for now, place at 1/32nd from corners
        if (rst_in) begin
            centers_x[0] <= X_START;
            centers_y[0] <= Y_START;
            centers_x[1] <= WIDTH - X_START;
            centers_y[1] <= Y_START;
            centers_x[2] <= X_START;
            centers_y[2] <= HEIGHT - Y_START;
            centers_x[3] <= WIDTH - X_START;
            centers_y[3] <= HEIGHT - Y_START;

            consistent <= 0;

            invalid <= 0;

            divide_rst_done_and_error <= 0;

            for (integer i = 0; i < 4; i++) begin
                sum_x[i] <= 0;
                sum_y[i] <= 0;
                count[i] <= 0;
                divide_valid_in[i] <= 0;
            end

            valid_out <= 0;
            processing_out <= 0;
            state <= STREAMING;
        end else begin
            case (state)
                STREAMING: begin
                    // if valid_in handled elsewhere up there
                    if (tabulate_in) begin
                        processing_out <= 1;
                        state <= COMPUTING;
                        // kick off the dividers
                        for (integer i = 0; i < 4; i++) begin
                            divide_valid_in[i] <= 1;
                        end
                    end
                    if (valid_data_point_p) begin
                        // split into case to avoid variadic indexing
                        case (best_idx)
                            0: begin
                                sum_x[0] <= sum_x[0] + valid_data_x_p;
                                sum_y[0] <= sum_y[0] + valid_data_y_p;
                                count[0] <= count[0] + 1;
                                end 
                            1: begin
                                sum_x[1] <= sum_x[1] + valid_data_x_p;
                                sum_y[1] <= sum_y[1] + valid_data_y_p;
                                count[1] <= count[1] + 1;
                                end
                            2: begin
                                sum_x[2] <= sum_x[2] + valid_data_x_p;
                                sum_y[2] <= sum_y[2] + valid_data_y_p;
                                count[2] <= count[2] + 1;
                                end
                            3: begin
                                sum_x[3] <= sum_x[3] + valid_data_x_p;
                                sum_y[3] <= sum_y[3] + valid_data_y_p;
                                count[3] <= count[3] + 1;
                                end
                        endcase
                    end
                end
                COMPUTING: begin
                    // we're gonna lose one point (1269, 719) because of pipeline but who cares
                    for (integer i = 0; i < 4; i++) begin
                        $display("division inputs: %d %d %d\n", sum_x[i], sum_y[i], count[i]);
                        divide_valid_in[i] <= 0;
                    end
                    if (divide_finished) begin
                        if (divide_errored) begin
                            // if 0 points identified, go back to 0
                            consistent <= 0;
                            invalid <= invalid + 1;
                        end else begin
                            for (integer i = 0; i < 4; i++) begin
                                $display("new com %d: %d %d\n", i, com_x[i], com_y[i]);
                                centers_x[i] <= com_x[i];
                                centers_y[i] <= com_y[i];
                            end
                            $display("changes (%d): (%d,  %d) (%d, %d) (%d, %d) (%d, %d)\n", consistent,
                                diff_x[0], diff_x[1], 
                                diff_x[2], diff_x[3],
                                diff_y[0], diff_y[1], 
                                diff_y[2], diff_y[3]);
                            if ((diff_x[0] > THRESHOLD_X) | (diff_x[1] > THRESHOLD_X) 
                                | (diff_x[2] > THRESHOLD_X) | (diff_x[3] > THRESHOLD_X)
                                | (diff_y[0] > THRESHOLD_Y) | (diff_y[1] > THRESHOLD_Y)
                                | (diff_y[2] > THRESHOLD_Y) | (diff_y[3] > THRESHOLD_Y)) begin
                                consistent <= 0;
                                invalid <= invalid + 1;
                            end else begin
                                consistent <= (consistent >= THRESHOLD)?consistent:(consistent + 1);
                                invalid <= 0;
                                if (consistent >= THRESHOLD) begin
                                    for (integer i = 0; i < 4; i++) begin
                                        x_out[i] <= com_x[i];
                                        y_out[i] <= com_y[i];
                                    end
                                    valid_out <= 1;
                                end
                            end
                        end
                        processing_out <= 0;
                        divide_rst_done_and_error <= 1;
                        state <= DONE;
                    end
                end
                DONE: begin
                    valid_out <= 0;
                    divide_rst_done_and_error <= 0;

                    for (integer i = 0; i < 4; i++) begin
                        sum_x[i] <= 0;
                        sum_y[i] <= 0;
                        count[i] <= 0;
                        divide_valid_in[i] <= 0;
                    end

                    if (invalid == RESET_LIMIT) begin
                        invalid <= 0;
                        centers_x[0] <= X_START;
                        centers_y[0] <= Y_START;
                        centers_x[1] <= WIDTH - X_START;
                        centers_y[1] <= Y_START;
                        centers_x[2] <= X_START;
                        centers_y[2] <= HEIGHT - Y_START;
                        centers_x[3] <= WIDTH - X_START;
                        centers_y[3] <= HEIGHT - Y_START;
                    end

                    state <= STREAMING;
                end
            endcase
        end
    end
endmodule

module find_min_idx#(parameter WIDTH=20)
(
    input  wire [WIDTH:0] a, 
    input  wire [WIDTH:0] b, 
    input  wire [WIDTH:0] c, 
    input  wire [WIDTH:0] d,
    output logic [1:0] min_idx
);

    assign min_idx = (a < b) ? ((a < c) ? ((a < d) ? 0 : 3) : ((c < d) ? 2 : 3))
                                : ((b < c) ? ((b < d) ? 1 : 3) : ((c < d) ? 2 : 3));

endmodule

`default_nettype wire