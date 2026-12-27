#!/usr/bin/env bats

RUN_SCRIPT='./bin/run-program.sh'
PROGRAM_DIR='tests/data/program_maze'
# bin/run-program.sh sends this line before the program starts.
LAUNCHED=$'@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.stdout_per_line\n'

setup() {
    CALLS="$BATS_TEST_TMPDIR/calls"
    REPLIES="$BATS_TEST_TMPDIR/replies"
    RECEIVED="$BATS_TEST_TMPDIR/received"
    mkfifo "$CALLS" "$REPLIES"
}

# Stands in for the caller: runs the program, records each line it sends on the
# calls pipe, and answers with the given replies in order.
run_program_with_replies() {
    local replies=("$@")
    (
        exec 3< "$CALLS" 4> "$REPLIES"
        i=0
        while IFS= read -r line <&3; do
            echo "$line" >> "$RECEIVED"
            [[ "$line" == @* ]] && continue
            printf '%b\n' "${replies[i++]}" >&4
        done
    ) &
    INTEROP_CALLS="$CALLS" INTEROP_REPLIES="$REPLIES" run "$RUN_SCRIPT" "$PROGRAM_DIR"
    wait
}

@test "run-program: the calls reach the caller with their lines" {
    run_program_with_replies ok ok ok 'ok\ttrue' ok

    expected="$LAUNCHED"$'program_started\t0\n@stdout_written\t3\tSetting off\\n\nmove\t4\nturn_left\t5\ncan_move\t6\nmove\t7'
    [[ "$(< "$RECEIVED")" == "$expected" ]]
}

@test "run-program: the program's exit code passes through" {
    run_program_with_replies ok ok ok 'ok\ttrue' ok

    [[ "$status" -eq 3 ]]
    [[ "$output" == "" ]]
}

@test "run-program: a reply reaches the program" {
    run_program_with_replies ok ok ok 'ok\tfalse'

    expected="$LAUNCHED"$'program_started\t0\n@stdout_written\t3\tSetting off\\n\nmove\t4\nturn_left\t5\ncan_move\t6'
    [[ "$(< "$RECEIVED")" == "$expected" ]]
}

@test "run-program: an error reply stops the program" {
    run_program_with_replies ok 'error\thit_a_wall'

    [[ "$status" -eq 1 ]]
    [[ "$(< "$RECEIVED")" == "$LAUNCHED"$'program_started\t0\n@stdout_written\t3\tSetting off\\n\nmove\t4' ]]
}

@test "run-program: a done reply ends the program" {
    run_program_with_replies ok ok done

    [[ "$status" -eq 0 ]]
    [[ "$(< "$RECEIVED")" == "$LAUNCHED"$'program_started\t0\n@stdout_written\t3\tSetting off\\n\nmove\t4\nturn_left\t5' ]]
}

@test "run-program: each print is sent with the line that printed it" {
    PROGRAM_DIR='tests/data/program_output'
    run_program_with_replies ok ok ok

    expected="$LAUNCHED"$'program_started\t0\n@stdout_written\t8\tstart\\n\n@stdout_written\t4\twalking\\n\nmove\t5\n@stdout_written\t10\ta\\tb\\n\nturn_left\t10\n@stdout_written\t10\tc\\\\1\\n'
    [[ "$(< "$RECEIVED")" == "$expected" ]]
    [[ "$status" -eq 0 ]]
    [[ "$output" == "from a command substitution" ]]
}
