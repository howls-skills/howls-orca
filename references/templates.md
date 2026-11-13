# PM file templates

Replace every `<...>` with a real value, absolute paths. `<TEAM>` = `<ROOT>/.howl/orca/<slug>`. The SRS, design, task plan and ledger belong to `ba-srs`, `ba-design`, `pm-orchestrate`; the bug / fix batch formats belong to `handoff.md` of `pm-orchestrate` — no template here, a brief copies the part it needs verbatim. Worker plan: template in `<TEAM>/worker.md`. Labels below are fixed English keys; the values and every document a worker writes follow `DOC_LANG`.

## 1. Brief — `<TEAM>/briefs/<ID>.md` (≤ 30 lines)

```markdown
# Brief <ID> → <pane>
- Role: <ba | dev | tester | devops> · Worktree / branch: <path> / <branch | none>
- Role boundary: <the role's "Does not" cell from the Roles table of pm-orchestrate>
- Prepare: <git merge feat/<slug> | nothing>
- Process: <plan only → write <plan file>, STATUS: PLAN_READY → wait for the PM's "Plan approved" → execute | execute at once>
- Goal: <one sentence — the user's intent>
- Work: <the task copied verbatim from the task plan | the user's request verbatim (entry c) | the assigned bug batch rows | the feature to test>
- SRS / design: <ROOT>/.howl/ba/srs/<slug>.md §<n> · <ROOT>/.howl/ba/design/<slug>.md §<n> | none
- Skill: <skill name> (already loaded by the provider; + override `<skill>-x-*` when present) · file: <SKILL.md path from <TEAM>/skills.tsv>
- Fallback: <only when the skill is missing: the Fallback section of pm-orchestrate for this role>
- Entry points: <file:symbol the PM surveyed> (never for a tester)
- App: <test environment URL | local run command> (tester, devops)
- Browser: <orca (profile <id>) | playwright> (tester with web cases)
- Batch: <bug-NN assigned to the tester | bug-NN + fix-NN for a dev | fix-NN for a retest> + the format copied from handoff.md
- May edit: <files / directories>
- Must not edit: <...>
- Definition of Done: <criteria + commands that must pass + mandatory report lines>
- Output: <TEAM>/<reports|reviews>/<ID>.md — the last line is the STATUS
```

IDs by role:

| ID | Pane | Skill | Process | Notes |
|---|---|---|---|---|
| `BA-SRS`, `BA-DESIGN` | ba | `ba-srs`, `ba-design` | at once | `.howl/ba/srs/<slug>.md`, `.howl/ba/design/<slug>.md`, `status: draft` |
| `T-nn` | dev-k | `dev-implement` | `hard` / schema / API → plan only, plan at `<ROOT>/.howl/dev/plans/T-nn.md`; `easy` / `medium` → at once | mode `deferred` (default) \| `strict`; DoD: `TEST-FIRST:` / `COVERAGE:` (`RED:` / `GREEN:` in `strict`), `C1: <n>% \| statement-only` |
| `REVIEW-T-nn` | dev-k ≠ the coder | `dev-review review` | at once | cwd `<ROOT>`, read-only; review `git -C <ROOT> diff <merge-base>..<merge commit>` + `<TEAM>/reports/T-nn.md`; no lint / test run; writes only `<TEAM>/reviews/REVIEW-T-nn.md` |
| `FIX-NN` | dev-k | `dev-bugfix batch bug-NN` | original task tier `hard` → plan only; otherwise at once | writes `<ROOT>/.howl/dev/fixes/fix-NN.md`, `answers: bug-NN`; the brief carries the batch history |
| `TC-<module>` | tester-k | `tester-testcase` | at once | level `happy \| normal \| carefully` from `## Team`; SRS + design only; entry (c) without SRS → from the user's request, noted `source: request` |
| `RUN-<feature>` | tester-k | `tester-run`, `tester-evidence` | at once | App + Browser + the batch number `bug-NN` assigned by the PM |
| `RETEST-NN` | tester-k | `tester-run retest fix-NN` | at once | updates the bug batch Status |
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
- Providers (`.howl/orca.yaml`): order `<agy > codex > claude>` for every role · models by tier of the provider in use: easy `<…>` · medium `<…>` · hard plan `<…>`
- Accounts: agy `<acct, … | none>` · codex `<…>` · claude `<…>`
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

Pane label: `<role> - <provider> <model> - <account>`. `Key` = the `KEY=` printed by `pane.sh open` (stable id used by `pane.sh find` after an app restart). Pane state: open | closed. A background task = brief ID + step (plan | work | wait); state running | returned | timeout.
