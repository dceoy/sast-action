# sast-action

[![CI](https://github.com/dceoy/sast-action/actions/workflows/ci.yml/badge.svg)](https://github.com/dceoy/sast-action/actions/workflows/ci.yml)

Scan code in GitHub Actions with Semgrep, Opengrep, Bearer, SonarQube, or Trivy,
report the findings on GitHub, and fail on the chosen severity.

## Quick start

Create `.github/workflows/sast.yml`:

<!-- prettier-ignore -->
```yaml
---
name: SAST
on:
  pull_request:
  push:
    branches:
      - main
permissions: {}
jobs:
  sast:
    permissions:
      contents: read
      security-events: write
    strategy:
      fail-fast: false
      matrix:
        scanner:
          - semgrep
          - opengrep
          - bearer
          - sonarqube
          - trivy
    runs-on: ubuntu-latest
    steps:
      - name: Checkout repository
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1
        with:
          fetch-depth: 0
          persist-credentials: false
      - name: Scan with ${{ matrix.scanner }}
        uses: dceoy/sast-action@4d1b7abc38336ef39fe7a8d02279011d3738ecd0  # v0.2.0
        with:
          scanner: ${{ matrix.scanner }}
```

This example is for a public repository. In a private repository, replace
`security-events: write` with `pull-requests: write` to get the findings as pull
request review comments; see [Reports](#reports).

## Reusable workflow

[`sast-scan.yml`](.github/workflows/sast-scan.yml) checks out the
repository and runs every scanner, each in its own job:

<!-- prettier-ignore -->
```yaml
---
name: SAST
on:
  pull_request:
  push:
    branches:
      - main
permissions: {}
jobs:
  sast:
    permissions:
      contents: read
      security-events: write
      pull-requests: write
    uses: dceoy/sast-action/.github/workflows/sast-scan.yml@4d1b7abc38336ef39fe7a8d02279011d3738ecd0  # v0.2.0
```

The caller must grant all three permissions, whichever way the findings are
reported. The workflow does not request `actions: read`, so in a private repository
use `pr-review` (the `auto` choice there), or run the action directly for code scanning.

| Input                            | Default         | Description                                                                  |
| -------------------------------- | --------------- | ---------------------------------------------------------------------------- |
| `package-path`                   | `.`             | Action input `path`.                                                         |
| `includes`                       | Empty           | Action input `includes` (Semgrep, Opengrep, SonarQube).                      |
| `sast-file-names`                | Empty           | Action input `file-names` (Semgrep, Opengrep).                               |
| `use-semgrep`                    | `true`          | Whether to run Semgrep.                                                      |
| `semgrep-exclude-cooldown-rules` | `false`         | Action input `exclude-cooldown-rules` (Semgrep).                             |
| `use-opengrep`                   | `true`          | Whether to run Opengrep.                                                     |
| `opengrep-config`                | Empty           | Action input `config` (Opengrep).                                            |
| `opengrep-exclude-rules`         | Empty           | Action input `exclude-rules` (Opengrep).                                     |
| `use-bearer`                     | `true`          | Whether to run Bearer.                                                       |
| `bearer-languages`               | Empty           | Action input `languages` (Bearer).                                           |
| `use-sonarqube`                  | `true`          | Whether to run SonarQube.                                                    |
| `sonarqube-args`                 | Empty           | Action input `args` (SonarQube).                                             |
| `use-trivy-misconfig`            | `true`          | Whether to run Trivy.                                                        |
| `trivy-misconfig-scanners`       | Empty           | Action input `languages` (Trivy).                                            |
| `trivy-misconfig-config`         | Empty           | Action input `config` (Trivy).                                               |
| `sast-fail-on`                   | `error`         | Action input `fail-on`.                                                      |
| `sast-report-to`                 | `auto`          | Action input `report-to`.                                                    |
| `sast-scan-id`                   | Derived         | Action input `scan-id`.                                                      |
| `heavy-runs-on`                  | `ubuntu-latest` | Runner label for Bearer and SonarQube, which needs Docker, gpg, and dirmngr. |
| `runs-on`                        | `ubuntu-slim`   | Runner label for Semgrep, Opengrep, and Trivy.                               |

## Scanners

| `scanner`   | Finds                                            | Inputs of its own                                                             |
| ----------- | ------------------------------------------------ | ----------------------------------------------------------------------------- |
| `semgrep`   | Vulnerabilities, with Semgrep OSS                | `config`, `includes`, `file-names`, `exclude-rules`, `exclude-cooldown-rules` |
| `opengrep`  | Vulnerabilities, with Opengrep                   | Same as `semgrep`                                                             |
| `bearer`    | Vulnerabilities, with pinned Bearer rules        | `languages`                                                                   |
| `sonarqube` | Vulnerabilities, on a temporary SonarQube server | `includes`, `args`                                                            |
| `trivy`     | Infrastructure as code misconfigurations         | `config`, `languages`                                                         |

One step runs one scanner. The action rejects an input that the scanner does not support.

`sonarqube` needs a runner with Docker and the full Git history
(`fetch-depth: 0`). It does not support SonarQube Cloud, SonarQube Server, or
quality gates.

## Inputs

| Input                    | Default  | Description                                                                                          |
| ------------------------ | -------- | ---------------------------------------------------------------------------------------------------- |
| `scanner`                | Required | `semgrep`, `opengrep`, `bearer`, `sonarqube`, or `trivy`.                                            |
| `path`                   | `.`      | Directory to scan.                                                                                   |
| `config`                 | Empty    | Newline-separated rule sources (empty means `p/default`), or the path to a Trivy configuration file. |
| `includes`               | Empty    | Newline-separated file name patterns to scan. Empty scans every supported file.                      |
| `file-names`             | Empty    | Newline-separated Git pathspecs. When set, only the matching tracked files are scanned.              |
| `exclude-rules`          | Empty    | Newline-separated rule IDs to skip.                                                                  |
| `exclude-cooldown-rules` | `false`  | `true` skips the `p/default` rules about dependency cooldown and minimum release age.                |
| `languages`              | Empty    | Comma-separated languages (Bearer) or file types (Trivy) to scan. Empty scans every supported one.   |
| `args`                   | Empty    | Additional SonarScanner CLI arguments, for example `-Dsonar.sources=src`.                            |
| `fail-on`                | `error`  | Minimum severity that fails the scan: `error`, `warning`, `info`, or `none`.                         |
| `report-to`              | `auto`   | `code-scanning`, `pr-review`, or `auto`.                                                             |
| `scan-id`                | Derived  | Stable name for the scan, unique among the repository's scans by the same scanner.                   |

## Outputs

| Output              | Description                                                                                                   |
| ------------------- | ------------------------------------------------------------------------------------------------------------- |
| `findings`          | Number of findings, whatever their severity.                                                                  |
| `blocking-findings` | Number of findings at or above `fail-on`.                                                                     |
| `report-to`         | `code-scanning` or `pr-review`, as selected by the input. Empty when only the job summary lists the findings. |
| `sarif-file`        | Absolute path to the SARIF report in the runner's temporary directory.                                        |

The outputs are also set when findings fail the step, so read them in a later step
with `if: always()`. When the scan itself fails, all but `report-to` are empty.

## Reports

The job summary always lists the findings. `report-to` selects where else they go:

- `code-scanning` uploads them to GitHub code scanning and needs
  `security-events: write`. In a private repository, it also needs
  `actions: read`.
- `pr-review` posts them as pull request review comments and needs
  `pull-requests: write`. Outside pull requests, only the summary is written.
- `auto` uses code scanning in public repositories and pull request review
  comments elsewhere.

A rejected report does not fail the job; findings at or above `fail-on` do.
The report omits code snippets. It hides messages and fixes only for rules whose ID
contains a word such as `secret`, `credential`, `hardcoded`, or `api-key`, so a
custom rule that quotes a matched secret needs such a word in its ID.

Without `scan-id`, the scan's name comes from the workflow name and the inputs.
Set `scan-id` to keep tracking the same findings after you change either one.

## Runtime

The scanners and reviewdog are pinned, except Semgrep: `uvx` installs its newest
release that is at least one day old. The runner needs Bash, Git, `jq`, and
network access.

## License

[AGPL-3.0](LICENSE)
