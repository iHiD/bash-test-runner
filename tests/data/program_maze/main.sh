source ./maze.sh

echo "Setting off"
move
turn_left
if can_move; then
  move
fi
exit 3
