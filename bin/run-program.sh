#!/usr/bin/env bash

# Synopsis:
# Run the program in a folder once.

# Arguments:
# $1: path to the folder that holds the program, with main.sh as its entry file

# Environment:
# INTEROP_CALLS and INTEROP_REPLIES are the paths of two named pipes, set by the caller.
# The program inherits them, and its library uses them to talk to the caller.

# Output:
# The program's output, error output and exit code.

# Example:
# INTEROP_CALLS=/tmp/calls INTEROP_REPLIES=/tmp/replies ./bin/run-program.sh path/to/program/folder/

if (($# < 1)); then
    echo "usage: $0 path/to/program/folder/" >&2
    exit 1
fi

# bin/report-errors.sh runs this script again, and sends the program's error
# to the caller once the program has ended.
if [ -n "${INTEROP_CALLS:-}" ] && [ -z "${PROGRAM_ERRORS:-}" ]; then
    exec "$(dirname "$0")/report-errors.sh" "$0" "$@"
fi

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\n' >&9
fi

# Bash runs program/bash_env.sh before main.sh, because BASH_ENV names it. It
# sends each echo and printf, and each line of main.sh that runs, to the caller.
program_dir="$(cd "$(dirname "$0")/../program" && pwd)"

cd "$1" || exit 1

BASH_ENV="${program_dir}/bash_env.sh" exec bash main.sh
