module BTB (
    input wire clk, reset, update_en,
    input wire Branch,
    input wire [31:0] branch_pc, BranchAddr_in, lookup_pc,
    output wire hit,
    output wire [31:0] target
);

// Sixteen direct-mapped entries. The PC includes bit 1 for halfword addresses.
reg [15:0] valid;
reg [26:0] tag [0:15];
reg [31:0] destination [0:15];

wire [3:0] update_index = branch_pc[4:1];
wire [3:0] lookup_index = lookup_pc[4:1];
wire update_hit = valid[update_index] && tag[update_index] == branch_pc[31:5];

assign hit = valid[lookup_index] && tag[lookup_index] == lookup_pc[31:5];
assign target = hit ? destination[lookup_index] : 32'b0;

always @(posedge clk) begin
    if (reset)
        valid <= 16'b0;
    else if (update_en) begin
        if (Branch) begin
            valid[update_index] <= 1'b1;
            tag[update_index] <= branch_pc[31:5];
            destination[update_index] <= BranchAddr_in;
        end else if (update_hit) begin
            valid[update_index] <= 1'b0;
        end
    end
end

endmodule
