#!/usr/bin/env bash
set -Eeuo pipefail

# Prints the digest, eg sha256:d8f17b..., an image's registry holds for it. A
# failed read is retried, and docker's error for it is printed to stderr. For a
# multi-platform image it is the digest of the index, not of any one platform's
# image.
#
# Use: image_digest.sh IMAGE
# eg:  image_digest.sh 244531986313.dkr.ecr.eu-central-1.amazonaws.com/creator:a447421

readonly IMAGE="${1}"
readonly my_dir="$(cd "$(dirname "${0}")" && pwd)"

# shellcheck source=../../../bin/lib-retry.sh
source "${my_dir}/../../../bin/lib-retry.sh"

# Prints the digest from one read of the registry. Fails if docker does, or if
# what docker prints holds no sha256 digest. Each step returns its own failure,
# as retry requires.
read_digest()
{
  local manifest digest
  manifest="$(docker buildx imagetools inspect "${IMAGE}" --format '{{ json .Manifest }}')" || return 1
  digest="$(jq --raw-output .digest <<< "${manifest}")" || return 1
  if [[ ! "${digest}" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    >&2 echo "ERROR: no sha256 digest for ${IMAGE} in: ${manifest}"
    return 1
  fi
  echo "${digest}"
}

retry read_digest
