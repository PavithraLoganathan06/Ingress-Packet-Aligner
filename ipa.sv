`timescale 1ns/1ps

module ipa #(
    parameter int DATA_BITS     = 4,
    parameter int MIN_PKT_BITS  = 80
)(
    input  logic                 clk,
    input  logic                 rst_n,

    // Input signals
    input  logic                 in_valid,
    input  logic                 in_sop,
    input  logic                 in_eop,
    input  logic                 in_error,
    input  logic [DATA_BITS-1:0] in_data,

    // Output signals
    output logic                 out_valid,
    output logic                 out_sop,
    output logic                 out_eop,
    output logic                 out_error,
    output logic [DATA_BITS-1:0] out_data
);

    typedef enum logic [1:0] {
        IDLE,
        IN_PACKET,
        FORCE_ERROR,
        DISCARD
    } state_t;

    state_t state, next_state;

    // Count 4-bit data units
    logic [11:0] data_cnt;

    // State register and counter
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= IDLE;
            data_cnt <= 0;
        end
        else begin
            state <= next_state;

            case (state)
                IDLE: begin
                    data_cnt <= 0;

                    if (in_valid && in_sop &&
                        !in_eop && !in_error)
                        data_cnt <= 1;
                end

                IN_PACKET: begin
                    if (in_valid)
                        data_cnt <= data_cnt + 1;
                end

                default: begin
                    data_cnt <= 0;
                end
            endcase
        end
    end

    // Next-state logic
    always_comb begin
        next_state = state;

        case (state)
            IDLE: begin
                if (in_valid && in_sop &&
                    !in_eop && !in_error)
                    next_state = IN_PACKET;
            end

            IN_PACKET: begin
                if (!in_valid)
                    next_state = FORCE_ERROR;

                else if (in_sop)
                    next_state = FORCE_ERROR;

                else if (in_eop) begin
                    if ((data_cnt + 1 < MIN_PKT_BITS) ||
                        in_error)
                        next_state = FORCE_ERROR;
                    else
                        next_state = IDLE;
                end
            end

            FORCE_ERROR:
                next_state = DISCARD;

            DISCARD: begin
                if (!in_valid)
                    next_state = IDLE;
            end

            default:
                next_state = IDLE;
        endcase
    end

    // Registered outputs
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid <= 0;
            out_sop   <= 0;
            out_eop   <= 0;
            out_error <= 0;
            out_data  <= 0;
        end
        else begin
            out_valid <= 0;
            out_sop   <= 0;
            out_eop   <= 0;
            out_error <= 0;
            out_data  <= in_data;

            case (state)
                IDLE: begin
                    if (in_valid && in_sop &&
                        !in_eop && !in_error) begin
                        out_valid <= 1;
                        out_sop   <= 1;
                    end
                end

                IN_PACKET: begin
                    out_valid <= in_valid;
                    out_data  <= in_data;

                    if (in_eop)
                        out_eop <= 1;
                end

                FORCE_ERROR: begin
                    out_valid <= 1;
                    out_eop   <= 1;
                    out_error <= 1;
                end

                DISCARD:
                    out_valid <= 0;

                default:
                    out_valid <= 0;
            endcase
        end
    end

endmodule
