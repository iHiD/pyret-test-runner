include file("maze.arr")

fun walk(n) block:
  move()
  n * 2
end

var steps = walk(1)
steps := walk(walk(1))
for each(i from range(0, 2)):
  turn-left()
end
