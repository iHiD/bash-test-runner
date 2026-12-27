#!/usr/bin/env bash

# Synopsis:
# Run bin/run-program.sh, and send the program's error to the caller as data
# if bash stopped the program with one.

# Arguments:
# $1: path to bin/run-program.sh
# $2: path to the folder that holds the program

# Output:
# The program's output, error output and exit code.

bin="$(cd "$(dirname "$0")" && pwd)"
PROGRAM_ERRORS="$(mktemp -d)"
export PROGRAM_ERRORS

# The caller reads the calls pipe until every writer has closed it, so this
# script holds it open while the program runs.
exec 9> "$INTEROP_CALLS"

# The error output passes through, and its last lines are kept for afterwards.
{
    (
        source "$bin/error-hooks.sh"
        export -f command_not_found_handle exit
        exec "$@"
    ) 2>&1 >&3 3>&- | tee /dev/fd/2 | tail -n 20 > "$PROGRAM_ERRORS/stderr"
    status=${PIPESTATUS[0]}
} 3>&1

escape() {
    local field=${1//\\/\\\\}
    field=${field//$'\t'/\\t}
    field=${field//$'\n'/\\n}
    printf '%s' "${field//$'\r'/\\r}"
}

send() {
    local field message="@$1"
    shift
    for field in "$@"; do
        message+=$'\t'"$(escape "$field")"
    done
    printf '%s\n' "$message" >&9
}

# Bash prints an error that stops the program as "main.sh: line 5: message",
# and a syntax error then prints the code it stopped at in the same form.
report() {
    local last before kind=runtime line message raw
    last=$(tail -n 1 "$PROGRAM_ERRORS/stderr")
    before=$(tail -n 2 "$PROGRAM_ERRORS/stderr" | head -n 1)
    [[ $last =~ ^main\.sh:\ line\ ([0-9]+):\ (.*)$ ]] || return 0
    line=${BASH_REMATCH[1]} message=${BASH_REMATCH[2]} raw=$last
    if [[ $before =~ ^main\.sh:\ line\ ([0-9]+):\ (syntax error.*)$ ]]; then
        kind=syntax line=${BASH_REMATCH[1]} message=${BASH_REMATCH[2]} raw=$before$'\n'$last
    elif [[ $message == "syntax error"* ]]; then
        kind=syntax
    fi

    local places=()
    if [[ $status == 127 && $message == *": command not found" && -s $PROGRAM_ERRORS/not_found ]]; then
        mapfile -t places < "$PROGRAM_ERRORS/not_found"
        line=${places[0]%%$'\t'*}
    fi

    send error_raised "$kind" "$line" "" "$message" file main.sh raw "$raw"
    local place
    for place in "${places[@]}"; do
        send error_frame_added "${place%%$'\t'*}" main.sh "${place#*$'\t'}"
    done
}

if [[ $status != 0 && ! -e $PROGRAM_ERRORS/exited ]]; then
    report
fi
rm -r "$PROGRAM_ERRORS"
exit "$status"
