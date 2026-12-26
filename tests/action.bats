#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

setup() {
  ACTION="${BATS_TEST_DIRNAME}/../action.yml"
}

step() {
  STEP_NAME="$1" yq -r ".runs.steps[] | select(.name == strenv(STEP_NAME)) | $2" "${ACTION}"
}

@test "Every external action is pinned to a commit" {
  local uses count=0
  while IFS= read -r uses; do
    [[ "${uses}" =~ ^[A-Za-z0-9_./-]+@[a-f0-9]{40}$ ]]
    count=$((count + 1))
  done < <(yq -r '.runs.steps[] | select(has("uses")) | .uses' "${ACTION}")
  [ "${count}" -gt 0 ]
}

@test "Every run step uses the strict shell" {
  # A composite action has no "defaults.run.shell", so each step repeats it.
  yq -o=json "${ACTION}" | jq -e '[.runs.steps[] | select(has("run")) | .shell] | length > 0 and all(. == "bash -euo pipefail {0}")'
}

@test "Every input says whether it is required, and every optional one has a default" {
  yq -o=json "${ACTION}" | jq -e '.inputs | to_entries | all(.value | (.description | type) == "string" and
    if .required then has("default") | not else .required == false and (.default | type) == "string" end)'
}

@test "Every output comes from a value that a script writes" {
  local value count=0
  while IFS= read -r value; do
    [[ "${value}" =~ ^\$\{\{\ steps\.(prepare|report)\.outputs\.([a-z-]+)\ \}\}$ ]]
    grep -Eq "(^|[ \"])${BASH_REMATCH[2]}=" "${BATS_TEST_DIRNAME}/../scripts/${BASH_REMATCH[1]}.sh"
    count=$((count + 1))
  done < <(yq -r '.outputs[].value' "${ACTION}")
  [ "${count}" -gt 0 ]
}

@test "The README lists every input and output" {
  local section
  for section in inputs outputs; do
    diff <(SECTION="${section}" yq -r '.[strenv(SECTION)] | keys | .[]' "${ACTION}") \
      <(sed -n "/^## ${section^}$/,/^## /s/^| \`\([a-z-]*\)\`.*/\1/p" "${BATS_TEST_DIRNAME}/../README.md")
  done
}

@test "Every scanner has a step, and every script is used and executable" {
  local scanner script
  for scanner in semgrep opengrep bearer trivy sonarqube; do
    SCANNER="inputs.scanner == '${scanner}'" yq -e '[.runs.steps[] | select(.if // "" | contains(strenv(SCANNER)))] | length > 0' "${ACTION}"
  done
  for script in "${BATS_TEST_DIRNAME}"/../scripts/*.sh; do
    [ -x "${script}" ]
    grep -Fq "scripts/${script##*/}" "${ACTION}"
  done
}

