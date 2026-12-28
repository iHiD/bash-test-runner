# Bash runs this before main.sh, because bin/run-program.sh names it in
# BASH_ENV. The tracer comes last, so that its DEBUG trap starts just before
# main.sh, and it leaves out this file's variable as one that was already set.

__bash_env_dir="${BASH_ENV%/*}"
source "$__bash_env_dir/stdout_per_line.sh"
source "$__bash_env_dir/trace_lines.sh"
