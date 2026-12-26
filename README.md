# sast-action

[![CI](https://github.com/dceoy/sast-action/actions/workflows/ci.yml/badge.svg)](https://github.com/dceoy/sast-action/actions/workflows/ci.yml)

Scan code in GitHub Actions with Semgrep, Opengrep, Bearer, SonarQube, or Trivy,
report the findings on GitHub, and fail on the chosen severity.

## Quick start

Create `.github/workflows/sast.yml`. No release has been published yet, so
replace `FULL_COMMIT_SHA` with a reviewed `dceoy/sast-action` commit SHA.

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
        uses: dceoy/sast-action@FULL_COMMIT_SHA
        with:
          scanner: ${{ matrix.scanner }}
```

This example is for a public repository. In a private repository, replace
`security-events: write` with `pull-requests: write` to get the findings as pull
request review comments; see [Reports](#reports).

One step runs one scanner. The reusable workflow
[`sast-scan.yml`](https://github.com/dceoy/gha-for-devops/blob/main/.github/workflows/sast-scan.yml)
in `dceoy/gha-for-devops` runs all of them.

## Scanners

| `scanner`   | Finds                                            | Inputs of its own                                                             |
| ----------- | ------------------------------------------------ | ----------------------------------------------------------------------------- |
| `semgrep`   | Vulnerabilities, with Semgrep OSS                | `config`, `includes`, `file-names`, `exclude-rules`, `exclude-cooldown-rules` |
| `opengrep`  | Vulnerabilities, with Opengrep                   | Same as `semgrep`                                                             |
| `bearer`    | Vulnerabilities, with pinned Bearer rules        | `languages`                                                                   |
| `sonarqube` | Vulnerabilities, on a temporary SonarQube server | `includes`, `args`                                                            |
| `trivy`     | Infrastructure as code misconfigurations         | `config`, `languages`                                                         |

The action rejects an input that the chosen scanner does not support.

`sonarqube` needs a runner with Docker and the full Git history
(`fetch-depth: 0`). It starts SonarQube Community Build on the runner and removes
it after the scan. SonarQube Cloud, SonarQube Server, and quality gates are not
supported.

## Inputs

| Input                    | Default  | Description                                                                                          |
| ------------------------ | -------- | ---------------------------------------------------------------------------------------------------- |
| `scanner`                | Required | `semgrep`, `opengrep`, `bearer`, `sonarqube`, or `trivy`.                                            |
| `path`                   | `.`      | Directory to scan.                                                                                   |
| `config`                 | Empty    | Newline-separated rule sources (empty means `p/default`), or the path to a Trivy configuration file. |
| `includes`               | Empty    | Newline-separated file name patterns to scan. Empty scans every supported file.                      |
| `file-names`             | Empty    | Newline-separated Git pathspecs. When set, only the matching tracked files are scanned.              |
| `exclude-rules`          | Empty    | Newline-separated rule IDs to skip.                                                                  |
| `exclude-cooldown-rules` | Empty    | `true` skips the `p/default` rules about dependency cooldown and minimum release age.                |
| `languages`              | Empty    | Comma-separated languages (Bearer) or file types (Trivy) to scan. Empty scans every supported one.   |
| `args`                   | Empty    | Additional SonarScanner CLI arguments, for example `-Dsonar.sources=src`.                            |
| `fail-on`                | `error`  | Minimum severity that fails the scan: `error`, `warning`, `info`, or `none`.                         |
| `report-to`              | `auto`   | `code-scanning`, `pr-review`, or `auto`.                                                             |
| `scan-id`                | Derived  | Stable name for the scan, unique among the repository's scans by the same scanner.                   |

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
The report omits code snippets. It also hides the messages and fixes of rules whose
ID contains a word such as `secret`, `credential`, `hardcoded`, or `api-key`. The
messages of all other rules are reported unchanged, so a custom rule that quotes
a matched secret needs such a word in its ID.

Without `scan-id`, the scan's name comes from the workflow name and the inputs.
Set `scan-id` to keep tracking the same findings after you change either one.

## Runtime and tests

The scanners and reviewdog are pinned, except Semgrep: `uvx` installs its newest
release that is at least one day old. The runner needs Bash, Git, `jq`, and
network access.

Run the tests with `bats tests/` ([Bats](https://github.com/bats-core/bats-core)).
They need [`yq`](https://github.com/mikefarah/yq), `jq`, and Node.js; the
reviewdog tests are skipped without [`mise`](https://mise.jdx.dev).

## Repository setup

The automated pull request reviews need these Actions secrets:

| Secret                    | Workflow                                         |
| ------------------------- | ------------------------------------------------ |
| `CLAUDE_CODE_OAUTH_TOKEN` | [`claude.yml`](.github/workflows/claude.yml)     |
| `OPENCODE_API_KEY`        | [`opencode.yml`](.github/workflows/opencode.yml) |

Reviews run once when a pull request is opened as ready or marked ready for
review. Draft and bot-authored pull requests are skipped.

After adding a workflow or changing a step-level action, run `gh actions-lock`
and commit the updated [`actions.lock`](.github/workflows/actions.lock); CI
rejects a stale lockfile.

## License

[AGPL-3.0](LICENSE)
