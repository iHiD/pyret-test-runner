include file("maze.arr")

move()
if can-move():
  turn-left()
else:
  turn-right()
end

print("finished")
