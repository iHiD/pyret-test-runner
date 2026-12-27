#!/usr/bin/env bash

# Synopsis:
# Compile a program to JavaScript, once, so that run-program.sh can run it many times.

# Arguments:
# $1: absolute path to the folder that holds main.arr

# Output:
# Writes the standalone program to build/main.jarr in the folder.
# Exits with the compiler's exit code.

# Example:
# ./bin/build-program.sh /absolute/path/to/program/folder/

if [[ -z "$1" ]]; then
    echo "usage: ./bin/build-program.sh /absolute/path/to/program/folder/"
    exit 1
fi

if [ -n "${INTEROP_CALLS:-}" ]; then
    printf '@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\n' > "${INTEROP_CALLS}"
fi

input_dir="${1%/}"
compiler_dir="$(dirname "$(realpath "$(command -v pyret)")")/pyret-lang/build/ts-compiler"

cd "${input_dir}" || exit 1
mkdir -p build

# The pyret command starts a compile server that keeps running in the background.
# Calling the compiler itself leaves no process behind.
exec node --stack-size=8192 "${compiler_dir}/pyret.js" \
    --build-runnable main.arr \
    --outfile build/main.jarr \
    --compiled-dir build/compiled \
    --compiled-read-only-dir "${compiler_dir}/lib-compiled" \
    --standalone-file "${compiler_dir}/js/handalone.js" \
    -no-check-mode \
    -no-display-progress
