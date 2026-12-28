source ./maze.sh

walk() {
  echo "walking"
  move
}

echo "start"
walk
echo -e "a\tb"; turn_left; printf '%s\\%d\n' c 1
captured=$(echo "from a command substitution")
echo "$captured" | cat
