#!/usr/bin/env bats

RUN_SCRIPT='./bin/run-program.sh'
PROGRAM_DIR='tests/data/program_maze'
# bin/run-program.sh sends this line before the program starts.
LAUNCHED=$'@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.executed_lines\n'

setup() {
    CALLS="$BATS_TEST_TMPDIR/calls"
    REPLIES="$BATS_TEST_TMPDIR/replies"
    RECEIVED="$BATS_TEST_TMPDIR/received"
    mkfifo "$CALLS" "$REPLIES"
}

# Stands in for the caller: runs the program, records each line it sends on the
# calls pipe, and answers with the given replies in order. Unless KEEP_LINES
# is set, the record leaves out the lines and the variables.
run_program_with_replies() {
    local replies=("$@")
    (
        exec 3< "$CALLS" 4> "$REPLIES"
        i=0
        while IFS= read -r line <&3; do
            if [[ -n "${KEEP_LINES:-}" || ! "$line" =~ ^@(line_started|variable_changed|lines_stopped)$'\t' ]]; then
                echo "$line" >> "$RECEIVED"
            fi
            [[ "$line" == @* ]] && continue
            printf '%b\n' "${replies[i++]:-ok}" >&4
        done
    ) &
    INTEROP_CALLS="$CALLS" INTEROP_REPLIES="$REPLIES" run "$RUN_SCRIPT" "$PROGRAM_DIR"
    wait
}

@test "run-program: the calls reach the caller with their lines" {
    run_program_with_replies ok ok ok 'ok\ttrue' ok

    expected="$LAUNCHED"$'program_started\t0\nmove\t4\nturn_left\t5\ncan_move\t6\nmove\t7'
    [[ "$(< "$RECEIVED")" == "$expected" ]]
}

@test "run-program: the program's output and exit code pass through" {
    run_program_with_replies ok ok ok 'ok\ttrue' ok

    [[ "$status" -eq 3 ]]
    [[ "$output" == "Setting off" ]]
}

@test "run-program: a reply reaches the program" {
    run_program_with_replies ok ok ok 'ok\tfalse'

    expected="$LAUNCHED"$'program_started\t0\nmove\t4\nturn_left\t5\ncan_move\t6'
    [[ "$(< "$RECEIVED")" == "$expected" ]]
}

@test "run-program: an error reply stops the program" {
    run_program_with_replies ok 'error\thit_a_wall'

    [[ "$status" -eq 1 ]]
    [[ "$(< "$RECEIVED")" == "$LAUNCHED"$'program_started\t0\nmove\t4' ]]
}

@test "run-program: a done reply ends the program" {
    run_program_with_replies ok ok done

    [[ "$status" -eq 0 ]]
    [[ "$(< "$RECEIVED")" == "$LAUNCHED"$'program_started\t0\nmove\t4\nturn_left\t5' ]]
}

@test "run-program: each line is sent before it runs, with the variables it changed" {
    PROGRAM_DIR='tests/data/program_trace' KEEP_LINES=1 run_program_with_replies

    expected="$LAUNCHED"$'@line_started\t1\nprogram_started\t0\n@line_started\t15\n@line_started\t12\n@variable_changed\t15\ttotal\t3\n@line_started\t16\n@line_started\t4\n@variable_changed\t4\tsteps\t3\n@line_started\t5\n@variable_changed\t5\tstep\t1\n@line_started\t6\nmove\t6\n@line_started\t5\n@variable_changed\t5\tstep\t2\n@line_started\t6\nmove\t6\n@line_started\t5\n@variable_changed\t5\tstep\t3\n@line_started\t6\nmove\t6\n@line_started\t5\n@variable_changed\t5\tstep\t4\n@line_started\t8\n@variable_changed\t8\twalked\t6\n@line_started\t17\nturn_left\t17\n@line_started\t18\n@variable_changed\t18\tname\ta\\tb'
    [[ "$(< "$RECEIVED")" == "$expected" ]]
}

@test "run-program: lines stop being sent after 10,000" {
    PROGRAM_DIR='tests/data/program_trace_limit' KEEP_LINES=1 run_program_with_replies

    [[ "$(grep -c '^@line_started' "$RECEIVED")" -eq 10000 ]]
    [[ "$(tail -n 2 "$RECEIVED")" == $'@lines_stopped\t4\nturn_left\t7' ]]
}
