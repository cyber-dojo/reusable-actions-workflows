#!/usr/bin/env bash

# Tests that the secure build workflows get their Kosli credentials in one
# place, the attest-and-evaluate action, which makes every Kosli call. With a
# service account named, the action exchanges the job's GitHub identity token
# for a short-lived Kosli token, once, directly before an unbroken block of
# Kosli steps. With none named, it exports the kosli_api_token secret instead.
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

test_each_workflow_takes_an_optional_service_account_input()
{
  for workflow in "${WORKFLOWS[@]}"; do
    assertEquals "${workflow}" \
      '{"required":false,"type":"string","default":""}' \
      "$(query "${workflow}" '.on.workflow_call.inputs.kosli_service_account
                               | {required: (.required // false), type, default}')"
  done
}

test_each_workflow_makes_the_api_token_secret_optional()
{
  for workflow in "${WORKFLOWS[@]}"; do
    assertEquals "${workflow}" \
      'false' \
      "$(query "${workflow}" '.on.workflow_call.secrets.kosli_api_token.required')"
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

test_each_workflow_passes_both_credentials_to_the_action()
{
  local -r expected="$(jq --null-input --compact-output '[{
    kosli_service_account: "${{ inputs.kosli_service_account }}",
    kosli_api_token: "${{ secrets.kosli_api_token }}"
  }]')"
  for workflow in "${WORKFLOWS[@]}"; do
    assertEquals "${workflow}" \
      "${expected}" \
      "$(query "${workflow}" '[.jobs[].steps[]?
                               | select(.uses // "" | contains("/actions/attest-and-evaluate@"))
                               | .with | {kosli_service_account, kosli_api_token}]')"
  done
}

test_the_action_takes_both_credentials_as_optional_inputs()
{
  local -r expected='{"kosli_service_account":{"required":false,"default":""},"kosli_api_token":{"required":false,"default":""}}'
  assertEquals \
    "${expected}" \
    "$(query "${ACTION}" '.inputs | {kosli_service_account, kosli_api_token}
                          | map_values({required, default})')"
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
    if: "${{ inputs.attest_to_kosli == '"'true'"' && inputs.kosli_service_account != '"''"' && (success() || failure()) }}",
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

test_the_action_exports_the_api_token_only_when_no_service_account_is_named()
{
  # Directly before the exchange, so exactly one of the two runs.
  local -r expected="$(jq --null-input --compact-output '{
    if: "${{ inputs.attest_to_kosli == '"'true'"' && inputs.kosli_service_account == '"''"' && (success() || failure()) }}",
    env: {API_KEY: "${{ inputs.kosli_api_token }}"},
    run: "echo \"KOSLI_API_TOKEN=${API_KEY}\" >> \"${GITHUB_ENV}\"\n"
  }')"
  assertEquals \
    "${expected}" \
    "$(query "${ACTION}" "${KOSLI_STEP}"' .runs.steps | .[(map(kosli_step) | indices(true)[0]) - 2]
                                        | {if, env, run}')"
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
