include file("maze.arr")

fun share(n, k):
  n / k
end

fun split(n):
  share(n, 0)
end

move()
split(4)
