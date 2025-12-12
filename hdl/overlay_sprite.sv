// module overlay_sprite (
//     input  logic          clk,
//     input  logic          reset,

//     // Video input signals
//     input  logic [23:0]   video_in_data,    // 24-bit RGB video input
//     input  logic          video_in_valid,
//     input  logic          video_in_hsync,
//     input  logic          video_in_vsync,

//     // Video output signals
//     output logic [23:0]   video_out_data,   // 24-bit RGB video output
//     output logic          video_out_valid,
//     output logic          video_out_hsync,
//     output logic          video_out_vsync,

//     // Game state inputs
//     input  logic [N_PIECES-1:0]   game_state,    // Active pieces bitmap
//     input  logic                  valid_move,

//     // Board dimensions
//     input  logic [11:0]   board_x_left,
//     input  logic [11:0]   board_x_right,
//     input  logic [10:0]   board_y_top,
//     input  logic [10:0]   board_y_bottom,

//     input  logic [3:0]    piece_x [N_PIECES-1:0], // Assuming an 8x8 board
//     input  logic [3:0]    piece_y [N_PIECES-1:0]
// );

//     // Parameters
//     parameter N           = 8;               // board size
//     parameter SPRITE_WIDTH = 32;             // Sprite width in pixels
//     parameter SPRITE_HEIGHT = 32;            // Sprite height in pixels
//     parameter N_PIECES    = 32;

//     // Internal signals
//     logic [11:0] x_counter;
//     logic [11:0] y_counter;
//     logic [11:0] video_center_x [N_PIECES-1:0];
//     logic [11:0] video_center_y [N_PIECES-1:0];
//     logic [11:0] cell_width;
//     logic [11:0] cell_height;
//     logic video_in_hsync_prev, video_in_vsync_prev;

//     // Pixel counter
//     always_ff @(posedge clk) begin
//         if (reset) begin
//             x_counter <= 12'd0;
//             y_counter <= 12'd0;
//             video_in_hsync_prev <= 1'b0;
//             video_in_vsync_prev <= 1'b0;
//         end else begin
//             video_in_hsync_prev <= video_in_hsync;
//             video_in_vsync_prev <= video_in_vsync;
//             if (video_in_valid) begin
//                 x_counter <= x_counter + 12'd1;
//             end
//             if (video_in_hsync && !video_in_hsync_prev) begin
//                 x_counter <= 12'd0;
//                 y_counter <= y_counter + 12'd1;
//             end
//             if (video_in_vsync && !video_in_vsync_prev) begin
//                 y_counter <= 12'd0;
//             end
//         end
//     end

//     // Calculate cell width and height
//     assign cell_width  = (board_x_right - board_x_left + 1) / N;
//     assign cell_height = (board_y_bottom - board_y_top + 1) / N;

//     // Calculate sprite positions
//     genvar i;
//     generate
//         for (i = 0; i < N_PIECES; i = i + 1) begin
//             always_comb begin
//                 video_center_x[i] = board_x_left + (piece_x[i] * cell_width) + (cell_width / 2) - (SPRITE_WIDTH / 2);
//                 video_center_y[i] = board_y_top  + (piece_y[i] * cell_height) + (cell_height / 2) - (SPRITE_HEIGHT / 2);
//             end
//         end
//     endgenerate

//     // sprites
//     logic [23:0] sprite_pixel_data [N_PIECES-1:0];
//     logic sprite_pixel_valid [N_PIECES-1:0];


//     generate
//         for (i = 0; i < N_PIECES; i = i + 1) begin : sprite_instances
//             if (game_state[i]) begin
//                 sprite_module #(
//                     .SPRITE_WIDTH(SPRITE_WIDTH),
//                     .SPRITE_HEIGHT(SPRITE_HEIGHT)
//                 ) sprite_inst (
//                     .clk(clk),
//                     .reset(reset),
//                     .x_in(video_center_x[i]),
//                     .y_in(video_center_y[i]),
//                     .hcount_in(x_counter),
//                     .vcount_in(y_counter),
//                     .pixel_out(sprite_pixel_data[i]),
//                     .pixel_valid(sprite_pixel_valid[i])
//                 );
//             end else begin
//                 assign sprite_pixel_data[i] = 24'd0;
//                 assign sprite_pixel_valid[i] = 1'b0;
//             end
//         end
//     endgenerate

//     logic [23:0] combined_sprite_data;
//     logic sprite_overlayed;

//     always_comb begin
//         combined_sprite_data = video_in_data;
//         sprite_overlayed = 1'b0;

//         for (int j = 0; j < N_PIECES; j++) begin
//             if (sprite_pixel_valid[j]) begin
//                 combined_sprite_data = sprite_pixel_data[j];
//                 sprite_overlayed = 1'b1;
//                 break;
//             end
//         end
//     end

//     always_ff @(posedge clk) begin
//         if (reset) begin
//             video_out_data <= 24'd0;
//         end else if (video_in_valid) begin
//             video_out_data <= combined_sprite_data;
//         end
//     end

//     assign video_out_valid = video_in_valid;
//     assign video_out_hsync = video_in_hsync;
//     assign video_out_vsync = video_in_vsync;

// endmodule
