`timescale 1ns / 1ps
`default_nettype none

// given the number of moves left in the game, pick the optimal depth to search to. 


module depth_picker #(parameter N=8, parameter max_search_depth=15) (
    input wire [$clog2(N*N)-1:0] moves_left,
    output logic [$clog2(max_search_depth)-1:0] depth_out
);

always_comb begin
    case (moves_left)
        0: depth_out = 12;
        1: depth_out = 12;
        2: depth_out = 12;
        3: depth_out = 12;
        4: depth_out = 12;
        5: depth_out = 12;
        6: depth_out = 11;
        7: depth_out = 11;
        8: depth_out = 11;
        9: depth_out = 11;
        10: depth_out = 11;
        11: depth_out = 10;
        12: depth_out = 10;
        13: depth_out = 9;
        14: depth_out = 8;
        15: depth_out = 8;
        16: depth_out = 8;
        17: depth_out = 8;
        18: depth_out = 8;
        19: depth_out = 8;
        20: depth_out = 8;
        21: depth_out = 8;
        22: depth_out = 8;
        23: depth_out = 8;
        24: depth_out = 8;
        25: depth_out = 8;
        26: depth_out = 8;
        27: depth_out = 8;
        28: depth_out = 8;
        29: depth_out = 8;
        30: depth_out = 8;
        31: depth_out = 8;
        32: depth_out = 8;
        33: depth_out = 8;
        34: depth_out = 8;
        35: depth_out = 8;
        36: depth_out = 8;
        37: depth_out = 8;
        38: depth_out = 8;
        39: depth_out = 8;
        40: depth_out = 8;
        41: depth_out = 8;
        42: depth_out = 9;
        43: depth_out = 9;
        44: depth_out = 9;
        45: depth_out = 9;
        46: depth_out = 9;
        47: depth_out = 9;
        48: depth_out = 9;
        49: depth_out = 10;
        50: depth_out = 10;
        51: depth_out = 10;
        52: depth_out = 10;
        53: depth_out = 10;
        54: depth_out = 10;
        55: depth_out = 10;
        56: depth_out = 10;
        57: depth_out = 10;
        58: depth_out = 10;
        59: depth_out = 10;
        60: depth_out = 10;
        default: depth_out = 6;
    endcase
end



endmodule

`default_nettype wire