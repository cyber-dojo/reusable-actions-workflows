#!/usr/bin/env bash

# Tests for pull_image.sh, in the parent action dir, which pulls an image from
# its registry.
#
# Each test puts a stub docker first on the PATH, so no registry is contacted.

readonly my_dir="$(cd "$(dirname "${0}")" && pwd)"
readonly action_dir="$(cd "${my_dir}/.." && pwd)"
readonly shunit2_dir="${action_dir}/../hash-bare-image-stage/tests"
readonly SCRIPT="${action_dir}/pull_image.sh"
readonly IMAGE='244531986313.dkr.ecr.eu-central-1.amazonaws.com/spooler:60561e3'
readonly CONNECTION_RESET='failed to copy: read tcp 10.1.0.184:51488->52.219.209.10:443: read: connection reset by peer'

test_pulls_once_when_the_first_pull_succeeds()
{
  stub_docker 'exit 0'
  pull_image "${IMAGE}"
  assert_status_0
  assert_stderr_empty
  assert_calls "docker pull ${IMAGE}"
}

test_succeeds_and_prints_the_docker_error_when_only_the_first_pull_fails()
{
  stub_docker_failing_once_with "${CONNECTION_RESET}"
  pull_image "${IMAGE}"
  assert_status_0
  assert_stderr_includes "${CONNECTION_RESET}"
  assert_calls "docker pull ${IMAGE}" 'sleep 5' "docker pull ${IMAGE}"
}

test_fails_with_the_docker_error_after_five_failed_pulls_five_seconds_apart()
{
  stub_docker "$(printf '>&2 echo %q; exit 1' "${CONNECTION_RESET}")"
  pull_image "${IMAGE}"
  assert_status_equals 1
  assert_stderr_includes "${CONNECTION_RESET}"
  assert_calls \
    "docker pull ${IMAGE}" 'sleep 5' \
    "docker pull ${IMAGE}" 'sleep 5' \
    "docker pull ${IMAGE}" 'sleep 5' \
    "docker pull ${IMAGE}" 'sleep 5' \
    "docker pull ${IMAGE}"
}

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

# A docker whose first call prints the given error to stderr and exits 1, and
# whose later calls succeed, as a pull does when its connection is reset and
# the registry is then reachable.
stub_docker_failing_once_with()
{
  local -r fail_once='if [ ! -e "${0}.called" ]; then touch "${0}.called"; >&2 echo %q; exit 1; fi'
  stub_docker "$(printf "${fail_once}" "${1}")"
}

# Puts a docker whose every call runs the given bash commands, and a sleep
# that returns at once, in a stub_dir of their own. Each call adds its command
# line to the calls file there.
stub_docker()
{
  stub_dir="$(mktemp -d "${SHUNIT_TMPDIR}/stubs.XXXXXX")"
  printf '#!/usr/bin/env bash\necho "docker ${*}" >> %q\n%s\n' "${stub_dir}/calls" "${1}" > "${stub_dir}/docker"
  printf '#!/usr/bin/env bash\necho "sleep ${*}" >> %q\n' "${stub_dir}/calls" > "${stub_dir}/sleep"
  chmod +x "${stub_dir}/docker" "${stub_dir}/sleep"
}

# Runs the script on the given image with the stub docker, capturing its
# stdout, stderr and exit status for the assert_ functions.
pull_image()
{
  PATH="${stub_dir}:${PATH}" "${SCRIPT}" "${1}" >"${stdoutF}" 2>"${stderrF}"
  echo $? >"${statusF}"
}

# Asserts the stub docker and sleep were called with exactly the given command
# lines, in order.
assert_calls()
{
  assertEquals "$(printf '%s\n' "${@}")" "$(cat "${stub_dir}/calls")"
}

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

echo "::${0##*/}"
. "${shunit2_dir}/shunit2_helpers.sh"
. "${shunit2_dir}/shunit2"
