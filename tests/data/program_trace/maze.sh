source ./interop.sh

move() {
  exec_interop move "${BASH_LINENO[0]}" "$@"
}

turn_left() {
  exec_interop turn_left "${BASH_LINENO[0]}" "$@"
}

can_move() {
  exec_interop can_move "${BASH_LINENO[0]}" "$@"
  [ "$INTEROP_REPLY" = true ]
}
