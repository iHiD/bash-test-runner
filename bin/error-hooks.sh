# Functions that bin/report-errors.sh exports to the program, so bash gives
# them to main.sh. Each one records what it saw in the folder named by
# PROGRAM_ERRORS.

# Bash runs this in a subshell when a command isn't found. It prints bash's
# own message, and records the places in main.sh that were running.
command_not_found_handle() {
    local i name places=
    printf '%s: line %s: %s: command not found\n' "$0" "${BASH_LINENO[0]}" "$1" >&2
    # At the top level, FUNCNAME holds only this function. Inside a function,
    # it ends with "main" for the top level.
    ((${#FUNCNAME[@]} == 1)) && places="${BASH_LINENO[0]}"$'\t\n'
    for ((i = 1; i < ${#FUNCNAME[@]}; i++)); do
        [[ ${BASH_SOURCE[i]} == main.sh ]] || continue
        name=${FUNCNAME[i]}
        ((i == ${#FUNCNAME[@]} - 1)) && [[ $name == main ]] && name=
        places+="${BASH_LINENO[i - 1]}"$'\t'"$name"$'\n'
    done
    printf '%s' "$places" > "$PROGRAM_ERRORS/not_found"
    return 127
}

# An exit is the program's choice, as is the interop layer's stop after a
# failed call, so it isn't an error. An exit inside $(...) ends only that
# subshell.
exit() {
    local status=$?
    [[ $BASHPID == "$$" ]] && : > "$PROGRAM_ERRORS/exited"
    builtin exit "${1:-$status}"
}
