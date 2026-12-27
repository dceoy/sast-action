#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

setup() {
  WORKFLOW="${BATS_TEST_DIRNAME}/../.github/workflows/sast-scan.yml"
}

@test "The workflow enables every scanner by default and runs each through the action of the same commit" {
  local job scanner runs_on inputs
  while read -r job scanner runs_on inputs; do
    [ "$(yq -r ".on.workflow_call.inputs.\"use-${job}\".default" "${WORKFLOW}")" = true ]
    [ "$(yq -r ".jobs.\"${job}\".if" "${WORKFLOW}")" = "inputs.use-${job}" ]
    [ "$(yq -o=json -I=0 ".jobs.\"${job}\".permissions" "${WORKFLOW}")" = '{"contents":"read","security-events":"write","pull-requests":"write"}' ]
    [ "$(yq -r ".jobs.\"${job}\".\"runs-on\"" "${WORKFLOW}")" = "\${{ inputs.${runs_on} }}" ]
    # shellcheck disable=SC2016
    [ "$(yq -r ".jobs.\"${job}\".steps[-1].uses" "${WORKFLOW}")" = '$/.' ]
    [ "$(yq -r ".jobs.\"${job}\".steps[-1].with | to_entries | map(.key + \"=\" + (.value | sub(\"^.*inputs\.\", \"\") | sub(\" }}\", \"\"))) | join(\" \")" "${WORKFLOW}")" \
      = "scanner=${scanner} path=package-path ${inputs} fail-on=sast-fail-on report-to=sast-report-to scan-id=sast-scan-id" ]
  done << 'JOBS'
semgrep semgrep runs-on includes=includes file-names=sast-file-names exclude-cooldown-rules=semgrep-exclude-cooldown-rules
opengrep opengrep runs-on config=opengrep-config includes=includes file-names=sast-file-names exclude-rules=opengrep-exclude-rules
bearer bearer heavy-runs-on languages=bearer-languages
sonarqube sonarqube heavy-runs-on includes=includes args=sonarqube-args
trivy-misconfig trivy runs-on config=trivy-misconfig-config languages=trivy-misconfig-scanners
JOBS
  [ "$(yq -r '.jobs | length' "${WORKFLOW}")" = 5 ]
  [ "$(yq -r '.on.workflow_call.inputs."heavy-runs-on".default' "${WORKFLOW}")" = ubuntu-latest ]
  [ "$(yq -r '.on.workflow_call.inputs."runs-on".default' "${WORKFLOW}")" = ubuntu-slim ]
}

@test "The SonarQube job checks out the full history and takes no server, token, or quality gate" {
  [ "$(yq -o=json -I=0 '.jobs.sonarqube.steps[0].with' "${WORKFLOW}")" = '{"fetch-depth":0,"persist-credentials":false}' ]
  [ "$(yq -o=json -I=0 '.on.workflow_call.inputs | keys | map(select(test("^sonarqube-")))' "${WORKFLOW}")" = '["sonarqube-args"]' ]
  [ "$(yq -r '.on.workflow_call | has("secrets")' "${WORKFLOW}")" = false ]
}

@test "The README lists every workflow input" {
  # shellcheck disable=SC2016
  diff <(yq -r '.on.workflow_call.inputs | keys | .[]' "${WORKFLOW}") \
    <(sed -n '/^## Reusable workflow$/,/^## Scanners$/s/^| `\([a-z-]*\)`.*/\1/p' "${BATS_TEST_DIRNAME}/../README.md")
}
