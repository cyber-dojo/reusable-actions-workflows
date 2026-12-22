#!/usr/bin/env bash

# Tests for image_digest.sh, in the parent action dir, which prints the digest
# a registry holds for an image.
#
# Each test puts a stub docker first on the PATH, so no registry is contacted.
# The fixture is what docker buildx imagetools inspect genuinely prints for
# cyberdojo/creator:a447421, a two-platform index.

readonly my_dir="$(cd "$(dirname "${0}")" && pwd)"
readonly action_dir="$(cd "${my_dir}/.." && pwd)"
readonly shunit2_dir="${action_dir}/../hash-bare-image-stage/tests"
readonly SCRIPT="${action_dir}/image_digest.sh"
readonly IMAGE='244531986313.dkr.ecr.eu-central-1.amazonaws.com/creator:a447421'
readonly MANIFEST="${my_dir}/fixtures/creator-a447421.manifest.json"
readonly CONNECTION_RESET='ERROR: failed to copy: httpReadSeeker: failed open: failed to do request: read tcp 10.1.0.133:42038->52.219.170.194:443: read: connection reset by peer'

test_prints_the_digest_of_the_index_not_of_a_platform_in_it()
{
  stub_docker_printing "${MANIFEST}"
  image_digest "${IMAGE}"
  assert_status_0
  assert_stderr_empty
  assert_stdout_equals 'sha256:d8f17b55f5771b176694a748e603c57e436dff4fd7c6352589716e5355fbcdca'
}

test_prints_the_digest_and_the_docker_error_when_only_the_first_read_fails()
{
  stub_docker_failing_once_then_printing "${CONNECTION_RESET}" "${MANIFEST}"
  image_digest "${IMAGE}"
  assert_status_0
  assert_stderr_includes "${CONNECTION_RESET}"
  assert_stdout_equals 'sha256:d8f17b55f5771b176694a748e603c57e436dff4fd7c6352589716e5355fbcdca'
}

test_fails_with_the_docker_error_after_five_failed_reads_five_seconds_apart()
{
  local -r expected_calls=(
    'docker' 'sleep 5'
    'docker' 'sleep 5'
    'docker' 'sleep 5'
    'docker' 'sleep 5'
    'docker'
  )
  stub_docker_failing_with "${CONNECTION_RESET}"
  image_digest "${IMAGE}"
  assert_status_equals 1
  assert_stdout_empty
  assert_stderr_includes "${CONNECTION_RESET}"
  assertEquals "$(printf '%s\n' "${expected_calls[@]}")" "$(cat "${stub_dir}/calls")"
}

test_fails_with_what_docker_printed_when_it_holds_no_digest()
{
  local -r no_digest='{"schemaVersion":2,"mediaType":"application/vnd.oci.image.index.v1+json"}'
  stub_docker "$(printf 'echo %q' "${no_digest}")"
  image_digest "${IMAGE}"
  assert_status_equals 1
  assert_stdout_empty
  assert_stderr_includes "ERROR: no sha256 digest for ${IMAGE} in: ${no_digest}"
}

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

# A docker whose every call prints the given file to stdout, as buildx does
# with the manifest it reads.
stub_docker_printing()
{
  stub_docker "$(printf 'cat %q' "${1}")"
}

# A docker whose every call prints the given error to stderr and exits 1, as
# buildx does when a registry read fails.
stub_docker_failing_with()
{
  stub_docker "$(printf '>&2 echo %q; exit 1' "${1}")"
}

# A docker whose first call prints the given error to stderr and exits 1, and
# whose later calls print the given file to stdout, as buildx does when a
# registry read fails and then recovers.
stub_docker_failing_once_then_printing()
{
  local -r fail_once='if [ ! -e "${0}.called" ]; then touch "${0}.called"; >&2 echo %q; exit 1; fi'
  stub_docker "$(printf "${fail_once}; cat %q" "${1}" "${2}")"
}

# Puts a docker whose every call runs the given bash commands, and a sleep
# that returns at once, in a stub_dir of their own. Each call adds a line to
# the calls file there: docker, or sleep and its seconds.
stub_docker()
{
  stub_dir="$(mktemp -d "${SHUNIT_TMPDIR}/stubs.XXXXXX")"
  printf '#!/usr/bin/env bash\necho docker >> %q\n%s\n' "${stub_dir}/calls" "${1}" > "${stub_dir}/docker"
  printf '#!/usr/bin/env bash\necho "sleep ${1}" >> %q\n' "${stub_dir}/calls" > "${stub_dir}/sleep"
  chmod +x "${stub_dir}/docker" "${stub_dir}/sleep"
}

# Runs the script on the given image with the stub docker, capturing its
# stdout, stderr and exit status for the assert_ functions.
image_digest()
{
  PATH="${stub_dir}:${PATH}" "${SCRIPT}" "${1}" >"${stdoutF}" 2>"${stderrF}"
  echo $? >"${statusF}"
}

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

echo "::${0##*/}"
. "${shunit2_dir}/shunit2_helpers.sh"
. "${shunit2_dir}/shunit2"