@test "mise installs the pinned tools outside the checkout and ignores every configuration" {
  local tool name output
  while IFS='|' read -r name output; do
    [ "$(step "${name}" '.if')" = "steps.prepare.outputs.${output} != ''" ]
    [ "$(step "${name}" '.with.install_args')" = "\${{ steps.prepare.outputs.${output} }}" ]
    [ "$(step "${name}" '.with.working_directory')" = "\${{ steps.prepare.outputs.directory }}" ]
    [ "$(step "${name}" '.env.MISE_NO_CONFIG')" = true ]
    [ "$(step "${name}" '.env.MISE_TRUSTED_CONFIG_PATHS')" = "\${{ runner.temp }}" ]
    [ "$(step "${name}" '.with.add_shims_to_path')" = false ]
    [ "$(step "${name}" '.with.cache')" = true ]
  done << 'STEPS'
Set up the scanner with mise|scanner-tool
Set up reviewdog with mise|report-tool
STEPS
  for tool in OPENGREP BEARER REVIEWDOG; do
    [[ "$(step 'Check inputs' ".env.${tool}_VERSION")" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
  done
}

@test "The steps run the tools that the action installed" {
  [ "$(step 'Run Semgrep or Opengrep' '.env.TOOL')" = "\${{ steps.prepare.outputs.scanner-tool }}" ]
  [ "$(step 'Run Bearer' '.env.TOOL')" = "\${{ steps.prepare.outputs.scanner-tool }}" ]
  [ "$(step 'Report as pull request review comments' '.env.TOOL')" = "\${{ steps.prepare.outputs.report-tool }}" ]
  [[ "$(step 'Report as pull request review comments' '.run')" == *"| mise --no-config x \"\${TOOL}\" -- reviewdog -f=sarif -name=\"\${NAME}\" -reporter=github-pr-review -filter-mode=added" ]]
}

@test "mise --no-config ignores the scanned repository's configuration" {
  command -v mise > /dev/null || skip "mise is not installed"
  mkdir "${BATS_TEST_TMPDIR}/repo"
  cd "${BATS_TEST_TMPDIR}/repo" || return
  cat > mise.toml << 'TOML'
[env]
FROM_REPOSITORY = "loaded"
[hooks]
preinstall = "touch hook-ran"
[tools]
"aqua:example/does-not-exist" = "1.0.0"
TOML
  export MISE_TRUSTED_CONFIG_PATHS="${BATS_TEST_TMPDIR}"
  [ "$(mise env --json 2> /dev/null | jq -r .FROM_REPOSITORY)" = loaded ]
  # shellcheck disable=SC2016
  run --separate-stderr mise --no-config x -- bash -c 'echo "${FROM_REPOSITORY:-ignored}"'
  [ "${status}" -eq 0 ]
  [ "${output}" = ignored ]
  [ ! -e hook-ran ]
}

@test "Semgrep dependencies observe a one-day cooldown" {
  [ "$(step 'Run Semgrep or Opengrep' '.env.UV_EXCLUDE_NEWER')" = '1 day' ]
}

@test "Trivy reports every severity regardless of the repository's configuration" {
  [ "$(step 'Run Trivy' '.with."scan-type"')" = config ]
  [ "$(step 'Run Trivy' '.with.format')" = sarif ]
  [ "$(step 'Run Trivy' '.with."limit-severities-for-sarif"')" = true ]
  [ "$(step 'Run Trivy' '.env.TRIVY_SEVERITY')" = UNKNOWN,LOW,MEDIUM,HIGH,CRITICAL ]
  [ "$(step 'Run Trivy' '.env.TRIVY_EXIT_CODE')" = 0 ]
  [ "$(step 'Run Trivy' '.env.TRIVY_INCLUDE_NON_FAILURES')" = false ]
  [[ "$(step 'Run Trivy' '.env.TRIVY_MISCONFIG_SCANNERS')" == *'inputs.languages ||'* ]]
}

@test "The temporary SonarQube server is digest-pinned, wins over the caller's arguments, and is always removed" {
  [[ "$(step 'Start a temporary SonarQube server' '.env.SONARQUBE_IMAGE')" =~ ^sonarqube:[0-9.]+-community@sha256:[a-f0-9]{64}$ ]]
  [ "$(step 'Run SonarQube' '.with.args')" = "\${{ inputs.args }} \${{ steps.sonarqube.outputs.args }}" ]
  [ "$(step 'Remove the temporary SonarQube server' '.if')" = "always() && steps.sonarqube.outputs.container != ''" ]
}

@test "reviewdog is installed after the report is ready, and a failed installation does not stop the job" {
  [ "$(step 'Set up the scanner with mise' '."continue-on-error"')" = null ]
  [ "$(step 'Set up reviewdog with mise' '."continue-on-error"')" = true ]
  yq -o=json '[.runs.steps[].name]' "${ACTION}" \
    | jq -e 'index("Prepare the report") < index("Set up reviewdog with mise") and index("Set up reviewdog with mise") < index("Report as pull request review comments")'
}

@test "A rejected report does not fail the scan, but blocking findings do" {
  [ "$(step 'Report to GitHub code scanning' '."continue-on-error"')" = true ]
  [ "$(step 'Report as pull request review comments' '."continue-on-error"')" = true ]
  [ "$(step 'Enforce the severity threshold' '.if')" = "steps.report.outputs.blocking != '0'" ]
}

@test "Each scan owns its pull request comments" {
  # reviewdog deletes the outdated comments that carry the same name.
  [ "$(step 'Report as pull request review comments' '.env.NAME')" = "\${{ inputs.scanner }} / \${{ steps.prepare.outputs.category }}" ]
}

@test "Renovate tracks the versions that the action declares in its steps" {
  node --input-type=module - "${BATS_TEST_DIRNAME}/.." << 'JS'
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const root = process.argv[2];
const file = 'action.yml';
const action = readFileSync(`${root}/${file}`, 'utf8');
const found = JSON.parse(readFileSync(`${root}/.github/renovate.json`, 'utf8')).customManagers
  .filter(m => m.managerFilePatterns.some(p => new RegExp(p.replace(/^\/(.*)\/$/, '$1')).test(file)))
  .flatMap(m => [...action.matchAll(new RegExp(m.matchStrings[0], 'g'))].map(x => x.groups.depName));
assert.deepEqual(found.sort(), ['Bearer/bearer', 'Bearer/bearer-rules', 'opengrep/opengrep', 'reviewdog/reviewdog', 'sonarqube']);
JS
}
