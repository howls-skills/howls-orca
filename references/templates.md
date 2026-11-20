# PM file templates

Replace every `<...>` with a real value, absolute paths. `<TEAM>` = `<ROOT>/.howl/orca/<slug>`. The SRS, design, task plan and ledger belong to `ba-srs`, `ba-design`, `pm-orchestrate`; the bug / fix batch formats belong to `handoff.md` of `pm-orchestrate` — no template here, a brief copies the part it needs verbatim. Worker plan: template in `<TEAM>/worker.md`. Labels below are fixed English keys; the values and every document a worker writes follow `DOC_LANG`.

## 1. Brief — `<TEAM>/briefs/<ID>.md` (≤ 30 lines)

The common keys and their meaning are owned by `pm-orchestrate` `references/delegation.md` `## Brief`; this block adds
the pane keys (Worktree / branch, Prepare, Process, Fallback, Entry points, App, Browser, Output). The worker cannot
see your context: fill every key.

```markdown
# Brief <ID> → <pane>
- Role: <dev | tester | devops> · Skill: <skill> (+ override `<skill>-x-*` when present) · file: <SKILL.md path from <TEAM>/skills.tsv>
- Role boundary: <...> · Worktree / branch: <path> / <branch | none>
- Prepare: <git merge feat/<slug> | nothing>
- Process: <plan only → write <plan file>, STATUS: PLAN_READY → wait for the PM's "Plan approved" → execute | execute at once>
- Goal: <...>
- Work: <the task row verbatim | the user's request verbatim (entry c) | the assigned bug batch rows | the feature to test>
- Sources: <ROOT>/.howl/ba/srs/<slug>.md §<n> · <ROOT>/.howl/ba/design/<slug>.md §<n> + its Test seams | none
- Fallback: <only when the skill is missing: the Fallback section of pm-orchestrate for this role>
- Entry points: <file:symbol the PM surveyed> (never for a tester)
- App: <test environment URL | local run command> (tester, devops, a dev runtime reproduction) · Browser: <orca (profile <id>) | playwright> (tester, or a dev runtime reproduction; mandatory when the brief needs a web page)
- May edit: <...> · Must not edit: <...>
- Repo constraints: <...> · Principles: <...>
- Verify: <the task's Verify command + lint / typecheck / test / coverage commands + mandatory report lines>
- Batch: <bug-NN for the tester | bug-NN + fix-NN for a dev | fix-NN for a retest> + the format copied from handoff.md
- Return: files · commands + exit codes · output paths · open questions (each with a recommended answer)
- Output: <TEAM>/<reports|reviews>/<ID>.md — the last line is the STATUS
- Stop only for: destructive op · security-sensitive change · side effect outside your worktree (committing on your branch is expected; never push) · every path is a guess
```

IDs by role:

| ID | Pane | Skill | Process | Notes |
|---|---|---|---|---|
| `T-nn` | dev-k | `dev-implement` | `hard` / schema / API → plan only, plan at `<ROOT>/.howl/dev/plans/<slug>-t<n>.md` (the `dev-implement` task id of `T-nn`); `easy` / `medium` → at once | mode `deferred` (default) \| `strict`; Verify: `TEST-FIRST:` / `COVERAGE:` (`RED:` / `GREEN:` in `strict`), `C1: <n>% \| statement-only` |
| `REVIEW-T-nn` | dev-k ≠ the coder | `dev-review review` | at once | cwd `<ROOT>`, read-only; review `git -C <ROOT> diff <merge-base>..<merge commit>` + `<TEAM>/reports/T-nn.md`; no lint / test run; writes only `<TEAM>/reviews/REVIEW-T-nn.md` |
| `FIX-NN` | dev-k | `dev-bugfix batch bug-NN` | original task tier `hard` → plan only; otherwise at once | writes `<ROOT>/.howl/dev/fixes/fix-NN.md`, `answers: bug-NN`; the brief carries the batch history |
| `TC-<module>` | tester-k | `tester-testcase` | at once | level `happy \| normal \| carefully` from `## Team`; SRS + design only; entry (c) without SRS → from the user's request, noted `source: request` |
| `RUN-<feature>` | tester-k | `tester-run`, `tester-evidence` | at once | App + Browser + the batch number `bug-NN` assigned by the PM |
| `RETEST-NN` | tester-k | `tester-run retest fix-NN` | at once | App + Browser as in `RUN`; updates the bug batch Status |
| `REPORT` | tester-1 | `tester-report` | at once | collects every module → acceptance verdict |
| `DOCS` | dev-1 | `dev-docs` | at once | cwd `<ROOT>`, CHANGELOG `[Unreleased]` |
| `OPS-PIPE` | devops | `devops-pipeline` | plan only | gate lint / build / unit + C1 |
| `OPS-ENV`, `OPS-DEPLOY-<feature>` | devops | `devops-deploy`, `devops-monitor` | at once | test environment only |
| `OPS-RELEASE` | devops | `devops-release` | at once | cwd `<ROOT>`; prod, push, tag only when the user confirms |

