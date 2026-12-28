#!/usr/bin/env bash

# Synopsis:
# Test bin/build-program.sh and bin/run-program.sh with the programs in
# program-tests, and a stand-in for the caller on the other end of the two
# named pipes.

# Output:
# One line per test, and the differences for each test that fails.

# Example:
# ./bin/run-program-tests.sh

set -uo pipefail

# bin/run-program.sh sends this line before the program starts.
launched=$'@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.executed_lines\n'
exit_code=0

function fail {
  echo "${1}: failed"
  shift
  printf '%s\n' "$@"
  exit_code=1
}

# Each program is built in a copy of its folder, so the tests write nothing
# outside the temporary directory.
maze_dir="$(mktemp -d)"
cp program-tests/maze/* "${maze_dir}"
broken_dir="$(mktemp -d)"
cp program-tests/does-not-compile/* "${broken_dir}"
lines_dir="$(mktemp -d)"
cp program-tests/lines/* "${lines_dir}"
long_loop_dir="$(mktemp -d)"
cp program-tests/long-loop/* "${long_loop_dir}"

# The program that check runs.
program_dir="${maze_dir}"

# Runs the built program, answers each call with the next argument (or "ok"
# once they run out), and compares the calls, the output and the exit code.
# The calls it read are left in ${calls}.
function check {
  local name="${1}" expected_calls="${2}" expected_output="${3}" expected_exit_code="${4}"
  shift 4
  local work_dir line output actual_exit_code
  calls=""
  work_dir="$(mktemp -d)"
  mkfifo "${work_dir}/calls" "${work_dir}/replies"

  INTEROP_CALLS="${work_dir}/calls" INTEROP_REPLIES="${work_dir}/replies" \
    bin/run-program.sh "${program_dir}" > "${work_dir}/output" 2>&1 &
  local pid=$!

  # Opening the replies pipe for reading too means this never waits for a program that fails before it opens it.
  exec 3< "${work_dir}/calls" 4<> "${work_dir}/replies"
  while IFS= read -r line <&3; do
    calls+="${line}"$'\n'
    [[ "${line}" == @* ]] && continue
    printf '%b\n' "${1:-ok}" >&4
    shift || true
  done
  exec 3<&- 4>&-

  wait "${pid}"
  actual_exit_code=$?
  output="$(cat "${work_dir}/output")"

  if [[ ( "${expected_calls}" == "*" || "${calls}" == "${expected_calls}" ) && "${output}" == "${expected_output}" && "${actual_exit_code}" == "${expected_exit_code}" ]]; then
    echo "${name}: passed"
  else
    fail "${name}" \
      "calls: expected $(printf '%q' "${expected_calls}"), got $(printf '%q' "${calls}")" \
      "output: expected $(printf '%q' "${expected_output}"), got $(printf '%q' "${output}")" \
      "exit code: expected ${expected_exit_code}, got ${actual_exit_code}"
  fi
}

name="a program builds with no output"
build_output="$(bin/build-program.sh "${maze_dir}" 2>&1)"
build_exit_code=$?
if [[ "${build_exit_code}" == 0 && -z "${build_output}" && -f "${maze_dir}/build/main.jarr" ]]; then
  echo "${name}: passed"
else
  fail "${name}" "exit code: ${build_exit_code}" "output: ${build_output}"
fi

check "calls carry their lines and replies reach the program" \
  "${launched}"$'program_started\t0\n@line_started\t3\nmove\t3\n@line_started\t4\ncan_move\t4\n@line_started\t5\nturn_left\t5\n@line_started\t10\n' "finished" 0 \
  'ok' 'ok' 'ok\ttrue' 'ok'

check "a false reply takes the other branch" \
  "${launched}"$'program_started\t0\n@line_started\t3\nmove\t3\n@line_started\t4\ncan_move\t4\n@line_started\t7\nturn_right\t7\n@line_started\t10\n' "finished" 0 \
  'ok' 'ok' 'ok\tfalse' 'ok'

check "an error reply stops the program with exit code 1" \
  "${launched}"$'program_started\t0\n@line_started\t3\nmove\t3\n' "" 1 \
  'ok' 'error\tYou walked into a wall'

check "a done reply stops the program with exit code 0" \
  "${launched}"$'program_started\t0\n@line_started\t3\nmove\t3\n' "" 0 \
  'ok' 'done'

bin/build-program.sh "${lines_dir}" > /dev/null 2>&1
program_dir="${lines_dir}"

# A function's parameter is sent on its header's line, and a variable set from
# its result is sent on the calling line, after the function's own lines.
check "lines and variables are sent in order" \
  "${launched}"$'program_started\t0\n@line_started\t3\n@line_started\t8\n@variable_changed\t3\tn\t1\n@line_started\t4\nmove\t4\n@line_started\t5\n@variable_changed\t8\tsteps\t2\n@line_started\t9\n@variable_changed\t3\tn\t1\n@line_started\t4\nmove\t4\n@line_started\t5\n@variable_changed\t3\tn\t2\n@line_started\t4\nmove\t4\n@line_started\t5\n@variable_changed\t9\tsteps\t4\n@line_started\t10\n@variable_changed\t10\ti\t0\n@line_started\t11\nturn_left\t11\n@variable_changed\t10\ti\t1\n@line_started\t11\nturn_left\t11\n' "" 0

bin/build-program.sh "${long_loop_dir}" > /dev/null 2>&1
program_dir="${long_loop_dir}"

check "a long run stops sending lines after 10,000 and carries on" "*" "" 0
line_count="$(grep -c $'^@line_started\t' <<< "${calls}")"
if [[ "${line_count}" == 10000 && "${calls}" == *$'@lines_stopped\t4\nmove\t10\n' ]]; then
  echo "the line limit: passed"
else
  fail "the line limit" "lines sent: ${line_count}" "calls end with: $(tail -n 3 <<< "${calls}")"
fi

name="a compile error names its line and fails the build"
build_output="$(bin/build-program.sh "${broken_dir}" 2>&1)"
build_exit_code=$?
if [[ "${build_exit_code}" != 0 && "${build_output}" == *"main.arr:3:"* ]]; then
  echo "${name}: passed"
else
  fail "${name}" "exit code: ${build_exit_code}" "output: ${build_output}"
fi

exit ${exit_code}
