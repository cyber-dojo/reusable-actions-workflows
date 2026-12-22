#!/usr/bin/env bash
set -Eeuo pipefail

# Pulls an image from its registry. A failed pull is retried, and docker's
# error for it is printed to stderr.
#
# Use: pull_image.sh IMAGE
# eg:  pull_image.sh 244531986313.dkr.ecr.eu-central-1.amazonaws.com/creator:a447421

readonly IMAGE="${1}"
readonly my_dir="$(cd "$(dirname "${0}")" && pwd)"

# shellcheck source=../../../bin/lib-retry.sh
source "${my_dir}/../../../bin/lib-retry.sh"

retry docker pull "${IMAGE}"
