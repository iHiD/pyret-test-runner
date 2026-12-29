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
launched=$'@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.structured_errors\tprograms.stdout_per_line\tprograms.executed_lines\n'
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
syntax_error_dir="$(mktemp -d)"
cp program-tests/syntax-error/* "${syntax_error_dir}"
runtime_error_dir="$(realpath "$(mktemp -d)")"
cp program-tests/runtime-error/* "${runtime_error_dir}"
lines_dir="$(mktemp -d)"
cp program-tests/lines/* "${lines_dir}"
long_loop_dir="$(mktemp -d)"
cp program-tests/long-loop/* "${long_loop_dir}"
prints_dir="$(mktemp -d)"
cp program-tests/prints/* "${prints_dir}"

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
  "${launched}"$'program_started\t0\n@line_started\t3\nmove\t3\n@line_started\t4\ncan_move\t4\n@line_started\t5\nturn_left\t5\n@line_started\t10\n@stdout_written\t10\tfinished\n' "" 0 \
  'ok' 'ok' 'ok\ttrue' 'ok'

check "a false reply takes the other branch" \
  "${launched}"$'program_started\t0\n@line_started\t3\nmove\t3\n@line_started\t4\ncan_move\t4\n@line_started\t7\nturn_right\t7\n@line_started\t10\n@stdout_written\t10\tfinished\n' "" 0 \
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

# Builds a program with the calls pipe open, and compares what the build sends and its exit code.
function check_build {
  local name="${1}" dir="${2}" expected_calls="${3}" expected_exit_code="${4}"
  local work_dir calls actual_exit_code
  work_dir="$(mktemp -d)"
  mkfifo "${work_dir}/calls"
  cat "${work_dir}/calls" > "${work_dir}/sent" &
  local reader=$!
  INTEROP_CALLS="${work_dir}/calls" bin/build-program.sh "${dir}" > /dev/null 2>&1
  actual_exit_code=$?
  wait "${reader}"
  calls="$(cat "${work_dir}/sent")"$'\n'
  if [[ "${calls}" == "${expected_calls}" && "${actual_exit_code}" == "${expected_exit_code}" ]]; then
    echo "${name}: passed"
  else
    fail "${name}" \
      "calls: expected $(printf '%q' "${expected_calls}"), got $(printf '%q' "${calls}")" \
      "exit code: expected ${expected_exit_code}, got ${actual_exit_code}"
  fi
}

bin/build-program.sh "${runtime_error_dir}" > /dev/null 2>&1
program_dir="${runtime_error_dir}"

check "a runtime error is sent with its type, place and stack" \
  "${launched}"$'program_started\t0\n@line_started\t3\n@line_started\t7\n@line_started\t11\nmove\t11\n@line_started\t12\n@variable_changed\t7\tn\t4\n@line_started\t8\n@variable_changed\t3\tn\t4\n@variable_changed\t3\tk\t0\n@line_started\t4\n@error_raised\truntime\t4\tmessage-exception\t/: division by zero, 4 0\tfile\tmain.arr\tstart_column\t3\tend_line\t4\tend_column\t8\n@error_frame_added\t4\tmain.arr\tshare\n@error_frame_added\t8\tmain.arr\tsplit\n@error_frame_added\t12\tmain.arr\t\n' \
  "$(printf '%s\n' "The run ended in error:" "" "/: division by zero, 4 0" "Pyret stack:" "  file://${runtime_error_dir}/main.arr: line 4, column 2" "  file://${runtime_error_dir}/main.arr: line 8, column 2" "  file://${runtime_error_dir}/main.arr: line 12, column 0")" 1

check_build "a syntax error is sent with its type and place" "${syntax_error_dir}" \
  "${launched}"$'@error_raised\tsyntax\t3\tparse-error-next-token\tPyret didn\'t understand your program around main.arr:3:9-3:10 \\nYou may need to add or remove some text to fix your program. \\nLook carefully before the highlighted text. \\nIs there a missing colon (`:`), comma (`,`), string marker (`"`), or keyword? \\nIs there something there that shouldn’t be?\tfile\tmain.arr\tstart_column\t10\tend_line\t3\tend_column\t11\n' 1

check_build "a compile error is sent with its type and place" "${broken_dir}" \
  "${launched}"$'@error_raised\tcompile\t3\tunbound-id\tThe name `stepz` at main.arr:3:5-3:10 is unbound. It is used but not previously defined.  You may need to run the program, or check dashes and capitalization in the name.\tfile\tmain.arr\tstart_column\t6\tend_line\t3\tend_column\t11\n' 1

bin/build-program.sh "${prints_dir}" > /dev/null 2>&1
program_dir="${prints_dir}"

# A print inside a function has its own line, and the print that called the
# function has the line of the call. Tabs and new lines are escaped.
check "each print is sent with its line" \
  "${launched}"$'program_started\t0\n@line_started\t3\n@line_started\t8\n@variable_changed\t3\tn\t21\n@line_started\t4\n@stdout_written\t4\tdoubling \n@line_started\t5\n@stdout_written\t8\t42\n@line_started\t9\nmove\t9\n@line_started\t10\n@variable_changed\t10\ti\t0\n@line_started\t11\n@stdout_written\t11\t0\n@variable_changed\t10\ti\t1\n@line_started\t11\n@stdout_written\t11\t1\n@line_started\t13\n@stdout_written\t13\ttab\\there\\n\n' "" 0

name="a compile error names its line and fails the build"
build_output="$(bin/build-program.sh "${broken_dir}" 2>&1)"
build_exit_code=$?
if [[ "${build_exit_code}" != 0 && "${build_output}" == *"main.arr:3:"* ]]; then
  echo "${name}: passed"
else
  fail "${name}" "exit code: ${build_exit_code}" "output: ${build_output}"
fi

exit ${exit_code}
