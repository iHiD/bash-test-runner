source ./maze.sh

walk() {
  local steps=$1
  for ((step = 1; step <= steps; step++)); do
    move
  done
  walked=$((steps * 2))
}

next_count() {
  echo $(($1 + 1))
}

total=$(next_count 2)
walk "$total"
turn_left
name=$'a\tb'