## 2. Config — `<TEAM>/config.md`

```markdown
# Config — <slug>
- DOC_LANG: <...>
- Commands: lint `<…>` · typecheck `<…>` · build `<…>` · test `<…>` · coverage `<…>` (from `.howl/config.yaml` `commands:` or the repo; none → `pending`)
- Test environment: `<envs.test.url | local: <command that runs the app>>`
- Providers (`.howl/orca.yaml`): order `<agy > codex (panes) > claude (subagent)>` for every role · models by tier for agy / codex: easy `<…>` · medium `<…>` · hard plan `<…>` · tester `<…>` (claude subagent: tier table of `pm-orchestrate` `references/delegation.md`)
- Accounts: agy `<acct, … | none>` · codex `<…>`
- Team: tester `off | happy | normal | carefully` · devops `on | off`
- Task plan: <ROOT>/.howl/pm/plans/<slug>.md | none (entry c) · Ledger: <ROOT>/.howl/pm/runs/<slug>.md | board.md
- SRS: <ROOT>/.howl/ba/srs/<slug>.md | none · Design: <ROOT>/.howl/ba/design/<slug>.md | none
```

## 3. Board — `<TEAM>/board.md`

```markdown
# Board — <slug>
Step: <flow.md 1–6 | entry c> | Wave: <n> | Entry: pm-orchestrate | direct dev | Updated: <time>

## Panes
| Handle | Key | Label | Role | Provider | Model | Account | State |
|--------|-----|-------|------|----------|-------|---------|-------|
| <term_…> | <tabId>:<leafId> | pm - <provider> <model> - <account> | pm | <provider> | <model> | <account> | open |
| agent:dev-2 | - | dev-2 - claude opus - subagent | dev | claude | opus | subagent | open |

## Background
| Task | Pane | Started | Timeout at | State |
|------|------|---------|------------|-------|

## Batches (only without a pm-orchestrate ledger; with a ledger its `## Batches` is the single record)
| Bug batch | Tester | Dev | Fix batch | Retest | State |
|-----------|--------|-----|-----------|--------|-------|
| bug-01 | tester-1 | dev-2 | fix-01 | RETEST-01 | open n · verified n · reopened n |

## Tasks (only without a pm-orchestrate ledger)
| Task | Pane | Tier | Status | Plan round |
|------|------|------|--------|------------|
Status: TODO → PLANNING → PLAN_APPROVED → IN_PROGRESS → DONE → MERGED (out of scope / failed merge → CHANGES)

## Approvals (worker plans and permissions approved for the user)

## Decisions (the user's answers, account switches, spike results)
```

Pane label: `<role> - <provider> <model> - <account>`. `Key` = the `KEY=` printed by `pane.sh open` (stable id used by `pane.sh find` after an app restart). A claude subagent (SKILL.md § 5) gets a row too: Handle `agent:<name>`, Key `-`, Account `subagent`, like the `dev-2` example. Pane state: open | closed. A background task = brief ID + step (plan | work | wait); state running | returned | timeout.
