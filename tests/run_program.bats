#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

RUN_SCRIPT='./bin/run-program.sh'
PROGRAM_DIR='tests/data/program_maze'
# bin/run-program.sh sends this line before the program starts.
LAUNCHED=$'@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\n'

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
