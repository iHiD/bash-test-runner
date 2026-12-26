# The reply to each call is left in INTEROP_REPLY.

exec 3>"$INTEROP_CALLS" 4<"$INTEROP_REPLIES"

exec_interop() {
  local message="$1"$'\t'"$2" status
  shift 2
  for arg in "$@"; do
    message+=$'\t'"$arg"
  done
  echo "$message" >&3

  IFS=$'\t' read -r status INTEROP_REPLY <&4
  [ "$status" = done ] && exit 0
  [ "$status" = ok ] || exit 1
}

exec_interop program_started 0
