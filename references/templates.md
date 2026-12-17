# PM file templates

Replace every `<...>` with absolute paths. `<TEAM>` = `<ROOT>/.howl/orca/<slug>`. SRS / design shapes belong to `ba-srs` / `ba-design`; bug and fix batch formats to `tester-run` / `dev-bugfix`. Keys stay English; values and worker documents follow `DOC_LANG`.

## 1. Brief — `<TEAM>/briefs/<ID>.md` (≤ 15 lines)

Workers start with a clean context: point at files rather than copying content, and include every decided constraint the brief touches.

```markdown
# Brief <ID> → <pane label>
- Role: <ba | dev | tester | devops> · Skill: <skill(s)> · file: <SKILL.md path(s) from <TEAM>/skills.tsv>
- Goal: <one sentence: the outcome>
- Current state: read <TEAM>/context.md · <earlier tasks merged / decided constraints> (tester: behaviour only, no context.md)
- Change: <the task row verbatim | BA scope + Step 0.5 answers | review range + axis | bug batch rows | feature to test>
- May edit: <paths> · Must not edit: <paths> · Worktree / branch: <path> / <branch | none>
- Sources: <ROOT>/.howl/ba/srs/<slug>.html §<n> · <ROOT>/.howl/ba/design/<slug>.html §<n> (an older run's `.md` as it is) | none
- App: <test URL | local command> · Browser: <orca (profile <id>) | playwright>   (tester or runtime bug repro only)
- Prepare: <git merge <INTEGRATION> | nothing>
- Verify: <fast targeted test + typecheck command, honouring the user's and repo's test-run limits> · report lines: <the ID table's lines>
- Output: <TEAM>/<reports|reviews>/<ID>.md — files · commands + exit codes · unasked decisions · open questions with `Recommended:` · last line STATUS: DONE | BLOCKED — <reason> | NEED_INPUT — <question>
```

`Prepare` (dev / devops): `git merge <INTEGRATION>` whenever the worktree existed before this brief (pane reuse, fix round) or `Depends` is not `-`; `nothing` only for the first task of a worktree just created from `<INTEGRATION>`.

| ID | Pane | Skill | When | Notes / report lines |
|---|---|---|---|---|
| `BA-<slug>` | `ba` (`auto-neon`) | `ba-srs`, optional `ba-design`, `ba-ui` | before Gate 1 (when BA docs needed) | cwd `<ROOT>`, writes `.howl/ba/*` drafts only, **no commit**; SRS `.howl/ba/srs/<slug>.html` and design `.howl/ba/design/<slug>.html` are HTML per `howls-lib` `references/html-doc.md` (plain-language summary, Mermaid figures with captions); M/CRUD single-module writes 1 SRS with inline `## Technical notes & Test seams` (+ `DESIGN.md` diff if UI); L writes SRS + Design (+ `DESIGN.md` diff); returns counts + open questions with `Recommended:` |
| `T-nn` | `dev-k` | `dev-implement` | every code task | vertical slice; targeted `Verify` command (§ 1 Verify); no `.howl/dev/plans/` file; literal `RED: <cmd> exit <n>` and `GREEN: <cmd> exit 0` lines; commits on worktree branch |
| `REVIEW-SPEC` | reviewer 1 (parallel) | `dev-review review --axis spec` | after all dev tasks merge | cwd `<ROOT>`, read-only; `git diff <BASE>...<INTEGRATION>` vs SRS, Design, `DESIGN.md`; **≤400 words**; findings `block` / `nit` |
| `REVIEW-STD` | reviewer 2 (parallel) | `dev-review review --axis standards` | after all dev tasks merge | cwd `<ROOT>`, read-only; `git diff <BASE>...<INTEGRATION>` vs repo standards, `security.md`, Fowler smell baseline; **≤400 words** |
| `REVIEW-T-nn` | `dev-k`, provider ≠ coder | `dev-review review` | optional, `hard` contract task only | cwd `<ROOT>`, read-only; `git diff <merge-base>..<merge commit>` |
| `REVIEW-FIX-01` | `dev-k` | `dev-implement` | when `REVIEW-SPEC` / `REVIEW-STD` have `block` | 1 dev fixes all `block` findings in one pass, commits on worktree branch → `merge.sh` |
| `FIX-NN` | owning `dev-k` | `dev-bugfix batch bug-NN` | tester bugs | writes `.howl/dev/fixes/fix-NN.md` (`answers: bug-NN`); regression test line |
| `TC-<module>` | `tester-k` | `tester-testcase` | tester on | level from `Team:` (`happy` uses fast-path); SRS + design only |
| `RUN-<feature>` | `tester-k` | `tester-run`, `tester-evidence` | tester on | App + Browser; bug batch `bug-NN` assigned by PM |
| `RETEST-NN` | same `tester-k` | `tester-run retest fix-NN` | tester on | updates bug batch status |
| `REPORT` | `tester-1` | `tester-report` | tester on | acceptance verdict; tester report `Report_*.html` path; UI change → screenshots of the finished feature (real screens, Orca browser or reused evidence, no secrets) saved to `<ROOT>/.howl/pm/reports/<slug>.assets/` (in `May edit`), file names listed in the output; no UI → none |
| `OPS-PIPE` | `devops` | `devops-pipeline` | devops on | gates lint / build / unit + C1 |
| `OPS-ENV`, `OPS-DEPLOY-<feature>` | `devops` | `devops-deploy`, `devops-monitor` | devops on | test environment only |
| `DOCS` | `dev-k` | `dev-docs sync <slug>` | **mandatory**, once per run after the last merge, before Gate 2 (standalone: Flow step 8) | cwd `<ROOT>` on `<INTEGRATION>` (busy `<ROOT>`: `<IT>`, orca-ops.md § 4); wiki pages citing what changed, changelog bullets per `dev-docs` rule 6, owned README sections; then `node <lib>/wiki.mjs build` and `node <lib>/wiki.mjs check --base <BASE>` until exit 0 (`<lib>` = `howls-lib` `scripts/`; no `.howl/index.html`: skip the build, the check applies the changelog rule only); commits on `<INTEGRATION>`; returns bullets added per section, pages updated, the check's last line |

