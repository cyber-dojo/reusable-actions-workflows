#!/usr/bin/env bash

# Tests that the secure build workflows get their Kosli credentials in one
# place, the attest-and-evaluate action, which makes every Kosli call. The
# action exchanges the job's GitHub identity token, as the named service
# account, for a short-lived Kosli token, once, directly before an unbroken
# block of Kosli steps. No API key is taken or exported anywhere.
#
# These tests read the YAML only. Whether Kosli accepts the exchange is shown
# by a real run of a calling repository's workflow.

readonly my_dir="$(cd "$(dirname "${0}")" && pwd)"
# shellcheck source=../../../../bin/lib-yq.sh
source "${my_dir}/../../../../bin/lib-yq.sh"

readonly ACTION='.github/actions/attest-and-evaluate/action.yml'
readonly WORKFLOWS=(
  '.github/workflows/secure-docker-build-from-bare-image.yml'
  '.github/workflows/secure-start-point-build.yml'
)
readonly EXCHANGE='kosli-dev/configure-kosli-credentials@ac98db7276f728abb270d9a2205015d8900fe929'

# A step is a Kosli step when a line of its run: starts a kosli command.
readonly KOSLI_STEP='def kosli_step: (.run // "") | split("\n") | any(test("^\\s*kosli\\s"));'

test_each_workflow_requires_a_service_account_input()
{
  # No default, so a caller that names no service account fails to start.
  for workflow in "${WORKFLOWS[@]}"; do
    assertEquals "${workflow}" \
      '{"required":true,"type":"string","has_default":false}' \
      "$(query "${workflow}" '.on.workflow_call.inputs.kosli_service_account
                               | {required: (.required // false), type, has_default: has("default")}')"
  done
}

test_neither_workflow_takes_an_api_token_secret()
{
  for workflow in "${WORKFLOWS[@]}"; do
    assertEquals "${workflow}" \
      'false' \
      "$(query "${workflow}" '.on.workflow_call.secrets // {} | has("kosli_api_token")')"
  done
}

test_no_env_block_in_either_workflow_sets_the_api_token()
{
  # The action's token reaches later steps through GITHUB_ENV. A step's env
  # beats GITHUB_ENV, and GitHub does not document how a job's or workflow's
  # env ranks against it, so no env block may carry KOSLI_API_TOKEN at all.
  for workflow in "${WORKFLOWS[@]}"; do
    assertEquals "${workflow}" \
      '[]' \
      "$(query "${workflow}" '[.env, (.jobs[] | .env, (.steps[]? | .env))]
                               | map(select(. != null and has("KOSLI_API_TOKEN")))')"
  done
}

test_each_workflow_passes_only_the_service_account_to_the_action()
{
  local -r expected="$(jq --null-input --compact-output '[{
    kosli_service_account: "${{ inputs.kosli_service_account }}",
    has_api_token: false
  }]')"
  for workflow in "${WORKFLOWS[@]}"; do
    assertEquals "${workflow}" \
      "${expected}" \
      "$(query "${workflow}" '[.jobs[].steps[]?
                               | select(.uses // "" | contains("/actions/attest-and-evaluate@"))
                               | .with | {kosli_service_account, has_api_token: has("kosli_api_token")}]')"
  done
}

test_the_action_requires_a_service_account_and_takes_no_api_token()
{
  local -r expected='{"kosli_service_account":{"required":true,"has_default":false},"has_api_token":false}'
  assertEquals \
    "${expected}" \
    "$(query "${ACTION}" '.inputs
                          | {kosli_service_account: (.kosli_service_account | {required, has_default: has("default")}),
                             has_api_token: has("kosli_api_token")}')"
}

test_the_action_runs_its_kosli_steps_as_one_unbroken_block()
{
  # Attest each thing before the decision that reads it from the trail.
  local -r expected="$(jq --null-input --compact-output '[
    "Attest artifact to Kosli",
    "Attest provenance facts to Kosli",
    "Evaluate SDLC-CTRL-0002 and record its decision",
    "Attest SBOM facts to Kosli",
    "Evaluate SDLC-CTRL-0004 and record its decision"
  ]')"
  assertEquals 'names' \
    "${expected}" \
    "$(query "${ACTION}" "${KOSLI_STEP}"' [.runs.steps[] | select(kosli_step) | .name]')"
  assertEquals 'unbroken' \
    'true' \
    "$(query "${ACTION}" "${KOSLI_STEP}"' .runs.steps | map(kosli_step) | indices(true)
                                        | . == [range(.[0]; .[0] + length)]')"
}

test_the_action_exchanges_for_a_token_directly_before_its_kosli_block()
{
  # The token lasts five minutes, so nothing but Kosli steps may follow it.
  local -r expected="$(jq --null-input --compact-output --arg uses "${EXCHANGE}" '{
    if: "${{ inputs.attest_to_kosli == '"'true'"' && (success() || failure()) }}",
    uses: $uses,
    with: {
      host: "${{ env.KOSLI_HOST }}",
      org: "${{ env.KOSLI_ORG }}",
      "service-account": "${{ inputs.kosli_service_account }}"
    }
  }')"
  assertEquals \
    "${expected}" \
    "$(query "${ACTION}" "${KOSLI_STEP}"' .runs.steps | .[(map(kosli_step) | indices(true)[0]) - 1]
                                        | {if, uses, with}')"
}

test_no_step_of_the_action_touches_an_api_token()
{
  # The exchange is the only source of the token, so a failed exchange fails
  # the job rather than falling back to a long-lived key.
  assertEquals \
    '[]' \
    "$(query "${ACTION}" '[.runs.steps[] | select(tostring | test("kosli_api_token|KOSLI_API_TOKEN")) | .name]')"
}

test_the_action_exchanges_exactly_once()
{
  assertEquals \
    '1' \
    "$(query "${ACTION}" '[.runs.steps[]
                           | select(.uses // "" | startswith("kosli-dev/configure-kosli-credentials@"))]
                          | length')"
}

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

# Prints, as compact JSON, the result of the jq filter $2 run over the YAML
# file $1, a path from the repository root.
query()
{
  _yq --output-format=json "${W}/${1}" | jq --compact-output "${2}"
}

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

echo "::${0##*/}"
. ${my_dir}/shunit2_helpers.sh
. ${my_dir}/shunit2
