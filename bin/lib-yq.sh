# Resolves a yq to run, for scripts that source it. Defines _yq and W, the
# path prefix arguments must carry (the repository root under Docker).
#
# shellcheck shell=bash
# shellcheck source-path=SCRIPTDIR

ROOT_DIR="$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"

# shellcheck source=../test.env
source "${ROOT_DIR}/test.env"

# mikefarah/yq, the yq the GitHub ubuntu runners carry. Its image is
# multi-arch, so it runs natively on Apple Silicon.
YQ_IMAGE="mikefarah/yq:${YQ_VERSION}"

if command -v yq >/dev/null 2>&1; then
    native="$(command yq --version | awk '{ print $NF }')"
    if [[ "${native#v}" != "${YQ_VERSION}" ]]; then
        echo "warning: yq ${native} on PATH, test.env pins ${YQ_VERSION}" >&2
    fi
    # Runs the yq on PATH.
    _yq() { command yq "$@"; }
    # shellcheck disable=SC2034  # read by the sourcing script
    W="${ROOT_DIR}"
else
    # Runs the pinned yq image, with the repository root mounted at /w.
    # -i forwards stdin, for yq reading a document piped to it.
    _yq() { docker run --rm -i -v "${ROOT_DIR}:/w" "${YQ_IMAGE}" "$@"; }
    # shellcheck disable=SC2034  # read by the sourcing script
    W="/w"
fi
