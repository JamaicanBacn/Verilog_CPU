// Destructive, standalone Tang Nano 20K SDRAM diagnostic. No CPU, ROM or
// stack in the memory under test. UART reports one line per full read sweep.
module SdramTest (
    input wire sys_clk, reset_btn, key_btn, uart_rx,
    output wire [5:0] led,
    output wire uart_tx,
    output wire O_sdram_clk, O_sdram_cke, O_sdram_cs_n,
    output wire O_sdram_cas_n, O_sdram_ras_n, O_sdram_wen_n,
    inout wire [31:0] IO_sdram_dq,
    output wire [10:0] O_sdram_addr,
    output wire [1:0] O_sdram_ba,
    output wire [3:0] O_sdram_dqm
);
reg [7:0] reset_pipe = 0;
always @(posedge sys_clk)
    reset_pipe <= {reset_pipe[6:0], !reset_btn && !key_btn};
wire reset = !reset_pipe[7];

localparam ISSUE = 0, WAIT_RSP = 1, COMPARE = 2, PAUSE = 3, REPORT = 4, DONE = 5;
reg [2:0] state;
reg [3:0] phase;
reg [20:0] index;
reg writing;
reg [25:0] delay_count;
reg [31:0] reads, errors, first_addr, first_expected, first_actual;
reg [31:0] actual, expected;
reg failed;
wire [31:0] addr = {9'b0, index, 2'b0};
wire [31:0] signature = {index[10:0], index} ^ 32'hd35a_91ce;
wire [31:0] walking = 32'b1 << index[4:0];
reg [31:0] pattern;
reg [3:0] lanes;

// The final four sweeps invert one more byte each time. Drive all bytes
// opposite to their previous contents to expose writes to masked lanes.
always @* begin
    lanes = 4'hf;
    case (phase)
        0: pattern = 0;
        1: pattern = 32'hffff_ffff;
        2: pattern = 32'haaaa_aaaa;
        3: pattern = 32'h5555_5555;
        4: pattern = walking;
        5: pattern = ~walking;
        6: pattern = ~signature;
        7: pattern = signature;
        8: begin lanes = 1; pattern = signature ^ 32'h0000_00ff; end
        9: begin lanes = 2; pattern = signature ^ 32'h0000_ffff; end
        10: begin lanes = 4; pattern = signature ^ 32'h00ff_ffff; end
        default: begin lanes = 8; pattern = ~signature; end
    endcase
end
wire [31:0] payload = phase == 9 ? signature ^ 32'hffff_ff00 :
                      phase == 10 ? signature ^ 32'hffff_0000 :
                      phase == 11 ? signature ^ 32'hff00_0000 :
                      phase == 8 ? ~signature : pattern;

wire ready, valid, error;
wire [31:0] rdata;
Memory_Controller dram (
    .sys_clk(sys_clk), .reset(reset), .req_valid(state == ISSUE),
    .req_write(writing), .req_addr(addr), .req_wdata(payload),
    .req_wstrb(lanes), .req_ready(ready), .rsp_valid(valid),
    .rsp_ready(state == WAIT_RSP), .rsp_error(error), .rsp_rdata(rdata),
    .O_sdram_clk(O_sdram_clk), .O_sdram_cke(O_sdram_cke), .O_sdram_cs_n(O_sdram_cs_n),
    .O_sdram_cas_n(O_sdram_cas_n), .O_sdram_ras_n(O_sdram_ras_n), .O_sdram_wen_n(O_sdram_wen_n),
    .IO_sdram_dq(IO_sdram_dq), .O_sdram_addr(O_sdram_addr), .O_sdram_ba(O_sdram_ba),
    .O_sdram_dqm(O_sdram_dqm)
);

// Each line contains 'M', a phase nibble, five 32-bit hex fields and LF.
// Fields are read count, error count, first bad address, expected and actual.
reg [5:0] pos;
reg [159:0] report_bits;
wire [3:0] digit = pos == 1 ? phase : report_bits[159:156];
wire [7:0] ascii = digit < 10 ? 8'd48 + {4'b0,digit} : 8'd55 + {4'b0,digit};
wire [7:0] tx_byte = pos == 0 ? 8'h4d : pos == 42 ? 8'h0a : ascii;
wire tx_ready;
Uart serial (
    .clk(sys_clk), .reset(reset), .rx(uart_rx), .tx(uart_tx),
    .req_valid(state == REPORT), .req_write(1'b1), .req_addr(32'b0),
    .req_wdata({24'b0,tx_byte}), .req_wstrb(4'b0001), .req_ready(tx_ready),
    .rsp_ready(1'b1), .rsp_valid(), .rsp_error(), .rsp_rdata()
);
assign led = ~{failed, state == DONE, phase};

always @(posedge sys_clk) begin
    if (reset) begin
        state <= ISSUE;
        phase <= 0;
        index <= 0;
        writing <= 1;
        failed <= 0;
        errors <= 0;
        reads <= 0;
        first_addr <= 0;
        first_expected <= 0;
        first_actual <= 0;
    end else case (state)
        ISSUE: if (ready) state <= WAIT_RSP;
        WAIT_RSP: if (valid) begin
            if (error) begin
                // A controller error cannot be mistaken for a full sweep.
                failed <= 1;
                state <= DONE;
            end else if (writing) begin
                index <= index + 1'b1;
                if (&index) begin
                    writing <= 0;
                    delay_count <= phase == 7 ? 26'd54000000 : 0;
                    state <= PAUSE;
                end else state <= ISSUE;
            end else begin
                actual <= rdata;
                expected <= pattern;
                state <= COMPARE;
            end
        end
        COMPARE: begin
            reads <= reads + 1'b1;
            if (actual != expected) begin
                failed <= 1;
                errors <= errors + 1'b1;
                if (!errors) begin
                    first_addr <= addr;
                    first_expected <= expected;
                    first_actual <= actual;
                end
            end
            index <= index + 1'b1;
            state <= &index ? REPORT : ISSUE;
            pos <= 0;
        end
        PAUSE: if (delay_count == 0) state <= ISSUE;
               else delay_count <= delay_count - 1'b1;
        REPORT: if (tx_ready) begin
            if (pos == 0)
                report_bits <= {reads, errors, first_addr, first_expected, first_actual};
            else if (pos >= 2)
                report_bits <= {report_bits[155:0],4'b0};
            pos <= pos + 1'b1;
            if (pos == 42) begin
                if (phase == 11) state <= DONE;
                else begin
                    phase <= phase + 1'b1;
                    writing <= 1;
                    reads <= 0;
                    errors <= 0;
                    first_addr <= 0;
                    first_expected <= 0;
                    first_actual <= 0;
                    state <= ISSUE;
                end
            end
        end
        default: state <= DONE;
    endcase
end
endmodule
