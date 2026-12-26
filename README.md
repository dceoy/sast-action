# sast-action

[![CI](https://github.com/dceoy/sast-action/actions/workflows/ci.yml/badge.svg)](https://github.com/dceoy/sast-action/actions/workflows/ci.yml)

SAST scanning in GitHub Actions.

> [!WARNING]
> Work in progress. This repository does not provide a usable action yet, and
> no release has been published.

## Repository setup

The automated pull request reviews need these Actions secrets:

| Secret                     | Workflow                                           |
| -------------------------- | -------------------------------------------------- |
| `CLAUDE_CODE_OAUTH_TOKEN`  | [`claude.yml`](.github/workflows/claude.yml)       |
| `OPENCODE_API_KEY`         | [`opencode.yml`](.github/workflows/opencode.yml)   |
| `SAKURA_AI_ENGINE_API_KEY` | [`pi-review.yml`](.github/workflows/pi-review.yml) |

Reviews run once when a pull request is opened as ready or marked ready for
review. Draft and bot-authored pull requests are skipped.

After adding a workflow or changing a step-level action, run `gh actions-lock`
and commit the updated [`actions.lock`](.github/workflows/actions.lock); CI
rejects a stale lockfile.

## License

[AGPL-3.0](LICENSE)
