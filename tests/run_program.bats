#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

RUN_SCRIPT='./bin/run-program.sh'
PROGRAM_DIR='tests/data/program_maze'
# bin/run-program.sh sends this line before the program starts.
LAUNCHED=$'@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.structured_errors\n'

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
    INTEROP_CALLS="$CALLS" INTEROP_REPLIES="$REPLIES" run ${EXPECTED_STATUS:+"-$EXPECTED_STATUS"} "$RUN_SCRIPT" "$PROGRAM_DIR"
    wait
}

# Runs the given main.sh in a copy of the maze program.
run_main_with_replies() {
    local main=$1
    shift
    cp -r "$PROGRAM_DIR" "$BATS_TEST_TMPDIR/program"
    printf '%s\n' "$main" > "$BATS_TEST_TMPDIR/program/main.sh"
    PROGRAM_DIR="$BATS_TEST_TMPDIR/program" run_program_with_replies "$@"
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

@test "run-program: a syntax error is sent as data" {
    run_main_with_replies $'source ./maze.sh\nmove\nfi\nmove' ok ok

    [[ "$status" -eq 2 ]]
    raw=$'main.sh: line 3: syntax error near unexpected token `fi\'\\nmain.sh: line 3: `fi\''
    expected="$LAUNCHED"$'program_started\t0\nmove\t2\n@error_raised\tsyntax\t3\t\tsyntax error near unexpected token `fi\'\tfile\tmain.sh\traw\t'"$raw"
    [[ "$(< "$RECEIVED")" == "$expected" ]]
}

@test "run-program: a command that isn't found is sent with the places in main.sh that led to it" {
    EXPECTED_STATUS=127 run_main_with_replies $'source ./maze.sh\nwalk() {\n  move\n  jump\n}\nstart() {\n  walk\n}\nstart' ok ok

    [[ "$status" -eq 127 ]]
    [[ "$output" == "main.sh: line 4: jump: command not found" ]]
    expected="$LAUNCHED"$'program_started\t0\nmove\t3\n@error_raised\truntime\t4\t\tjump: command not found\tfile\tmain.sh\traw\tmain.sh: line 4: jump: command not found'
    expected+=$'\n@error_frame_added\t4\tmain.sh\twalk\n@error_frame_added\t7\tmain.sh\tstart\n@error_frame_added\t9\tmain.sh\t'
    [[ "$(< "$RECEIVED")" == "$expected" ]]
}

@test "run-program: an error that stops bash is sent with its line" {
    run_main_with_replies $'source ./maze.sh\nset -u\nmove\necho "$steps"\nmove' ok ok

    [[ "$status" -eq 1 ]]
    expected="$LAUNCHED"$'program_started\t0\nmove\t3\n@error_raised\truntime\t4\t\tsteps: unbound variable\tfile\tmain.sh\traw\tmain.sh: line 4: steps: unbound variable'
    [[ "$(< "$RECEIVED")" == "$expected" ]]
}

@test "run-program: an error the program carries on after, an exit and a failed call send no error" {
    run_main_with_replies $'source ./maze.sh\nmvoe\nmove\nmove' ok ok 'error\thit_a_wall'

    [[ "$status" -eq 1 ]]
    [[ "$(< "$RECEIVED")" == "$LAUNCHED"$'program_started\t0\nmove\t3\nmove\t4' ]]

    rm "$RECEIVED"
    run_program_with_replies ok ok ok 'ok\ttrue' ok
    [[ "$status" -eq 3 ]]
    [[ "$(< "$RECEIVED")" != *@error* ]]
}
