# Sends each line of main.sh that runs, and the variables each line changes,
# to the caller. bin/run-program.sh names this file in BASH_ENV, so bash runs
# it before main.sh.

unset BASH_ENV

__trace_limit=10000
__trace_value_limit=100
__trace_count=0
exec {__trace_fd}>"$INTEROP_CALLS"

# A variable is any word in main.sh that names one. The variables that are
# already set, such as PATH, are left out, and so are the ones that some
# function declares as local, once that function returns.
declare -A __trace_values=() __trace_skip=() __trace_locals=()
for __trace_name in $(compgen -v); do
    __trace_skip[$__trace_name]=1
done
mapfile -t __trace_names < <(grep -oE '[A-Za-z_][A-Za-z0-9_]*' main.sh | sort -u)
for __trace_name in $(grep -oE '(local|declare|typeset)( -[a-zA-Z]+)* +[A-Za-z_][A-Za-z0-9_]*' main.sh | grep -oE '[A-Za-z_][A-Za-z0-9_]*$'); do
    __trace_locals[$__trace_name]=1
done
__trace_names=($(for __trace_name in "${__trace_names[@]}"; do
    [[ ${__trace_skip[$__trace_name]} || $__trace_name == __trace* ]] || echo "$__trace_name"
done))
unset __trace_name __trace_skip

# The line each level of the stack is on, and the commands it has run on that line.
__trace_lines=() __trace_commands=()
__trace_depth=1
__trace_last_command=

# The functions' own variables start with __trace, so they can't hide the
# program's variables of the same name.
__trace_send() {
    local __trace_field __trace_message="@$1"
    shift
    for __trace_field in "$@"; do
        __trace_field=${__trace_field//\\/\\\\}
        __trace_field=${__trace_field//$'\t'/\\t}
        __trace_field=${__trace_field//$'\n'/\\n}
        __trace_message+=$'\t'"${__trace_field//$'\r'/\\r}"
    done
    printf '%s\n' "$__trace_message" >&"$__trace_fd"
}

__trace_value() {
    local __trace_attributes=${!1@a} __trace_key __trace_string=
    if [[ $__trace_attributes == *a* ]]; then
        local -n __trace_array=$1
        __trace_string="(${__trace_array[*]})"
    elif [[ $__trace_attributes == *A* ]]; then
        local -n __trace_array=$1
        for __trace_key in "${!__trace_array[@]}"; do
            __trace_string+="${__trace_string:+ }[$__trace_key]=${__trace_array[$__trace_key]}"
        done
        __trace_string="($__trace_string)"
    else
        __trace_string=${!1}
    fi
    __trace_text=${__trace_string:0:__trace_value_limit}
}

# On a return, a function's locals go back to the values they hid, which
# the program didn't change.
__trace_record_changes() {
    local __trace_line=$1 __trace_returned=$2 __trace_name
    for __trace_name in "${__trace_names[@]}"; do
        if [[ -v $__trace_name ]]; then
            __trace_value "$__trace_name"
        elif [[ -v __trace_values[$__trace_name] ]]; then
            unset "__trace_values[$__trace_name]"
            continue
        else
            continue
        fi
        [[ -v __trace_values[$__trace_name] && ${__trace_values[$__trace_name]} == "$__trace_text" ]] && continue
        __trace_values[$__trace_name]=$__trace_text
        [[ $__trace_returned && ${__trace_locals[$__trace_name]} ]] && continue
        __trace_send variable_changed "$__trace_line" "$__trace_name" "$__trace_text"
    done
}

# The program may turn on set -u, and the tracer reads elements that may be
# unset, so each trap turns it off until it returns.
__trace_step() {
    local -
    set +u
    [[ ${BASH_SOURCE[1]} == main.sh ]] || return 0
    local __trace_at=$((${#FUNCNAME[@]} - 1)) __trace_line=${BASH_LINENO[0]} __trace_command=$1

    # Bash runs the trap once more as the program exits, on line 1 and with
    # the last command again. __trace_finish deals with the exit.
    if ((__trace_line == 1)) && [[ $__trace_command == "$__trace_last_command" && ${__trace_lines[__trace_at]} != 1 ]]; then
        return 0
    fi
    __trace_last_command=$__trace_command

    if ((__trace_at < __trace_depth)); then
        __trace_record_changes "${__trace_lines[__trace_depth]}" returned
        unset "__trace_lines[__trace_depth]" "__trace_commands[__trace_depth]"
    elif ((__trace_at > __trace_depth)); then
        # Bash runs the trap once as it enters a function, on the line that defines it.
        __trace_depth=$__trace_at
        __trace_lines[__trace_at]=$__trace_line
        __trace_commands[__trace_at]=$'\n'"$__trace_command"$'\n'
        return 0
    fi
    __trace_depth=$__trace_at
    __trace_record_changes "${__trace_lines[__trace_at]}"

    # Several commands on one line are one run of it, until one of them runs again.
    if [[ ${__trace_lines[__trace_at]} == "$__trace_line" && ${__trace_commands[__trace_at]} != *$'\n'"$__trace_command"$'\n'* ]]; then
        __trace_commands[__trace_at]+="$__trace_command"$'\n'
        return 0
    fi
    if ((++__trace_count > __trace_limit)); then
        trap - DEBUG
        __trace_send lines_stopped "$__trace_line"
        return 0
    fi
    __trace_send line_started "$__trace_line"
    __trace_lines[__trace_at]=$__trace_line
    __trace_commands[__trace_at]=$'\n'"$__trace_command"$'\n'
}

# The program's last line has no line after it, so its changes are sent when
# the program ends without an error.
__trace_finish() {
    local __trace_status=$?
    local -
    set +u
    trap - DEBUG
    ((__trace_status == 0 && __trace_count <= __trace_limit)) && __trace_record_changes "${__trace_lines[__trace_depth]}"
    return $__trace_status
}

set -o functrace
trap '__trace_finish' EXIT
trap '__trace_step "$BASH_COMMAND"' DEBUG
