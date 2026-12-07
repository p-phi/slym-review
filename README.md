# SlyM Review

**Comment `/ai-review` on a pull request and get a review from a SlyM bundle.**

A GitHub Action that runs a [SlyM](https://github.com/p-phi/slym) bundle against a PR's diff and posts the result as a comment. The bundle is a directory in your repo—`SKILL.md` (the persona), optionally `schemas/` and `tools/`. Changing the reviewer means editing `SKILL.md` and opening a PR, like any other change.

The trace is kept as an artifact, so every review is auditable.

## Quick start

```yaml
# .github/workflows/review.yml
name: AI Review
on:
  issue_comment:
    types: [created]
permissions:
  contents: read
  issues: write
  pull-requests: write
jobs:
  review:
    if: |
      github.event.issue.pull_request &&
      startsWith(github.event.comment.body, '/ai-review')
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
      - uses: p-phi/slym-review@v1
        with:
          endpoint: ${{ secrets.OPENAI_ENDPOINT }}
          model: ${{ vars.OPENAI_MODEL }}
          api-key: ${{ secrets.OPENAI_API_KEY }}
          pr-number: ${{ github.event.issue.number }}
          github-token: ${{ secrets.GITHUB_TOKEN }}
```

Then comment `/ai-review` on any PR.

## The bundle

The reviewer is a bundle in your repo—by default `.slym/bundles/weary-reviewer/`:

```
.slym/bundles/weary-reviewer/
  SKILL.md        # the persona and the review policy (prose)
  schemas/        # (optional) tool declarations
  tools/          # (optional) the scripts the tools run
```

**A bundle can be as small as one file.** `SKILL.md` is the whole policy:

```markdown
---
name: weary-reviewer
description: Review a PR with the weariness of a senior engineer
---

You are a senior engineer who has reviewed too many PRs. Review the diff:
call out the bugs, the risks, and the things that will wake you up at 3am.
Be specific, cite the diff, and do not restate it.
```

**The action ships a minimal default** (`bundles/review/`) used *only* if your repo has no bundle—and it *says so* (`::warning::`, and the review comment names the reviewer). **No silent fallback.**

## Inputs

| Input | Required | Default | |
|---|---|---|---|
| `endpoint` | ✅ | | OpenAI-compatible chat-completions URL |
| `model` | ✅ | | Model name |
| `api-key` | ✅ | | API key (pass a secret) |
| `bundle` | | `.slym/bundles/weary-reviewer` | Path to the bundle in the repo |
| `prompt` | | `Review with attitude` | The prompt passed to the bundle |
| `pr-number` | ✅ | | The PR number |
| `slym-version` | | `latest` | SlyM release tag to install |
| `github-token` | ✅ | | Token used to post the comment |

## Outputs

| Output | |
|---|---|
| `review` | The review body that was posted |
| `reviewer` | Which bundle reviewed (`repo` or `default`) |

## How it works

1. **Install SlyM** — a pinned release asset, verified against the release's `sha256` digest (`gh release download` + `sha256sum -c`). No `curl | bash`.
2. **Resolve the bundle** — the repo's bundle wins; the shipped default is used (with a warning) if absent; neither → fail.
3. **Review** — `gh pr diff` → `slym <bundle> --run <prompt>` → `slym-show --last`. The trace is `tee`'d to `trace.jsonl`.
4. **Comment** — `gh pr comment` with the review, naming the reviewer.
5. **Upload the trace** — `trace.jsonl` as an artifact, retained 30 days.

## Why the trace matters

The pipeline is:

```bash
gh pr diff "$PR_NUMBER" \
  | slym "$BUNDLE" --run "$PROMPT" \
  | tee trace.jsonl \
  | slym-show --last > review.md
```

The diff is the context; `slym` runs the loop and emits the trace; `slym-show --last` takes the final assistant message; the trace is *the record*—every tool call, every message, in order. **The review is the comment; the trace is the audit.** Download it from the run's artifacts.

## The gate

The action runs on `/ai-review`, gated by the workflow's `if:`. **The gate is yours**—`/ai-review` is one string; add an allowlist with a repository variable:

```yaml
if: |
  github.event.issue.pull_request &&
  startsWith(github.event.comment.body, '/ai-review') &&
  contains(fromJson(vars.SLYM_ALLOWLIST), github.event.comment.user.login)
```

Set `SLYM_ALLOWLIST` in *Settings → Secrets and variables → Actions → Variables* (`["p-phi","trusted-user"]`). **Branch protection on `.github/workflows/` keeps the gate reviewed.**

## Tools

A bundle *can* declare tools—`schemas/*.json` + `tools/*.sh`—and the agent will call them during the review (e.g. `git log`, `grep`, a test run). **Tools are processes**: anything a shebang can reach. If you want the reviewer to *investigate*, give it tools; if you want it to *only read the diff*, give it none.

## Security

- **The diff is untrusted input.** A PR can contain a prompt injection; the review is *a comment*, and a human reads it. The action does not *merge*, *run*, or *execute* the diff.
- **The bundle is your policy.** It's in your repo, reviewed like code. The shipped default is *labeled*—you always know which reviewer ran.
- **The install is verified.** The release asset is checked against its `sha256`; the version is pinned via `slym-version`.
- **The token is scoped.** `permissions:` in your workflow is the scope; the action uses it to post the comment only.

## License

MIT.

