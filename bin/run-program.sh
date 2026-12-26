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

cd "$1" || exit 1

exec bash main.sh
