# Runs the standalone test suites: the rego policies, the bare image stage
# hash, and where the Kosli credentials come from. Each keeps its own tests/
# dir (shunit2 helpers, fixtures, runner) so it can be exercised in
# isolation. `make test` runs them all, and is the one call CI gates on.

.PHONY: test test-provenance test-sbom test-bare-image-hash test-kosli-credentials

test: test-provenance test-sbom test-bare-image-hash test-kosli-credentials

test-provenance:
	./SDLC-CTRL-0002/tests/run_tests.sh

test-sbom:
	./SDLC-CTRL-0004/tests/run_tests.sh

# The instructions the hash-bare-image-stage action hashes into the bare
# image's cache key.
test-bare-image-hash:
	./.github/actions/hash-bare-image-stage/tests/run_tests.sh

# The secure build workflows and their attest-and-evaluate action get their
# Kosli credentials in one place: an OIDC exchange, or the API token secret.
test-kosli-credentials:
	./.github/actions/attest-and-evaluate/tests/run_tests.sh
