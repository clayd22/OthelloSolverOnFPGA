`timescale 1ns / 1ps
`default_nettype none

`ifdef SYNTHESIS
`define FPATH(X) `"X`"
`else /* ! SYNTHESIS */
`define FPATH(X) `"../../data/X`"
`endif  /* ! SYNTHESIS */

// overlay it over the overlay module, project sprites for scores and game over
module sprite_module #(parameter N = 8)
(
    input wire clk_in,
    input wire rst_in,
    input wire [10:0] hcount_in,
    input wire [9:0] vcount_in,
    input wire valid_in,
    input wire tabulate_in,
    input wire [23:0] video_in,
    input wire [$clog2(N*N):0]  white_score_in,
    input wire [$clog2(N*N):0]  black_score_in,
    input wire game_over_in,
    output logic [23:0] video_out
);
    localparam WIDTH = 1280;
    localparam HEIGHT = 720;

    localparam NUM_DIGITS = 65;
    localparam DIGIT_SPRITE_WIDTH = 192;
    localparam DIGIT_SPRITE_HEIGHT = 96;
    localparam DIGIT_RAM_DEPTH = DIGIT_SPRITE_WIDTH * DIGIT_SPRITE_HEIGHT * NUM_DIGITS;

    localparam MSGS = 2;
    localparam GAME_OVER_WIDTH = 700;
    localparam GAME_OVER_HEIGHT = 220;
    localparam GAME_OVER_RAM_DEPTH = GAME_OVER_WIDTH * GAME_OVER_HEIGHT * MSGS;
    localparam GAME_OVER_VERT_SHIFT = 50;

    logic [$clog2(NUM_DIGITS)-1:0] addr_digit [1:0];
    logic [$clog2(DIGIT_RAM_DEPTH)-1:0] digit_bram_addr;
    logic digit_content;
    logic in_range, game_in_range;

    logic [$clog2(GAME_OVER_RAM_DEPTH)-1:0] game_over_addr;
    logic game_over_content;

    logic [$clog2(N*N):0] white_score, black_score;
    logic [$clog2(N*N):0] score [1:0];
    assign score[0] = white_score;
    assign score[1] = black_score;
    logic in_white_disp;

    always_comb begin
        video_out = video_in;
        if (valid_in) begin
            if (game_over_in && game_over_content) begin
                video_out = (white_score_in < black_score_in)?24'h00ff00:24'hff0000;
            end else if (in_range && digit_content) begin    
                video_out = (in_white_disp)?24'hffffff:24'h000000;
            end
        end
    end

    assign addr_digit[0] = score[0];
    assign addr_digit[1] = score[1];

    always_ff @(posedge clk_in) begin
        if(rst_in) begin
            in_range <= 0;
            game_in_range <= 0;
            white_score <= 0;
            black_score <= 0;
            digit_bram_addr <= 0;
            in_white_disp <= 0;
        end else begin
            if (tabulate_in) begin
                white_score <= white_score_in;
                black_score <= black_score_in;
            end
            in_range <= (hcount_in >= WIDTH / 2 - DIGIT_SPRITE_WIDTH && hcount_in < WIDTH / 2 + DIGIT_SPRITE_WIDTH && vcount_in <= DIGIT_SPRITE_HEIGHT);
            if (hcount_in >= WIDTH/2 - DIGIT_SPRITE_WIDTH - 1 && hcount_in < WIDTH/2) begin
                digit_bram_addr <= (vcount_in*DIGIT_SPRITE_WIDTH + addr_digit[0]*DIGIT_SPRITE_WIDTH*DIGIT_SPRITE_HEIGHT) + (hcount_in - (WIDTH / 2 - DIGIT_SPRITE_WIDTH));
                in_white_disp <= 1;
            end else if (hcount_in >= WIDTH/2 && hcount_in < WIDTH/2 + DIGIT_SPRITE_WIDTH) begin
                digit_bram_addr <= (vcount_in*DIGIT_SPRITE_WIDTH + addr_digit[1]*DIGIT_SPRITE_WIDTH*DIGIT_SPRITE_HEIGHT) + (hcount_in - WIDTH / 2);
                in_white_disp <= 0;
            end
            game_in_range <= ((hcount_in >= WIDTH/2 - GAME_OVER_WIDTH/2) && (hcount_in < WIDTH/2 + GAME_OVER_WIDTH/2) && (vcount_in >= HEIGHT - GAME_OVER_HEIGHT - GAME_OVER_VERT_SHIFT) && (vcount_in < HEIGHT - GAME_OVER_VERT_SHIFT));
            game_over_addr <= (vcount_in - (HEIGHT - GAME_OVER_HEIGHT - GAME_OVER_VERT_SHIFT)) * GAME_OVER_WIDTH + ((black_score > white_score)?0:(GAME_OVER_WIDTH * GAME_OVER_HEIGHT)) + (hcount_in - (WIDTH/2 - GAME_OVER_WIDTH/2));
        end
    end


    xilinx_single_port_ram_read_first
    #(
        .RAM_WIDTH(1),
        .RAM_DEPTH(DIGIT_RAM_DEPTH),
        .RAM_PERFORMANCE("HIGH_PERFORMANCE"),
        .INIT_FILE(`FPATH(digit_column.mem))
    ) digits
      (
        .addra(digit_bram_addr),
        .dina(1'b0),
        .clka(clk_in),
        .wea(1'b0),
        .ena(in_range),
        .rsta(rst_in),
        .regcea(1'b1),
        .douta(digit_content)
    );

    xilinx_single_port_ram_read_first
    #(
        .RAM_WIDTH(1),
        .RAM_DEPTH(GAME_OVER_RAM_DEPTH),
        .RAM_PERFORMANCE("HIGH_PERFORMANCE"),
        .INIT_FILE(`FPATH(game_over.mem))
    ) game_over
      (
        .addra(game_over_addr),
        .dina(1'b0),
        .clka(clk_in),
        .wea(1'b0),
        .ena(game_in_range),
        .rsta(rst_in),
        .regcea(1'b1),
        .douta(game_over_content)
    );

endmodule

`default_nettype wire