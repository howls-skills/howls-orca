# PM file templates

Replace every `<...>`, absolute paths. `<TEAM>` = `<ROOT>/.howl/orca/<slug>`. SRS / design shapes belong to `ba-srs` / `ba-design`; bug and fix batch formats to `tester-run` / `dev-bugfix`. Keys are fixed English; values and worker documents follow `DOC_LANG`.

## 1. Brief — `<TEAM>/briefs/<ID>.md` (≤ 15 lines)

The worker cannot see your context: fill every key; restate every decided constraint it touches (SKILL.md principle 7).

```markdown
# Brief <ID> → <pane label>
- Role: <dev | tester | devops> · Skill: <skill> · file: <SKILL.md path from <TEAM>/skills.tsv>
- Goal: <one sentence: the outcome>
- Current state: <what exists now: file:symbol entry points, earlier tasks merged, decided constraints> (tester: behaviour only)
- Change: <the task row verbatim + what exactly to do | the bug batch rows | the feature to test>
- May edit: <paths> · Must not edit: <paths> · Worktree / branch: <path> / <branch | none>
- Sources: <ROOT>/.howl/ba/srs/<slug>.md §<n> · <ROOT>/.howl/ba/design/<slug>.md §<n> | none
- App: <test URL | local command> · Browser: <orca (profile <id>) | playwright>   (tester, runtime reproduction only)
- Prepare: <git merge feat/<slug> | nothing>
- Verify: <real gate commands> · report lines: <the ID table's lines>
- Output: <TEAM>/<reports|reviews>/<ID>.md — files · commands + exit codes · unasked decisions · open questions with `Recommended:` · last line STATUS: DONE | BLOCKED — <reason> | NEED_INPUT — <question>
```

| ID | Pane | Skill | When | Notes / report lines |
|---|---|---|---|---|
| `T-nn` | dev-k | `dev-implement` | every task | `TEST-FIRST:`, `COVERAGE:`, `C1: <n>% \| statement-only` |
| `REVIEW-T-nn` | dev-k, provider ≠ coder | `dev-review review` | tier `hard` only | cwd `<ROOT>`, read-only; reviews `git diff <merge-base>..<merge commit>` + the T-nn report; findings `block` / `nit` |
| `FIX-NN` | the dev-k that coded the task | `dev-bugfix batch bug-NN` | tester bugs | writes `.howl/dev/fixes/fix-NN.md` (`answers: bug-NN`); regression test line |
| `TC-<module>` | tester-k | `tester-testcase` | tester on | level from the Team line; SRS + design only |
| `RUN-<feature>` | tester-k | `tester-run`, `tester-evidence` | tester on | App + Browser; bug batch `bug-NN` assigned by you |
| `RETEST-NN` | the tester-k that ran `RUN` | `tester-run retest fix-NN` | tester on | updates the bug batch status |
| `REPORT` | tester-1 | `tester-report` | tester on | acceptance verdict |
| `OPS-PIPE` | devops | `devops-pipeline` | devops on | gates lint / build / unit + C1 |
| `OPS-ENV`, `OPS-DEPLOY-<feature>` | devops | `devops-deploy`, `devops-monitor` | devops on | test environment only |
| `DOCS` | dev-k | `dev-docs` | optional | cwd `<ROOT>`, CHANGELOG `[Unreleased]` |

## 2. Plan — `<TEAM>/plan.md`

```markdown
# Plan — <slug>
Request: <the user's request, one line>
Team: dev · tester: <off|happy|normal|carefully> · devops: <off|on>
SRS: <path | none> · Design: <path | none>

| ID | Role | Skill | Tier | Wave | Depends | May edit | Verify |
|----|------|-------|------|------|---------|----------|--------|
| T-01 | dev | dev-implement | medium | 1 | - | src/a/** | `npm test -- a` |

Constraints: <decided facts every brief must carry>
Out of scope: <...>
```

## 3. Config — `<TEAM>/config.md`

```markdown
# Config — <slug>
- DOC_LANG: <...>
- Commands: lint `<…>` · typecheck `<…>` · build `<…>` · test `<…>` · coverage `<…>` (none → `pending`)
- Test environment: <envs.test.url | local: <command>>
```

## 4. Board — `<TEAM>/board.md`

```markdown
# Board — <slug>
Wave: <n> | Updated: <time>

## Panes
| Handle | Key | Label | Role | Provider | Model | Account | State |
|--------|-----|-------|------|----------|-------|---------|-------|
| <term_…> | <tabId>:<leafId> | dev-1 - agy <model> - <acct> | dev | agy | <model> | <acct> | open |

## Background
| Task | Pane | Started | Timeout at | State |
|------|------|---------|------------|-------|

## Tasks
| Task | Pane | Tier | Status | Fix round |
|------|------|------|--------|-----------|
Status: TODO → IN_PROGRESS → DONE → MERGED (out of scope / failed check → CHANGES)

## Decisions (user answers, constraints, unasked worker decisions, provider switches, cleanup)
```

`Key` = the `KEY=` from `pane.sh open` (used by `pane.sh find` after an app restart). Pane state: open | closed. Background state: running | returned | timeout.
