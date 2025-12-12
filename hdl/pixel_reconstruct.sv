// `timescale 1ns / 1ps
// `default_nettype none

module pixel_reconstruct
    #(
        parameter HCOUNT_WIDTH = 11,
        parameter VCOUNT_WIDTH = 10
    )
    (
        input wire clk_in,
        input wire rst_in,
        input wire camera_pclk_in,
        input wire camera_hs_in,
        input wire camera_vs_in,
        input wire [7:0] camera_data_in,
        output logic pixel_valid_out,
        output logic [HCOUNT_WIDTH-1:0] pixel_hcount_out,
        output logic [VCOUNT_WIDTH-1:0] pixel_vcount_out,
        output logic [15:0] pixel_data_out
    );

    // your code here! and here's a handful of logics that you may find helpful to utilize.
     
    // previous value of PCLK
    logic pclk_prev;

    // can be assigned combinationally:
    //  true when pclk transitions from 0 to 1
    logic camera_sample_valid;
    assign camera_sample_valid = camera_pclk_in && !pclk_prev;

    // previous value of camera data, from last valid sample!
    // should NOT update on every cycle of clk_in, only
    // when samples are valid.
    logic last_sampled_hs, last_sampled_vs;
    logic [7:0] last_sampled_data;

    // flag indicating whether the last byte has been transmitted or not.
    logic half_pixel_ready;

    always_ff@(posedge clk_in) begin
            if (rst_in) begin
                pclk_prev <= 0;
                last_sampled_hs <= 0;
                last_sampled_vs <= 0;
                pixel_valid_out <= 0;
                pixel_hcount_out <= -1;
                pixel_vcount_out <= 0;
                pixel_data_out <= 0;
                half_pixel_ready <= 0;
            end else begin
                // update previous values
                pclk_prev <= camera_pclk_in;
                // should only be high for single cycle
                pixel_valid_out <= camera_hs_in && camera_vs_in && half_pixel_ready && camera_sample_valid;
                // if on camera clock
                if (camera_sample_valid) begin
                    last_sampled_hs <= camera_hs_in;
                    last_sampled_vs <= camera_vs_in;
                    // valid pixel data
                    if (camera_hs_in && camera_vs_in) begin
                        if (half_pixel_ready) begin
                            pixel_data_out <= {pixel_data_out[15:8], camera_data_in};
                            half_pixel_ready <= 0;
                            pixel_hcount_out <= pixel_hcount_out + 1;
                        end else begin
                            pixel_data_out <= {camera_data_in, 8'b0};
                            half_pixel_ready <= 1;
                        end
                    end else begin
                        half_pixel_ready <= 0;
                        // hsync go from high to low means next row, but this gets ignored if vsync is low
                        if (!camera_hs_in && last_sampled_hs && camera_vs_in) begin
                            pixel_hcount_out <= -1;
                            pixel_vcount_out <= pixel_vcount_out + 1;
                        end
                        // vs go from high to low means next frame
                        if (!camera_vs_in && last_sampled_vs) begin
                            pixel_hcount_out <= -1;
                            pixel_vcount_out <= 0;
                        end
                    end
                end
            end
    end

endmodule

// `default_nettype wire