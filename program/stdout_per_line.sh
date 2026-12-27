# Bash runs this before main.sh, because bin/run-program.sh names it in
# BASH_ENV. It puts functions named echo and printf in place of the builtins,
# so that each echo or printf to the program's output reaches the caller as a
# stdout_written event with the line of main.sh that printed it, in place of
# the program's output. A print redirected elsewhere, such as into a pipe, a
# file or a command substitution, runs the builtin as before.

unset BASH_ENV

if [[ -n "${INTEROP_CALLS:-}" ]]; then
    exec {__stdout_per_line_calls}>"$INTEROP_CALLS"
    # The program's output when it started, to tell a print to it from a
    # redirected one.
    exec {__stdout_per_line_stdout}>&1

    __stdout_per_line_to_output() {
        [[ /dev/fd/1 -ef /dev/fd/$__stdout_per_line_stdout ]]
    }

    __stdout_per_line_send() {
        local text="$1" line="" i
        [[ -z "$text" ]] && return 0
        for ((i = 1; i < ${#BASH_SOURCE[@]} - 1; i++)); do
            if [[ "${BASH_SOURCE[i + 1]}" == main.sh || "${BASH_SOURCE[i + 1]}" == */main.sh ]]; then
                line="${BASH_LINENO[i]}"
                break
            fi
        done
        text="${text//"\\"/"\\\\"}"
        text="${text//$'\t'/"\\t"}"
        text="${text//$'\n'/"\\n"}"
        text="${text//$'\r'/"\\r"}"
        builtin printf '@stdout_written\t%s\t%s\n' "$line" "$text" >&"$__stdout_per_line_calls"
    }

    echo() {
        local -
        set +xv
        if ! __stdout_per_line_to_output; then
            builtin echo "$@"
            return
        fi
        local newline=$'\n' escapes=0 flag text
        shopt -q xpg_echo && escapes=1
        while [[ $# -gt 0 && "$1" =~ ^-[neE]+$ ]]; do
            for ((flag = 1; flag < ${#1}; flag++)); do
                case "${1:flag:1}" in
                    n) newline="" ;;
                    e) escapes=1 ;;
                    E) escapes=0 ;;
                esac
            done
            shift
        done
        local IFS=' '
        text="$*"
        if ((escapes)); then
            # \c stops the output, and the new line with it.
            [[ "$text" == *'\c'* ]] && newline=""
            builtin printf -v text '%b' "$text"
        fi
        __stdout_per_line_send "$text$newline"
    }

    printf() {
        local -
        set +xv
        if [[ "${1:-}" == -v ]] || ! __stdout_per_line_to_output; then
            builtin printf "$@"
            return
        fi
        local text status
        builtin printf -v text "$@"
        status=$?
        __stdout_per_line_send "$text"
        return "$status"
    }
fi
