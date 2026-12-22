# Runs the standalone test suites: the rego policies, the bare image stage
# hash, the image digest read, the image pull, and where the Kosli credentials
# come from. Each keeps its own tests/ dir and runner so it can be exercised in
# isolation. `make test` runs them all, and is the one call CI gates on.

.PHONY: test test-provenance test-sbom test-bare-image-hash test-image-digest test-pull-image test-kosli-credentials

test: test-provenance test-sbom test-bare-image-hash test-image-digest test-pull-image test-kosli-credentials

test-provenance:
	./SDLC-CTRL-0002/tests/run_tests.sh

test-sbom:
	./SDLC-CTRL-0004/tests/run_tests.sh

# The instructions the hash-bare-image-stage action hashes into the bare
# image's cache key.
test-bare-image-hash:
	./.github/actions/hash-bare-image-stage/tests/run_tests.sh

# The digest a registry holds for an image the secure build workflows pushed.
test-image-digest:
	./.github/actions/read-image-digest/tests/run_tests.sh

# The pull of a pushed image that the secure build workflows save and upload.
test-pull-image:
	./.github/actions/pull-image/tests/run_tests.sh

# The secure build workflows and their attest-and-evaluate action get their
# Kosli credentials in one place: an OIDC exchange, or the API token secret.
test-kosli-credentials:
	./.github/actions/attest-and-evaluate/tests/run_tests.sh
