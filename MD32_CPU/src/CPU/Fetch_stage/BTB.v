`include "./Macros/Datapath/Fetch.vh"

module BTB (
    input wire clk, reset, update_en,
    input wire Branch,
    input wire [31:0] branch_pc, BranchAddr_in, lookup_pc,
    output wire hit,
    output wire [31:0] target
);

localparam integer ENTRY_COUNT = 1 << `BTB_INDEX_BITS;
localparam integer TAG_LSB = `BTB_INDEX_LSB + `BTB_INDEX_BITS;
reg [ENTRY_COUNT - 1:0] valid;
reg [31:TAG_LSB] tag [0:ENTRY_COUNT - 1];
reg [31:0] destination [0:ENTRY_COUNT - 1];

wire [`BTB_INDEX_BITS - 1:0] update_index = branch_pc[`BTB_INDEX_LSB +: `BTB_INDEX_BITS];
wire [`BTB_INDEX_BITS - 1:0] lookup_index = lookup_pc[`BTB_INDEX_LSB +: `BTB_INDEX_BITS];
wire update_hit = valid[update_index] && tag[update_index] == branch_pc[31:TAG_LSB];

assign hit = valid[lookup_index] && tag[lookup_index] == lookup_pc[31:TAG_LSB];
assign target = hit ? destination[lookup_index] : 32'b0;

always @(posedge clk) begin
    if (reset)
        valid <= {ENTRY_COUNT{1'b0}};
    else if (update_en) begin
        if (Branch) begin
            valid[update_index] <= 1'b1;
            tag[update_index] <= branch_pc[31:TAG_LSB];
            destination[update_index] <= BranchAddr_in;
        end else if (update_hit) begin
            valid[update_index] <= 1'b0;
        end
    end
end

endmodule
