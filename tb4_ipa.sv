`timescale 1ns/1ps

// ==================================================
// 1. INTERFACE
// ==================================================
interface ipa_if(input logic clk);
    logic rst_n;
    logic in_valid, in_sop, in_eop, in_error;
    logic [3:0] in_data;
    logic out_valid, out_sop, out_eop, out_error;
    logic [3:0] out_data;
endinterface


// ==================================================
// 2. TRANSACTION CLASS
// ==================================================
class transaction;
    rand bit [3:0] data;
    bit valid, sop, eop, err;
    bit [2:0] kind;
    bit out_valid, out_sop, out_eop, out_error;
    bit [3:0] out_data;
endclass


// ==================================================
// 3. GENERATOR CLASS
// ==================================================
class generator;

    mailbox #(transaction) mb;

    rand bit [2:0] kind;
    rand int unsigned length;

    constraint packet_c {
        kind inside {[0:4]};

        if (kind == 0 || kind == 2)
            length inside {[12:20]};

        if (kind == 1)
            length inside {[2:11]};

        if (kind == 3 || kind == 4)
            length inside {[2:7]};
    }

    function new(mailbox #(transaction) m);
        mb = m;
    endfunction

    task make_beat(
        input bit v,
        input bit s,
        input bit e,
        input bit er,
        input bit [2:0] k
    );

        transaction t;
        t = new();

        if (!t.randomize())
            $fatal(1, "Transaction randomization failed");

        t.valid = v;
        t.sop   = s;
        t.eop   = e;
        t.err   = er;
        t.kind  = k;

        mb.put(t);

    endtask

endclass


// ==================================================
// 4. DRIVER CLASS
// ==================================================
class driver;

    mailbox #(transaction) mb;
    virtual ipa_if vif;

    function new(mailbox #(transaction) m, virtual ipa_if v);
        mb = m;
        vif = v;
    endfunction

    task receive(output transaction t);

        mb.get(t);

        @(negedge vif.clk);

        vif.in_valid = t.valid;
        vif.in_sop   = t.sop;
        vif.in_eop   = t.eop;
        vif.in_error = t.err;
        vif.in_data  = t.data;

    endtask

endclass


// ==================================================
// 5. MONITOR CLASS
// ==================================================
class monitor;

    bit last_valid, last_sop, last_eop, last_error;
    bit [3:0] last_data;

    function new();
    endfunction

    task observe(input virtual ipa_if vif, input transaction t);

        if (t == null)
            $fatal(1, "MONITOR ERROR: Null transaction");

        t.out_valid = vif.out_valid;
        t.out_sop   = vif.out_sop;
        t.out_eop   = vif.out_eop;
        t.out_error = vif.out_error;
        t.out_data  = vif.out_data;

        last_valid = vif.out_valid;
        last_sop   = vif.out_sop;
        last_eop   = vif.out_eop;
        last_error = vif.out_error;
        last_data  = vif.out_data;

    endtask

endclass


// ==================================================
// 6. SCOREBOARD CLASS
// ==================================================
class scoreboard;

    integer pass_count = 0;
    integer fail_count = 0;

    task check(input bit condition, input string message);

        if (condition) begin
            pass_count++;
            $display("RESULT: PASS - %s", message);
        end
        else begin
            fail_count++;
            $display("RESULT: FAIL - %s", message);
        end

    endtask

endclass


// ==================================================
// 7. FUNCTIONAL COVERAGE CLASS
// ==================================================
class ipa_coverage;

    bit valid_cp, sop_cp, eop_cp, error_cp, out_error_cp;

    int valid_hits[0:1];
    int sop_hits[0:1];
    int eop_hits[0:1];
    int error_hits[0:1];
    int out_error_hits[0:1];

    int cross_valid_sop_eop_hits[0:7];
    int cross_sop_eop_error_hits[0:7];

    covergroup ipa_cg;

        option.per_instance = 1;

        cp_valid: coverpoint valid_cp {
            bins low  = {0};
            bins high = {1};
        }

        cp_sop: coverpoint sop_cp {
            bins low  = {0};
            bins high = {1};
        }

        cp_eop: coverpoint eop_cp {
            bins low  = {0};
            bins high = {1};
        }

        cp_error: coverpoint error_cp {
            bins no_error = {0};
            bins error    = {1};
        }

        cp_out_error: coverpoint out_error_cp {
            bins no_output_error = {0};
            bins output_error    = {1};
        }

        cross_valid_sop_eop: cross cp_valid, cp_sop, cp_eop;
        cross_sop_eop_error: cross cp_sop, cp_eop, cp_error;

    endgroup


    function new();

        ipa_cg = new();

        foreach (valid_hits[i]) valid_hits[i] = 0;
        foreach (sop_hits[i]) sop_hits[i] = 0;
        foreach (eop_hits[i]) eop_hits[i] = 0;
        foreach (error_hits[i]) error_hits[i] = 0;
        foreach (out_error_hits[i]) out_error_hits[i] = 0;

        foreach (cross_valid_sop_eop_hits[i])
            cross_valid_sop_eop_hits[i] = 0;

        foreach (cross_sop_eop_error_hits[i])
            cross_sop_eop_error_hits[i] = 0;

    endfunction


    function void sample(transaction t);

        int idx_vse;
        int idx_see;

        valid_cp     = t.valid;
        sop_cp       = t.sop;
        eop_cp       = t.eop;
        error_cp     = t.err;
        out_error_cp = t.out_error;

        ipa_cg.sample();

        valid_hits[valid_cp]++;
        sop_hits[sop_cp]++;
        eop_hits[eop_cp]++;
        error_hits[error_cp]++;
        out_error_hits[out_error_cp]++;

        idx_vse = (int'(valid_cp) * 4)
                + (int'(sop_cp) * 2)
                + int'(eop_cp);

        cross_valid_sop_eop_hits[idx_vse]++;

        idx_see = (int'(sop_cp) * 4)
                + (int'(eop_cp) * 2)
                + int'(error_cp);

        cross_sop_eop_error_hits[idx_see]++;

    endfunction


    function int count_valid_sop_eop_bins();

        int count = 0;

        foreach (cross_valid_sop_eop_hits[i])
            if (cross_valid_sop_eop_hits[i] > 0)
                count++;

        return count;

    endfunction


    function int count_sop_eop_error_bins();

        int count = 0;

        foreach (cross_sop_eop_error_hits[i])
            if (cross_sop_eop_error_hits[i] > 0)
                count++;

        return count;

    endfunction


    function void report();

        int valid_bins, sop_bins, eop_bins;
        int error_bins, out_error_bins;

        valid_bins = 0;
        sop_bins = 0;
        eop_bins = 0;
        error_bins = 0;
        out_error_bins = 0;

        if (valid_hits[0] > 0) valid_bins++;
        if (valid_hits[1] > 0) valid_bins++;

        if (sop_hits[0] > 0) sop_bins++;
        if (sop_hits[1] > 0) sop_bins++;

        if (eop_hits[0] > 0) eop_bins++;
        if (eop_hits[1] > 0) eop_bins++;

        if (error_hits[0] > 0) error_bins++;
        if (error_hits[1] > 0) error_bins++;

        if (out_error_hits[0] > 0) out_error_bins++;
        if (out_error_hits[1] > 0) out_error_bins++;

        $display("\n============== COVERPOINT RESULTS ==============");

        $display("in_valid : 0=%0d, 1=%0d, coverage=%0.2f%%",
                 valid_hits[0], valid_hits[1], valid_bins * 50.0);

        $display("in_sop : 0=%0d, 1=%0d, coverage=%0.2f%%",
                 sop_hits[0], sop_hits[1], sop_bins * 50.0);

        $display("in_eop : 0=%0d, 1=%0d, coverage=%0.2f%%",
                 eop_hits[0], eop_hits[1], eop_bins * 50.0);

        $display("in_error : 0=%0d, 1=%0d, coverage=%0.2f%%",
                 error_hits[0], error_hits[1], error_bins * 50.0);

        $display("out_error : 0=%0d, 1=%0d, coverage=%0.2f%%",
                 out_error_hits[0], out_error_hits[1],
                 out_error_bins * 50.0);

        $display("\n============= CROSS-COVERAGE RESULTS =============");

        for (int i = 0; i < 8; i++) begin
            $display("VALID/SOP/EOP bin %0d: hits=%0d",
                     i, cross_valid_sop_eop_hits[i]);
        end

        $display("VALID x SOP x EOP: %0d/8 bins = %0.2f%%",
                 count_valid_sop_eop_bins(),
                 count_valid_sop_eop_bins() * 12.5);

        for (int j = 0; j < 8; j++) begin
            $display("SOP/EOP/ERROR bin %0d: hits=%0d",
                     j, cross_sop_eop_error_hits[j]);
        end

        $display("SOP x EOP x ERROR: %0d/8 bins = %0.2f%%",
                 count_sop_eop_error_bins(),
                 count_sop_eop_error_bins() * 12.5);

        $display("Overall covergroup coverage = %0.2f%%",
                 ipa_cg.get_coverage());

        $display("=================================================\n");

    endfunction

endclass



// ==================================================
// 8. TOP TESTBENCH
// ==================================================
module tb4_ipa;

    parameter integer NUM_TESTS = 100;
    parameter integer DATA_BITS = 4;
    parameter integer MIN_PKT_BITS = 12;

    logic clk = 0;

    ipa_if intf(clk);


    // TOP-LEVEL WAVEFORM ALIASES
    wire rst_n;
    wire in_valid, in_sop, in_eop, in_error;
    wire [3:0] in_data;

    wire out_valid, out_sop, out_eop, out_error;
    wire [3:0] out_data;

    assign rst_n = intf.rst_n;
    assign in_valid = intf.in_valid;
    assign in_sop = intf.in_sop;
    assign in_eop = intf.in_eop;
    assign in_error = intf.in_error;
    assign in_data = intf.in_data;

    assign out_valid = intf.out_valid;
    assign out_sop = intf.out_sop;
    assign out_eop = intf.out_eop;
    assign out_error = intf.out_error;
    assign out_data = intf.out_data;


    // INTERNAL DUT WAVEFORM ALIASES
    wire [1:0] dut_state;
    wire [1:0] dut_next_state;
    wire [11:0] dut_data_cnt;


    // ==================================================
    // FSM COVERAGE SIGNALS
    // ==================================================

    string fsm_current_state_name;
    string fsm_previous_state_name;
    string fsm_transition_name;

    logic [1:0] fsm_prev_state;
    logic fsm_prev_valid;


    // STATE COUNTERS
    logic [31:0] count_IDLE;
    logic [31:0] count_IN_PACKET;
    logic [31:0] count_FORCE_ERROR;
    logic [31:0] count_DISCARD;


    // TRANSITION COUNTERS
    logic [31:0] count_IDLE_to_IDLE;
    logic [31:0] count_IDLE_to_IN_PACKET;

    logic [31:0] count_IN_PACKET_to_IN_PACKET;
    logic [31:0] count_IN_PACKET_to_IDLE;
    logic [31:0] count_IN_PACKET_to_FORCE_ERROR;

    logic [31:0] count_FORCE_ERROR_to_DISCARD;

    logic [31:0] count_DISCARD_to_DISCARD;
    logic [31:0] count_DISCARD_to_IDLE;


    // FSM COVERAGE SUMMARY
    logic [31:0] fsm_state_bins_hit;
    logic [31:0] fsm_transition_bins_hit;

    real fsm_state_coverage;
    real fsm_transition_coverage;


    // FUNCTIONAL COVERAGE WAVEFORM SIGNALS
    logic [31:0] cov_valid_0_hits, cov_valid_1_hits;
    logic [31:0] cov_sop_0_hits, cov_sop_1_hits;
    logic [31:0] cov_eop_0_hits, cov_eop_1_hits;
    logic [31:0] cov_error_0_hits, cov_error_1_hits;
    logic [31:0] cov_out_error_0_hits, cov_out_error_1_hits;

    logic [7:0] cov_cross_valid_sop_eop_hit_mask;
    logic [7:0] cov_cross_sop_eop_error_hit_mask;

    integer cov_valid_sop_eop_bins_hit;
    integer cov_sop_eop_error_bins_hit;
    integer cov_overall_percent;

    logic cov_sample_pulse;


    // TESTBENCH COMPONENTS
    mailbox #(transaction) mb;

    generator gen;
    driver drv;
    monitor mon;
    scoreboard sb;
    ipa_coverage cov;

    transaction tr;

    integer n, k;
    integer v, s, e, er;

    bit error_seen;


    // ==================================================
    // DUT INSTANTIATION
    // ==================================================

    ipa #(
        .DATA_BITS(DATA_BITS),
        .MIN_PKT_BITS(MIN_PKT_BITS)
    ) dut (
        .clk(clk),
        .rst_n(intf.rst_n),

        .in_valid(intf.in_valid),
        .in_sop(intf.in_sop),
        .in_eop(intf.in_eop),
        .in_error(intf.in_error),
        .in_data(intf.in_data),

        .out_valid(intf.out_valid),
        .out_sop(intf.out_sop),
        .out_eop(intf.out_eop),
        .out_error(intf.out_error),
        .out_data(intf.out_data)
    );


    assign dut_state = dut.state;
    assign dut_next_state = dut.next_state;
    assign dut_data_cnt = dut.data_cnt;


    // CLOCK GENERATION
    always #5 clk = ~clk;



    // ==================================================
    // FSM COVERAGE SAMPLER
    // ==================================================

    always @(posedge clk) begin

        if (!intf.rst_n) begin

            count_IDLE = 0;
            count_IN_PACKET = 0;
            count_FORCE_ERROR = 0;
            count_DISCARD = 0;

            count_IDLE_to_IDLE = 0;
            count_IDLE_to_IN_PACKET = 0;
            count_IN_PACKET_to_IN_PACKET = 0;
            count_IN_PACKET_to_IDLE = 0;
            count_IN_PACKET_to_FORCE_ERROR = 0;
            count_FORCE_ERROR_to_DISCARD = 0;
            count_DISCARD_to_DISCARD = 0;
            count_DISCARD_to_IDLE = 0;

            fsm_state_bins_hit = 0;
            fsm_transition_bins_hit = 0;

            fsm_state_coverage = 0.0;
            fsm_transition_coverage = 0.0;

            fsm_prev_state = 2'b00;
            fsm_prev_valid = 1'b0;

            fsm_current_state_name = "IDLE";
            fsm_previous_state_name = "IDLE";
            fsm_transition_name = "RESET";

        end

        else begin

            // Sample after DUT nonblocking assignments
            #1;

            case (dut_state)

                2'b00: fsm_current_state_name = "IDLE";
                2'b01: fsm_current_state_name = "IN_PACKET";
                2'b10: fsm_current_state_name = "FORCE_ERROR";
                2'b11: fsm_current_state_name = "DISCARD";

                default: fsm_current_state_name = "UNKNOWN";

            endcase


            // STATE COVERAGE
            case (dut_state)

                2'b00: begin
                    if (count_IDLE == 0)
                        fsm_state_bins_hit++;
                    count_IDLE++;
                end

                2'b01: begin
                    if (count_IN_PACKET == 0)
                        fsm_state_bins_hit++;
                    count_IN_PACKET++;
                end

                2'b10: begin
                    if (count_FORCE_ERROR == 0)
                        fsm_state_bins_hit++;
                    count_FORCE_ERROR++;
                end

                2'b11: begin
                    if (count_DISCARD == 0)
                        fsm_state_bins_hit++;
                    count_DISCARD++;
                end

                default:
                    $display("WARNING: Unknown DUT state at %0t", $time);

            endcase


            // TRANSITION COVERAGE
            if (fsm_prev_valid) begin

                case (fsm_prev_state)

                    2'b00: fsm_previous_state_name = "IDLE";
                    2'b01: fsm_previous_state_name = "IN_PACKET";
                    2'b10: fsm_previous_state_name = "FORCE_ERROR";
                    2'b11: fsm_previous_state_name = "DISCARD";

                    default: fsm_previous_state_name = "UNKNOWN";

                endcase


                fsm_transition_name = {
                    fsm_previous_state_name,
                    " -> ",
                    fsm_current_state_name
                };


                case ({fsm_prev_state, dut_state})

                    4'b0000: begin
                        if (count_IDLE_to_IDLE == 0)
                            fsm_transition_bins_hit++;
                        count_IDLE_to_IDLE++;
                    end

                    4'b0001: begin
                        if (count_IDLE_to_IN_PACKET == 0)
                            fsm_transition_bins_hit++;
                        count_IDLE_to_IN_PACKET++;
                    end

                    4'b0101: begin
                        if (count_IN_PACKET_to_IN_PACKET == 0)
                            fsm_transition_bins_hit++;
                        count_IN_PACKET_to_IN_PACKET++;
                    end

                    4'b0100: begin
                        if (count_IN_PACKET_to_IDLE == 0)
                            fsm_transition_bins_hit++;
                        count_IN_PACKET_to_IDLE++;
                    end

                    4'b0110: begin
                        if (count_IN_PACKET_to_FORCE_ERROR == 0)
                            fsm_transition_bins_hit++;
                        count_IN_PACKET_to_FORCE_ERROR++;
                    end

                    4'b1011: begin
                        if (count_FORCE_ERROR_to_DISCARD == 0)
                            fsm_transition_bins_hit++;
                        count_FORCE_ERROR_to_DISCARD++;
                    end

                    4'b1111: begin
                        if (count_DISCARD_to_DISCARD == 0)
                            fsm_transition_bins_hit++;
                        count_DISCARD_to_DISCARD++;
                    end

                    4'b1100: begin
                        if (count_DISCARD_to_IDLE == 0)
                            fsm_transition_bins_hit++;
                        count_DISCARD_to_IDLE++;
                    end

                    default: begin
                        $display("WARNING: Unlisted FSM transition %s at %0t",
                                 fsm_transition_name, $time);
                    end

                endcase

            end

            else begin
                fsm_transition_name = "INITIAL_SAMPLE";
                fsm_prev_valid = 1'b1;
            end


            fsm_prev_state = dut_state;

            fsm_state_coverage =
                (fsm_state_bins_hit * 100.0) / 4.0;

            fsm_transition_coverage =
                (fsm_transition_bins_hit * 100.0) / 8.0;

        end

    end



    // ==================================================
    // ASSERTIONS
    // ==================================================

    integer assertion_demo_count = 0;
    logic assertion_fail_pulse = 1'b0;

    always @(negedge clk) begin

        assertion_fail_pulse = 1'b0;

        if (!intf.rst_n) begin

            assert (
                intf.out_valid == 1'b0 &&
                intf.out_sop   == 1'b0 &&
                intf.out_eop   == 1'b0 &&
                intf.out_error == 1'b0
            )
            else begin
                assertion_fail_pulse = 1'b1;
                $error("ASSERTION FAIL: Outputs are not reset at %0t", $time);
            end

        end

        else begin

            assert (!intf.out_sop || intf.out_valid)
            else begin
                assertion_fail_pulse = 1'b1;
                $error("ASSERTION FAIL: OUT_SOP without OUT_VALID at %0t", $time);
            end


            assert (!intf.out_eop || intf.out_valid)
            else begin
                assertion_fail_pulse = 1'b1;
                $error("ASSERTION FAIL: OUT_EOP without OUT_VALID at %0t", $time);
            end


            assert (
                !intf.out_error ||
                (intf.out_valid && intf.out_eop)
            )
            else begin
                assertion_fail_pulse = 1'b1;
                $error("ASSERTION FAIL: OUT_ERROR without OUT_VALID/OUT_EOP at %0t", $time);
            end


            // Intentional demonstration failure
            if (
                intf.out_valid &&
                intf.out_eop &&
                intf.out_error &&
                assertion_demo_count == 0
            ) begin

                assertion_demo_count++;
                assertion_fail_pulse = 1'b1;

                assert (intf.out_error == 1'b0)
                else $error("DEMO ASSERTION FAIL: Intentional failure at %0t", $time);

            end

        end

    end



    // ==================================================
    // BEAT TASK
    // ==================================================

    task beat(
        input bit v,
        input bit s,
        input bit e,
        input bit er,
        input bit [2:0] packet_kind
    );

        gen.make_beat(v, s, e, er, packet_kind);

        drv.receive(tr);

        @(posedge clk);
        #1;

        mon.observe(intf, tr);

        cov.sample(tr);


        cov_valid_0_hits = cov.valid_hits[0];
        cov_valid_1_hits = cov.valid_hits[1];

        cov_sop_0_hits = cov.sop_hits[0];
        cov_sop_1_hits = cov.sop_hits[1];

        cov_eop_0_hits = cov.eop_hits[0];
        cov_eop_1_hits = cov.eop_hits[1];

        cov_error_0_hits = cov.error_hits[0];
        cov_error_1_hits = cov.error_hits[1];

        cov_out_error_0_hits = cov.out_error_hits[0];
        cov_out_error_1_hits = cov.out_error_hits[1];


        for (int b = 0; b < 8; b++) begin

            cov_cross_valid_sop_eop_hit_mask[b] =
                (cov.cross_valid_sop_eop_hits[b] > 0);

            cov_cross_sop_eop_error_hit_mask[b] =
                (cov.cross_sop_eop_error_hits[b] > 0);

        end


        cov_valid_sop_eop_bins_hit =
            cov.count_valid_sop_eop_bins();

        cov_sop_eop_error_bins_hit =
            cov.count_sop_eop_error_bins();

        cov_overall_percent =
            $rtoi(cov.ipa_cg.get_coverage());

        cov_sample_pulse = ~cov_sample_pulse;


        if (mon.last_valid && mon.last_eop && mon.last_error)
            error_seen = 1'b1;

    endtask



    // ==================================================
    // IDLE CYCLE TASK
    // ==================================================

    task idle_cycle(input bit [2:0] packet_kind);
        beat(0, 0, 0, 0, packet_kind);
    endtask



    // ==================================================
    // SEND PACKET TASK
    // ==================================================

    task send_packet(
        input integer len,
        input bit inject_error,
        input bit [2:0] packet_kind
    );

        for (k = 0; k < len; k = k + 1) begin

            beat(
                1'b1,
                (k == 0),
                (k == len-1),
                (inject_error && (k == len-1)),
                packet_kind
            );

        end

    endtask



    // ==================================================
    // DIRECTED FSM TRANSITION COVERAGE
    // ==================================================

    task exercise_all_fsm_transitions;

        $display("\n===== DIRECTED FSM TRANSITION TEST =====");

        // 1. IDLE -> IDLE
        idle_cycle(3'd7);
        idle_cycle(3'd7);

        // 2. IDLE -> IN_PACKET
        // 3. IN_PACKET -> IN_PACKET
        // 4. IN_PACKET -> IDLE
        // A valid packet containing 12 beats.
        send_packet(12, 0, 3'd0);

        // 5. IN_PACKET -> FORCE_ERROR
        // Error is injected on the final EOP beat.
        send_packet(12, 1, 3'd2);

        // 6. FORCE_ERROR -> DISCARD
        // Keep in_valid HIGH.
        beat(1, 0, 0, 0, 3'd7);

        // 7. DISCARD -> DISCARD
        // Keep in_valid HIGH for another cycle.
        beat(1, 0, 0, 0, 3'd7);

        // 8. DISCARD -> IDLE
        // Deassert in_valid.
        beat(0, 0, 0, 0, 3'd7);

        // Remain in IDLE.
        idle_cycle(3'd7);

        $display("===== END DIRECTED FSM TRANSITION TEST =====\n");

    endtask



    // ==================================================
    // MAIN TEST
    // ==================================================

    initial begin

        n = 0;
        k = 0;

        v  = 0;
        s  = 0;
        e  = 0;
        er = 0;

        error_seen = 0;
        cov_sample_pulse = 0;


        // Initialize FSM counters
        count_IDLE = 0;
        count_IN_PACKET = 0;
        count_FORCE_ERROR = 0;
        count_DISCARD = 0;

        count_IDLE_to_IDLE = 0;
        count_IDLE_to_IN_PACKET = 0;

        count_IN_PACKET_to_IN_PACKET = 0;
        count_IN_PACKET_to_IDLE = 0;
        count_IN_PACKET_to_FORCE_ERROR = 0;

        count_FORCE_ERROR_to_DISCARD = 0;

        count_DISCARD_to_DISCARD = 0;
        count_DISCARD_to_IDLE = 0;


        fsm_state_bins_hit = 0;
        fsm_transition_bins_hit = 0;

        fsm_state_coverage = 0.0;
        fsm_transition_coverage = 0.0;

        fsm_prev_state = 2'b00;
        fsm_prev_valid = 1'b0;

        fsm_current_state_name = "RESET";
        fsm_previous_state_name = "RESET";
        fsm_transition_name = "RESET";


        // Initialize functional coverage waveform signals
        cov_valid_0_hits = 0;
        cov_valid_1_hits = 0;

        cov_sop_0_hits = 0;
        cov_sop_1_hits = 0;

        cov_eop_0_hits = 0;
        cov_eop_1_hits = 0;

        cov_error_0_hits = 0;
        cov_error_1_hits = 0;

        cov_out_error_0_hits = 0;
        cov_out_error_1_hits = 0;

        cov_cross_valid_sop_eop_hit_mask = 0;
        cov_cross_sop_eop_error_hit_mask = 0;

        cov_valid_sop_eop_bins_hit = 0;
        cov_sop_eop_error_bins_hit = 0;

        cov_overall_percent = 0;


        // Initialize verification components
        mb  = new();
        gen = new(mb);
        drv = new(mb, intf);
        mon = new();
        sb  = new();
        cov = new();


        // Initialize DUT inputs
        intf.rst_n = 0;

        intf.in_valid = 0;
        intf.in_sop = 0;
        intf.in_eop = 0;
        intf.in_error = 0;
        intf.in_data = 0;


        $display("\n==============================================");
        $display(" IPA RANDOMIZED VERIFICATION STARTED");
        $display("==============================================");


        repeat (3) @(posedge clk);

        @(negedge clk);
        intf.rst_n = 1;


        // FIRST: explicitly exercise all FSM transitions.
        exercise_all_fsm_transitions();



        // ==================================================
        // DIRECTED COVERAGE SWEEP
        // All 16 combinations of VALID, SOP, EOP, ERROR
        // ==================================================

        $display("\nStarting 16-combination coverage sweep...");

        for (v = 0; v < 2; v = v + 1) begin

            for (s = 0; s < 2; s = s + 1) begin

                for (e = 0; e < 2; e = e + 1) begin

                    for (er = 0; er < 2; er = er + 1) begin

                        beat(v[0], s[0], e[0], er[0], 3'd7);

                        idle_cycle(3'd7);
                        idle_cycle(3'd7);
                        idle_cycle(3'd7);

                    end

                end

            end

        end



        // ==================================================
        // RANDOMIZED PACKET SCENARIOS
        // ==================================================

        for (n = 1; n <= NUM_TESTS; n = n + 1) begin

            if (!gen.randomize())
                $fatal(1, "Packet randomization failed");


            error_seen = 0;

            $display("\n----------------------------------------------");

            $display("TEST CASE %0d / %0d : kind=%0d length=%0d",
                     n, NUM_TESTS, gen.kind, gen.length);


            case (gen.kind)

                0: begin

                    $display("TYPE: VALID PACKET");

                    send_packet(gen.length, 0, gen.kind);

                    sb.check(
                        mon.last_valid && mon.last_eop && !mon.last_error,
                        "VALID PACKET ACCEPTED"
                    );

                end


                1: begin

                    $display("TYPE: SHORT PACKET");

                    send_packet(gen.length, 0, gen.kind);

                    idle_cycle(gen.kind);

                    sb.check(
                        error_seen,
                        "SHORT PACKET REJECTED"
                    );

                end


                2: begin

                    $display("TYPE: INPUT ERROR PACKET");

                    send_packet(gen.length, 1, gen.kind);

                    idle_cycle(gen.kind);

                    sb.check(
                        error_seen,
                        "INPUT ERROR DETECTED"
                    );

                end


                3: begin

                    $display("TYPE: INTERRUPTED PACKET");

                    beat(1, 1, 0, 0, gen.kind);

                    for (k = 1; k < gen.length; k = k + 1)
                        beat(1, 0, 0, 0, gen.kind);

                    idle_cycle(gen.kind);
                    idle_cycle(gen.kind);

                    sb.check(
                        error_seen,
                        "INTERRUPTED PACKET REJECTED"
                    );

                end


                4: begin

                    $display("TYPE: NESTED SOP PACKET");

                    beat(1, 1, 0, 0, gen.kind);
                    beat(1, 0, 0, 0, gen.kind);
                    beat(1, 1, 0, 0, gen.kind);

                    idle_cycle(gen.kind);

                    sb.check(
                        error_seen,
                        "NESTED SOP REJECTED"
                    );

                end

            endcase


            idle_cycle(gen.kind);
            idle_cycle(gen.kind);

        end



        // ==================================================
        // FINAL SETTLING
        // ==================================================

        idle_cycle(3'd7);
        idle_cycle(3'd7);



        // ==================================================
        // FINAL REPORT
        // ==================================================

        $display("\n==============================================");
        $display("       SCOREBOARD SUMMARY");
        $display("==============================================");

        $display("PASS checks      : %0d", sb.pass_count);
        $display("FAIL checks      : %0d", sb.fail_count);

        $display("Assertion demo failures: %0d",
                 assertion_demo_count);


        // FSM TRANSITION COVERAGE REPORT
        $display("\n============= FSM TRANSITION COVERAGE =============");

        $display("IDLE -> IDLE                 : %0d",
                 count_IDLE_to_IDLE);

        $display("IDLE -> IN_PACKET            : %0d",
                 count_IDLE_to_IN_PACKET);

        $display("IN_PACKET -> IN_PACKET       : %0d",
                 count_IN_PACKET_to_IN_PACKET);

        $display("IN_PACKET -> IDLE            : %0d",
                 count_IN_PACKET_to_IDLE);

        $display("IN_PACKET -> FORCE_ERROR    : %0d",
                 count_IN_PACKET_to_FORCE_ERROR);

        $display("FORCE_ERROR -> DISCARD      : %0d",
                 count_FORCE_ERROR_to_DISCARD);

        $display("DISCARD -> DISCARD           : %0d",
                 count_DISCARD_to_DISCARD);

        $display("DISCARD -> IDLE              : %0d",
                 count_DISCARD_to_IDLE);


        $display("Transition bins hit          : %0d / 8",
                 fsm_transition_bins_hit);

        $display("Transition coverage          : %0.2f%%",
                 fsm_transition_coverage);

        $display("State bins hit               : %0d / 4",
                 fsm_state_bins_hit);

        $display("State coverage               : %0.2f%%",
                 fsm_state_coverage);

        $display("===================================================\n");


        // FUNCTIONAL COVERAGE REPORT
        cov.report();


        $display("\nWaveform coverage counters:");

        $display("VALID bins = %0d / 2",
                 ((cov.valid_hits[0] > 0) ? 1 : 0) +
                 ((cov.valid_hits[1] > 0) ? 1 : 0));

        $display("SOP bins = %0d / 2",
                 ((cov.sop_hits[0] > 0) ? 1 : 0) +
                 ((cov.sop_hits[1] > 0) ? 1 : 0));

        $display("EOP bins = %0d / 2",
                 ((cov.eop_hits[0] > 0) ? 1 : 0) +
                 ((cov.eop_hits[1] > 0) ? 1 : 0));

        $display("ERROR bins = %0d / 2",
                 ((cov.error_hits[0] > 0) ? 1 : 0) +
                 ((cov.error_hits[1] > 0) ? 1 : 0));

        $display("VALID/SOP/EOP cross bins = %0d / 8",
                 cov_valid_sop_eop_bins_hit);

        $display("SOP/EOP/ERROR cross bins = %0d / 8",
                 cov_sop_eop_error_bins_hit);

        $display("Overall covergroup = %0d%%",
                 cov_overall_percent);

        $display("==============================================\n");


        $finish;

    end

endmodule
