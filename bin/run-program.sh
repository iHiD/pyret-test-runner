#!/usr/bin/env bash

# Synopsis:
# Run a program that build-program.sh has compiled, once.

# Arguments:
# $1: absolute path to the folder that holds main.arr

# Environment:
# INTEROP_CALLS and INTEROP_REPLIES are passed through to the program, if they are set.

# Output:
# The program's own stdout and stderr.
# Exits with the program's exit code.

# Example:
# ./bin/run-program.sh /absolute/path/to/program/folder/

if [[ -z "$1" ]]; then
    echo "usage: ./bin/run-program.sh /absolute/path/to/program/folder/"
    exit 1
fi

input_dir="${1%/}"
pyret_dir="$(dirname "$(realpath "$(command -v pyret)")")"

cd "${input_dir}" || exit 1

# The standalone program loads a few packages that are installed next to Pyret.
NODE_PATH="${pyret_dir}/node_modules" exec node build/main.jarr
