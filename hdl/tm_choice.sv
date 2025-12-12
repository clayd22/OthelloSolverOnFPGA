module tm_choice (
    input wire [7:0] data_in,
    output logic [8:0] qm_out
);
    logic [$clog2(8):0] number_of_ones;
    logic [8:0] result;

    assign qm_out = result;

    always_comb begin 
        number_of_ones = data_in[0];
        for (integer i = 1; i < 8; i++) begin
            number_of_ones += data_in[i];
        end
        result[0] = data_in[0];
        // option 2
        if (number_of_ones > 4 || (number_of_ones == 4 && data_in[0] == 0)) begin
            for (integer i = 1; i <= 7; i++) begin
                result[i] = ~(result[i-1] ^ data_in[i]);
            end
            result[8] = 1'b0;
        // option 1
        end else begin
            for (integer i = 1; i <= 7; i++) begin
                result[i] = result[i-1] ^ data_in[i];
            end
            result[8] = 1'b1;
        end
    end
endmodule