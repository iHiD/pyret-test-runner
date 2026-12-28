provide *
import js-file("interop") as Interop

# Each function is made by the interop layer, so that a call carries the line of the code that makes it.

# Moves the character one cell forward.
move = Interop.world-function("move", 0, "")

# Turns the character 90 degrees to its left.
turn-left = Interop.world-function("turn_left", 0, "")

# Turns the character 90 degrees to its right.
turn-right = Interop.world-function("turn_right", 0, "")

# Says whether the cell ahead of the character is free.
can-move = Interop.world-function("can_move", 0, "boolean")

# Says whether the cell to the character's left is free.
can-turn-left = Interop.world-function("can_turn_left", 0, "boolean")

# Says whether the cell to the character's right is free.
can-turn-right = Interop.world-function("can_turn_right", 0, "boolean")
