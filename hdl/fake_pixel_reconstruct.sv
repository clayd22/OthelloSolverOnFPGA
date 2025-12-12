`timescale 1ns / 1ps
`default_nettype none

// THE FAKE CAMERA
module fake_pixel_reconstruct #(
    parameter HCOUNT_WIDTH = 11,
    parameter VCOUNT_WIDTH = 10
)(
    input wire                                       clk_in,
    input wire                                       rst_in,
    input wire                                       camera_pclk_in,
    input wire                                       camera_hs_in,
    input wire                                       camera_vs_in,
    input wire [7:0]                             camera_data_in,
    output logic                                     pixel_valid_out,
    output logic [HCOUNT_WIDTH-1:0] pixel_hcount_out,
    output logic [VCOUNT_WIDTH-1:0] pixel_vcount_out,
    output logic [15:0]                          pixel_data_out
);

  // simulating a camera looking at a pretty unrealistic scene

    logic [HCOUNT_WIDTH-1:0]             hcount;
    logic [VCOUNT_WIDTH-1:0]       vcount;

  localparam                     MAX_HCOUNT = 1280;
  localparam                     HSYNC_SIM  = 480;
  localparam                     MAX_VCOUNT = 720;
  localparam                     VSYNC_SIM = 80;

  logic [1:0]                    cycle_count;
  logic [9:0]                    frame_count;

  logic [7:0]                    red,green,blue;

  always_ff @(posedge clk_in) begin
    if (rst_in) begin
      cycle_count <= 2'b0;
      hcount      <= 0;
      vcount      <= 0;
      frame_count <= 0;
    end else begin
      cycle_count <= cycle_count + 1;
      if (cycle_count == 2'b00) begin
        
        if (hcount < MAX_HCOUNT && vcount < MAX_VCOUNT) begin
          pixel_valid_out  <= 1;
          pixel_hcount_out <= hcount;
          pixel_vcount_out <= vcount;
          pixel_data_out <= {red[7:3],green[7:2],blue[7:3]};
        end else begin
          pixel_valid_out <= 0;
        end

        if (hcount == MAX_HCOUNT+HSYNC_SIM-1) begin
          if (vcount == MAX_VCOUNT+VSYNC_SIM-1) begin
            hcount <= 0;
            vcount <= 0;
            frame_count <= frame_count + 1;
          end else begin
            hcount <= 0;
            vcount <= vcount + 1;
          end
        end else begin
          hcount <= hcount + 1;
        end
        
      end else begin
        pixel_valid_out <= 0;
      end
    end
  end

  localparam SPRITE_SIZE = 64;
  localparam SCREEN_WIDTH = 1280;
  localparam SCREEN_HEIGHT = 720;
  localparam SPRITE_X_MIN = 200;
  localparam SPRITE_X_MAX = 1080;
  localparam SPRITE_Y_MIN = 150;
  localparam SPRITE_Y_MAX = 570;

  logic [VCOUNT_WIDTH-1:0] sprite_y;
  logic [HCOUNT_WIDTH-1:0] sprite_x;

  logic [4:0] random_offset_x;
  logic [4:0] random_offset_y;

  always_comb begin
      
      random_offset_x = (frame_count[9] == 1'b0)?frame_count[8:4]:(3-frame_count[8:4]);
      random_offset_y = (frame_count[9] == 1'b0)?frame_count[7:3]:(3-frame_count[7:3]);

      sprite_x = (frame_count[9] == 1'b0) 
                   ? ((300 + frame_count[8:0]) <= SPRITE_X_MAX 
                       ? (300 + frame_count[8:0]) 
                       : SPRITE_X_MAX)
                   : ((980 - frame_count[8:0]) >= SPRITE_X_MIN 
                       ? (980 - frame_count[8:0]) 
                       : SPRITE_X_MIN);

      sprite_y = (frame_count[9] == 1'b0)
                   ? ((frame_count[8] == 1'b0)
                       ? ((200 + frame_count[7:0]) <= SPRITE_Y_MAX 
                           ? (200 + frame_count[7:0]) 
                           : SPRITE_Y_MIN)
                       : ((500 - frame_count[7:0]) >= SPRITE_Y_MIN 
                           ? (500 - frame_count[7:0]) 
                           : SPRITE_Y_MAX))
                   : ((frame_count[8] == 1'b0)
                       ? ((360 - frame_count[7:0]) >= SPRITE_Y_MIN 
                           ? (360 - frame_count[7:0]) 
                           : SPRITE_Y_MAX)
                       : ((100 + frame_count[7:0]) <= SPRITE_Y_MAX 
                           ? (100 + frame_count[7:0]) 
                           : SPRITE_Y_MIN));

      red   = {(hcount[4:0] + vcount[4:0]), 2'b0};
      green = red;
      blue  = red;

      if (hcount >= sprite_x && hcount < sprite_x + SPRITE_SIZE &&
          vcount >= sprite_y && vcount < sprite_y + SPRITE_SIZE) begin
          red      = 8'he0;
          green    = 8'h40;
          blue     = 8'h80;
      end

      if ((hcount >= 30 + random_offset_x && hcount < SPRITE_SIZE + random_offset_x + 30 && vcount >= 30 + random_offset_y && vcount < 30 + SPRITE_SIZE + random_offset_y) || 
          (hcount >= SCREEN_WIDTH - SPRITE_SIZE - random_offset_x - 30 && hcount < SCREEN_WIDTH - random_offset_x - 30 && vcount >= 30 + random_offset_y && vcount < 30 + SPRITE_SIZE + random_offset_y) || 
          (hcount >= 30 + random_offset_x && hcount < SPRITE_SIZE + random_offset_x + 30 && vcount >= SCREEN_HEIGHT - SPRITE_SIZE - random_offset_y - 30 && vcount < SCREEN_HEIGHT - random_offset_y - 30) || 
          (hcount >= SCREEN_WIDTH - SPRITE_SIZE - random_offset_x - 30 && hcount < SCREEN_WIDTH - random_offset_x - 30 && vcount >= SCREEN_HEIGHT - SPRITE_SIZE - random_offset_y - 30 && vcount < SCREEN_HEIGHT - random_offset_y - 30)) begin 
          red   = 8'h10;
          green = 8'he0;
          blue  = 8'h20;
      end
  end

  

endmodule

`default_nettype wire