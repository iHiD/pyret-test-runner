include file("maze.arr")

fun spin(n):
  when n > 0:
    spin(n - 1)
  end
end

spin(6000)
move()
