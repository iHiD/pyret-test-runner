#!/usr/bin/env bash

# Synopsis:
# Compile a program to JavaScript, once, so that run-program.sh can run it many times.

# Arguments:
# $1: absolute path to the folder that holds main.arr

# Output:
# Writes the standalone program to build/main.jarr in the folder, traced if it can be.
# Exits with the compiler's exit code.

# Example:
# ./bin/build-program.sh /absolute/path/to/program/folder/

if [[ -z "$1" ]]; then
    echo "usage: ./bin/build-program.sh /absolute/path/to/program/folder/"
    exit 1
fi

# The calls pipe stays open while the compiler runs, so a caller that reads
# the pipe until it closes reads everything the build sends.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.structured_errors\tprograms.stdout_per_line\tprograms.executed_lines\n' >&9
fi

input_dir="${1%/}"
compiler_dir="$(dirname "$(realpath "$(command -v pyret)")")/pyret-lang/build/ts-compiler"
support_dir="$(dirname "$(realpath "${BASH_SOURCE[0]}")")/../program-support"

cd "${input_dir}" || exit 1
mkdir -p build

# The pyret command starts a compile server that keeps running in the background.
# Calling the compiler itself leaves no process behind.
# Arguments: the folder for the compiled modules, then any options for Node.
function compile {
    local compiled_dir="${1}"
    shift
    node --stack-size=8192 "$@" "${compiler_dir}/pyret.js" \
        --build-runnable main.arr \
        --outfile build/main.jarr \
        --compiled-dir "${compiled_dir}" \
        --compiled-read-only-dir "${compiler_dir}/lib-compiled" \
        --standalone-file "${support_dir}/handalone.js" \
        -no-check-mode \
        -no-display-progress
}

# The traced build keeps its compiled modules apart, so neither build reuses the other's.
# If it fails, the plain build gives the student's own errors, or a program that runs untraced.
# run-program.sh reads build/tracing to know which one it runs.
# errors-compile.js sends each syntax and compile error on the calls pipe, so the
# traced build runs without the pipe, and only the plain build sends them.
if INTEROP_CALLS="" compile build/traced -r "${support_dir}/trace-compile.js" -r "${support_dir}/errors-compile.js" > /dev/null 2>&1; then
    echo traced > build/tracing
    exit 0
fi
echo untraced > build/tracing
compile build/compiled -r "${support_dir}/errors-compile.js"