## 2. Plan — `<TEAM>/plan.md` (standalone `pm-orca` only)

```markdown
# Plan — <slug>
Request: <the user's request, one line>
Team: dev · tester: <off|happy|normal|carefully> · devops: <off|on>
SRS: <path | none> · Design: <path | none> · Context: <TEAM>/context.md

| ID | Role | Skill | Tier | Depends | May edit | Verify (targeted) |
|----|------|-------|------|---------|----------|-------------------|
| T-01 | dev | dev-implement | medium | - | src/a/** | `pnpm test -- a` |

Constraints: <decided facts every brief carries>
Out of scope: <...>
```

Tasks run as a **Frontier DAG**: any task whose `Depends` are `MERGED` and whose `May edit` is disjoint from every `IN_PROGRESS` and `CHANGES` task dispatches immediately (up to `MAX_PARALLEL`, SKILL.md § Configuration). `Verify (targeted)` follows § 1 Verify.

## 3. Config — `<TEAM>/config.md`

```markdown
# Config — <slug>
- DOC_LANG: <...>
- Commands: lint `<…>` · typecheck `<…>` · build `<…>` · test `<…>` · coverage `<…>` (none → `pending`)
- Test environment: <envs.test.url | local: <command>>
```

## 4. Board — `<TEAM>/board.md`

When called by `pm-orchestrate`, keep **only `## Panes`** here (tasks, rulings and decisions live in `.howl/pm/runs/<slug>.md`).

```markdown
# Board — <slug>
Updated: <time>

## Panes
| Handle | Key | Label | Role | Provider | Model | Account | State |
|--------|-----|-------|------|----------|-------|---------|-------|
| <term_…> | <tabId>:<leafId> | ba - agy <model> - <acct> | ba | agy | <model> | <acct> | open |

## Tasks (standalone pm-orca only)
| Task | Pane | Tier | Depends | Status | Fix round |
|------|------|------|---------|--------|-----------|
Status: TODO → IN_PROGRESS → MERGED · merge.sh REJECTED / CONFLICT → CHANGES (Fix round + 1) → MERGED

## Decisions (standalone pm-orca only: user answers, constraints, unasked worker decisions, provider switches, cleanup)
```

`Key` = `KEY=` from `pane.sh open` (used by `pane.sh find` after an app restart). Pane state: `open | closed`. Task status `CHANGES` = `merge.sh` answered `REJECTED` / `CONFLICT` and the fix is with the same pane; fix round 3 goes one tier up (close the pane, open a new one on the same worktree), and a task still not `MERGED` after it → ask the user. In the `pm-orchestrate` ledger: `TODO` = `todo`, `IN_PROGRESS` / `CHANGES` = `doing (<owner>)`, `MERGED` = `done`.
