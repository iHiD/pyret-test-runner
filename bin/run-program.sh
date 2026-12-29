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
support_dir="$(dirname "$(realpath "${BASH_SOURCE[0]}")")/../program-support"

cd "${input_dir}" || exit 1

features='tests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.structured_errors\tprograms.stdout_per_line'
# errors.js sends a runtime error, and stdout.js sends each print, on the calls pipe.
hooks=(-r "${support_dir}/errors.js" -r "${support_dir}/stdout.js")
if [ "$(cat build/tracing 2> /dev/null)" == "traced" ]; then
    features+='\tprograms.executed_lines'
    hooks+=(-r "${support_dir}/trace.js")
fi

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\t%b\n' "${features}" >&9
fi

# The standalone program loads a few packages that are installed next to Pyret.
NODE_PATH="${pyret_dir}/node_modules" exec node "${hooks[@]}" build/main.jarr
