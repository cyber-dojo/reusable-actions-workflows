# Retries a command that talks to a registry, for scripts that source it, as a
# registry connection is sometimes reset. Defines retry.
#
# shellcheck shell=bash

readonly MAX_TRIES=5
readonly SECONDS_BETWEEN_TRIES=5

# Runs the given command until it succeeds, at most MAX_TRIES times. Returns
# the last try's exit status. Every try's output is left to reach the caller,
# so a failure's cause is seen even when a later try succeeds. A function given
# as the command must return its own failures, because bash ignores set -e in a
# function called on the left of &&.
retry()
{
  local try
  for ((try = 1; try < MAX_TRIES; try++)); do
    "${@}" && return 0
    sleep "${SECONDS_BETWEEN_TRIES}"
  done
  "${@}"
}
