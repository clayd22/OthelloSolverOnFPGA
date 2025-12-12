`timescale 1ns / 1ps
`default_nettype none

// Find the ith legal move, using some ordering method
module move_sorter #(parameter N=8, parameter MAX_BRANCHING_FACTOR=32) (
    input wire rst_in,
    input wire clk_in,
    input wire [0:N*N-1] moves_to_try,
    output logic [$clog2(N)-1:0] move_row,
    output logic [$clog2(N)-1:0] move_col
);


// order moves based on some priority map

// PRIORITY_MAP_6x6 = [
//     [1, 4, 2, 2, 4, 1],
//     [4, 5, 3, 3, 5, 4],
//     [2, 3, 0, 0, 3, 2],
//     [2, 3, 0, 0, 3, 2],
//     [4, 5, 3, 3, 5, 4],
//     [1, 4, 2, 2, 4, 1],
// ]
//
// then find the 1st legal move in the order of the priority map. 

// this is hard-coded for 8x8 board to avoid variable indexing. Trust me i know its fucking ugly


logic [N*N-1:0] try_priority_order; // highest priority on the right.
logic [2*$clog2(N)-1:0] idx_out;


priority_encoder #(.width(N*N)) encoder (
    .data(try_priority_order),
    .index(idx_out)
);

always_comb begin
    case (idx_out) 
        0: begin
            // $display("move 3 3");
            move_row = 3;
            move_col = 3;
        end
        1: begin
            move_row = 3;
            move_col = 4;
        end
        2: begin
            move_row = 4;
            move_col = 3;
        end
        3: begin
            move_row = 4;
            move_col = 4;
        end
        4: begin
            move_row = 0;
            move_col = 0;
        end
        5: begin
            move_row = 0;
            move_col = 7;
        end
        6: begin
            move_row = 7;
            move_col = 0;
        end
        7: begin
            move_row = 7;
            move_col = 7;
        end
        8: begin
            move_row = 0;
            move_col = 2;
        end
        9: begin
            move_row = 0;
            move_col = 5;
        end
        10: begin
            move_row = 2;
            move_col = 0;
        end
        11: begin
            move_row = 2;
            move_col = 7;
        end
        12: begin
            move_row = 5;
            move_col = 0;
        end
        13: begin
            move_row = 5;
            move_col = 7;
        end
        14: begin
            move_row = 7;
            move_col = 2;
        end
        15: begin
            move_row = 7;
            move_col = 5;
        end
        16: begin
            move_row = 2;
            move_col = 2;
        end
        17: begin
            move_row = 2;
            move_col = 5;
        end
        18: begin
            move_row = 5;
            move_col = 2;
        end
        19: begin
            move_row = 5;
            move_col = 5;
        end
        20: begin
            move_row = 0;
            move_col = 3;
        end
        21: begin
            move_row = 0;
            move_col = 4;
        end
        22: begin
            move_row = 3;
            move_col = 0;
        end
        23: begin
            move_row = 3;
            move_col = 7;
        end
        24: begin
            move_row = 4;
            move_col = 0;
        end
        25: begin
            move_row = 4;
            move_col = 7;
        end
        26: begin
            move_row = 7;
            move_col = 3;
        end
        27: begin
            move_row = 7;
            move_col = 4;
        end
        28: begin
            move_row = 2;
            move_col = 3;
        end
        29: begin
            move_row = 2;
            move_col = 4;
        end
        30: begin
            move_row = 3;
            move_col = 2;
        end
        31: begin
            move_row = 3;
            move_col = 5;
        end
        32: begin
            move_row = 4;
            move_col = 2;
        end
        33: begin
            move_row = 4;
            move_col = 5;
        end
        34: begin
            move_row = 5;
            move_col = 3;
        end
        35: begin
            move_row = 5;
            move_col = 4;
        end
        36: begin
            move_row = 1;
            move_col = 3;
        end
        37: begin
            move_row = 1;
            move_col = 4;
        end
        38: begin
            move_row = 3;
            move_col = 1;
        end
        39: begin
            move_row = 3;
            move_col = 6;
        end
        40: begin
            move_row = 4;
            move_col = 1;
        end
        41: begin
            move_row = 4;
            move_col = 6;
        end
        42: begin
            move_row = 6;
            move_col = 3;
        end
        43: begin
            move_row = 6;
            move_col = 4;
        end
        44: begin
            move_row = 1;
            move_col = 2;
        end
        45: begin
            move_row = 1;
            move_col = 5;
        end
        46: begin
            move_row = 2;
            move_col = 1;
        end
        47: begin
            move_row = 2;
            move_col = 6;
        end
        48: begin
            move_row = 5;
            move_col = 1;
        end
        49: begin
            move_row = 5;
            move_col = 6;
        end
        50: begin
            move_row = 6;
            move_col = 2;
        end
        51: begin
            move_row = 6;
            move_col = 5;
        end
        52: begin
            move_row = 0;
            move_col = 1;
        end
        53: begin
            move_row = 0;
            move_col = 6;
        end
        54: begin
            move_row = 1;
            move_col = 0;
        end
        55: begin
            move_row = 1;
            move_col = 7;
        end
        56: begin
            move_row = 6;
            move_col = 0;
        end
        57: begin
            move_row = 6;
            move_col = 7;
        end
        58: begin
            move_row = 7;
            move_col = 1;
        end
        59: begin
            move_row = 7;
            move_col = 6;
        end
        60: begin
            move_row = 1;
            move_col = 1;
        end
        61: begin
            move_row = 1;
            move_col = 6;
        end
        62: begin
            move_row = 6;
            move_col = 1;
        end
        63: begin
            move_row = 6;
            move_col = 6;
        end
        default: begin
            move_row = 0;
            move_col = 0;
        end
    endcase
