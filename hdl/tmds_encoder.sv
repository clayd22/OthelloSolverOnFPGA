// `timescale 1ns / 1ps
// `default_nettype none // prevents system from inferring an undeclared logic (good practice)
 
module tmds_encoder(
    input wire clk_in,
    input wire rst_in,
    input wire [7:0] data_in,  // video data (red, green or blue)
    input wire [1:0] control_in, //for blue set to {vs,hs}, else will be 0
    input wire ve_in,  // video data enable, to choose between control or video signal
    output logic [9:0] tmds_out
);

    logic [8:0] q_m;
    logic [4:0] tally;
    logic [4:0] count_ones;
    logic [4:0] count_zeroes;

    tm_choice mtm(
        .data_in(data_in),
        .qm_out(q_m));

    always_comb begin
        count_ones = $countones(q_m[7:0]);
        count_zeroes = 8 - count_ones;
    end

    always_ff @(posedge clk_in) begin
        if (rst_in) begin
            tmds_out <= 0;
            tally <= 0;
        end else if (!ve_in) begin
            case (control_in)    
                2'b00: tmds_out <= 10'b1101010100;
                2'b01: tmds_out <= 10'b0010101011;
                2'b10: tmds_out <= 10'b0101010100;
                2'b11: tmds_out <= 10'b1010101011;
            endcase
            tally <= 0;
        end else begin
            if (tally == 0 || (count_ones == count_zeroes)) begin
                tmds_out[9] <= ~q_m[8];
                tmds_out[8] <= q_m[8];
                tmds_out[7:0] <= (q_m[8])?q_m[7:0]:(~q_m[7:0]);
                if (q_m[8] != 0) begin
                    tally <= tally + (count_ones - count_zeroes);
                end else begin
                    tally <= tally + (count_zeroes - count_ones);
                end
            end else begin
                if (((tally[4] == 0) && (count_ones > count_zeroes)) || ((tally[4] == 1) && (count_zeroes > count_ones))) begin
                    tmds_out[9] <= 1;
                    tmds_out[8] <= q_m[8];
                    tmds_out[7:0] <= ~q_m[7:0];
                    tally <= tally + (q_m[8]?2:0) + (count_zeroes - count_ones);
                end else begin
                    tmds_out[9] <= 0;
                    tmds_out[8] <= q_m[8];
                    tmds_out[7:0] <= q_m[7:0];
                    // sv does some weird bit promotion thing if u just do 2 * ~q_m[8]
                    tally <= tally - (~q_m[8]?2:0) + (count_ones - count_zeroes);
                end
            end
        end
    end
endmodule
 
// `default_nettype wire