end

// just reorder the legal moves.
assign try_priority_order[0] = moves_to_try[27];  
assign try_priority_order[1] = moves_to_try[28];
assign try_priority_order[2] = moves_to_try[35];
assign try_priority_order[3] = moves_to_try[36];
assign try_priority_order[4] = moves_to_try[0];
assign try_priority_order[5] = moves_to_try[7];
assign try_priority_order[6] = moves_to_try[56];
assign try_priority_order[7] = moves_to_try[63];
assign try_priority_order[8] = moves_to_try[2];
assign try_priority_order[9] = moves_to_try[5];
assign try_priority_order[10] = moves_to_try[16];
assign try_priority_order[11] = moves_to_try[23];
assign try_priority_order[12] = moves_to_try[40];
assign try_priority_order[13] = moves_to_try[47];
assign try_priority_order[14] = moves_to_try[58];
assign try_priority_order[15] = moves_to_try[61];
assign try_priority_order[16] = moves_to_try[18];
assign try_priority_order[17] = moves_to_try[21];
assign try_priority_order[18] = moves_to_try[42];
assign try_priority_order[19] = moves_to_try[45];
assign try_priority_order[20] = moves_to_try[3];
assign try_priority_order[21] = moves_to_try[4];
assign try_priority_order[22] = moves_to_try[24];
assign try_priority_order[23] = moves_to_try[31];
assign try_priority_order[24] = moves_to_try[32];
assign try_priority_order[25] = moves_to_try[39];
assign try_priority_order[26] = moves_to_try[59];
assign try_priority_order[27] = moves_to_try[60];
assign try_priority_order[28] = moves_to_try[19];
assign try_priority_order[29] = moves_to_try[20];
assign try_priority_order[30] = moves_to_try[26];
assign try_priority_order[31] = moves_to_try[29];
assign try_priority_order[32] = moves_to_try[34];
assign try_priority_order[33] = moves_to_try[37];
assign try_priority_order[34] = moves_to_try[43];
assign try_priority_order[35] = moves_to_try[44];
assign try_priority_order[36] = moves_to_try[11];
assign try_priority_order[37] = moves_to_try[12];
assign try_priority_order[38] = moves_to_try[25];
assign try_priority_order[39] = moves_to_try[30];
assign try_priority_order[40] = moves_to_try[33];
assign try_priority_order[41] = moves_to_try[38];
assign try_priority_order[42] = moves_to_try[51];
assign try_priority_order[43] = moves_to_try[52];
assign try_priority_order[44] = moves_to_try[10];
assign try_priority_order[45] = moves_to_try[13];
assign try_priority_order[46] = moves_to_try[17];
assign try_priority_order[47] = moves_to_try[22];
assign try_priority_order[48] = moves_to_try[41];
assign try_priority_order[49] = moves_to_try[46];
assign try_priority_order[50] = moves_to_try[50];
assign try_priority_order[51] = moves_to_try[53];
assign try_priority_order[52] = moves_to_try[1];
assign try_priority_order[53] = moves_to_try[6];
assign try_priority_order[54] = moves_to_try[8];
assign try_priority_order[55] = moves_to_try[15];
assign try_priority_order[56] = moves_to_try[48];
assign try_priority_order[57] = moves_to_try[55];
assign try_priority_order[58] = moves_to_try[57];
assign try_priority_order[59] = moves_to_try[62];
assign try_priority_order[60] = moves_to_try[9];
assign try_priority_order[61] = moves_to_try[14];
assign try_priority_order[62] = moves_to_try[49];
assign try_priority_order[63] = moves_to_try[54];

endmodule






`default_nettype wire
