---
name: pm-orca
description: 'PM role on Orca: Claude plans and gates, BA runs on an agy Neon pane, dev/tester/devops run on agy/codex panes or muse, merge.sh verifies and merges. Triggers: "làm PM", "điều phối team", "chạy team orca", "pm-orca", "howls-orca", "gọi thẳng dev".'
argument-hint: <feature to build>
metadata:
  version: 5.0.0
---

# pm-orca

Project override: when `.claude/skills/pm-orca-x-*/SKILL.md` exists in the project, read it first; its rules win over this file.

You run in the root pane (claude) as PM: clarify decisions, coordinate a shared exploration note, dispatch BA (`agy` Neon pane), gate the plan, dispatch Frontier DAG workers, verify and merge every finished code task with `merge.sh`, and report. Workers (`ba`, `dev`, `tester`, `devops`) run in split panes of ONE Orca tab per run (`<slug>`). Drive panes exclusively through `<SKILL_DIR>/scripts/pane.sh` (`pick`, `open`, `send`, `wait`, `exec`, `find`, `anchor`, `watchdog`); `<SKILL_DIR>/scripts/init.sh` sets up `<TEAM>`, `<SKILL_DIR>/scripts/merge.sh` verifies and merges.

Load on demand:
- Before the first `orca` command or on incidents / merge / cleanup: [references/orca-ops.md](references/orca-ops.md).
- Provider config, quota, accounts, subagents: [references/providers.md](references/providers.md).
- Brief, plan, config, board shapes: [references/templates.md](references/templates.md).

`<SKILL_DIR>` = this file's directory. `<TEAM>` = `<ROOT>/.howl/orca/<slug>`. Role outputs live under `.howl/<role>/`.

## Request

$ARGUMENTS

Empty or unreplaced → read the request from the user's message. Still unclear → clarify before planning.

## Flow (standalone)

1. **Explore & clarify.** Dispatch ONE `Explore` subagent (`model: sonnet`) to inspect `.howl/dev/project.md` and the touched area and write `<TEAM>/context.md` (≤120 lines: existing feature patterns, exact `file:line` entry points, test helpers, latest migration, UI tokens). Ask the user ONE numbered list of open decisions (each with `Recommended: <answer> — <reason>`, worded so "yes" accepts it).
2. **Pre-gate setup + BA (when the change has business rules, roles, states, schema, API or UI).** Run `bash <SKILL_DIR>/scripts/init.sh --slug <slug>` (creates `<TEAM>`, `skills.tsv`, `worker.md`, `team.env`; leaves git branch unchanged). Open the `ba` pane (`--pick gemini`, model `models.<provider>.ba` = `auto-neon` on agy) and dispatch ONE consolidated brief `BA-<slug>` (templates.md § 1) with the user's answers and `<TEAM>/context.md`. Skip this step for S / pure mechanical changes.
3. **Plan (the single gate).** Call `EnterPlanMode` with:
   - Links to `.howl/ba/*` drafts written by the `ba` pane (plus any unresolved BA open questions, each with `Recommended:`).
   - `Team: dev · tester: off|happy|normal|carefully · devops: off|on` (default tester off, devops off).
   - Vertical-slice task table `ID · role · skill · tier · depends · May edit · Verify` (templates.md § 2), where `Verify` is a fast targeted test command for that slice (templates.md § 1 Verify).
   - `ExitPlanMode` = approval. Rejected → revise drafts and re-enter Plan mode.
4. **Post-gate activation.** Close the `ba` pane, run `bash <SKILL_DIR>/scripts/init.sh --slug <slug> --branch` (or `--keep-branch` when staying on the current integration branch), and write `<TEAM>/plan.md`, `<TEAM>/config.md`, `<TEAM>/board.md` (templates.md § 2–4).
5. **Frontier DAG execution.** Dispatch any task whose `depends` are `MERGED` and whose `May edit` does not overlap an `IN_PROGRESS` or `CHANGES` task, up to `MAX_PARALLEL` (§ Configuration). Every brief carries `Current state: read <TEAM>/context.md` + pointers (never copies). On `RESULT=idle REPORT=fresh` with `STATUS: DONE`, run `merge.sh` (orca-ops.md § 4): it checks scope and report, re-runs the targeted `Verify`, merges into `<INTEGRATION>` and checks the merged tip. On `MERGED`, immediately dispatch newly unblocked frontier tasks.
6. **Parallel 2-axis integration review & final check.** Once all dev tasks are merged, launch TWO parallel reviewers (`REVIEW-SPEC` ∥ `REVIEW-STD`, ≤400 words each) on `git diff <BASE>...<INTEGRATION>` (two parallel `opus` subagents or two panes on a provider other than the coder). Route all `block` findings into ONE fix brief `REVIEW-FIX-01` → `merge.sh`. Then run ONE final `dev-review check` (full test suite + C1 ≥ 90% + lint + typecheck + build + parity). For a `hard` task whose contract blocks downstream slices, you may optionally run `REVIEW-T-nn` right after that task merges.
7. **Test and deploy (only when switched on in `Team:`).** Start `TC-<module>` in parallel once Gate 1 passes (`happy` fast-path by default unless `normal`/`carefully`). DevOps on → `OPS-PIPE`, `OPS-ENV`, `OPS-DEPLOY-<feature>`; DevOps off + Tester on → `--no-wait` pane `app - local` (URL via `orca ports`). On `ready`, run `RUN-<feature>` → bugs → `FIX-NN` to the owning dev pane → `RETEST-NN` to the same tester (≤3 rounds; round 3 escalates tier). End with `REPORT`.
8. **Docs + report + cleanup.** Once the last task is merged, run `DOCS` (templates.md § 1) and wait until its `wiki.mjs check` exits 0. Confirm `git log --oneline <BASE>..<INTEGRATION>` and `git diff --stat <BASE>...<INTEGRATION>`, clean up (orca-ops.md § 5), and print ≤20 lines: files · verify commands + exit codes · docs check line · tasks done · review / tests / bugs · panes closed · worktrees removed / kept. Merging into `<BASE>`, pushing, tagging and prod deploy happen only on explicit user request.

## Called by pm-orchestrate

When `pm-orchestrate` chooses `executor: pm-orca` (pre-flight: § 0.1), it owns sizing, Step 0.5 questions, the task plan, Gate 1, Gate 2 and the run ledger (`.howl/pm/plans/<slug>.md`, `.howl/pm/runs/<slug>.md`):
- **Before Gate 1**: run `init.sh --slug <slug>` (no branch switch), open the `ba` pane (`agy` `auto-neon`) and run `BA-<slug>` with Step 0.5 answers + `<TEAM>/context.md`; return the draft paths to `pm-orchestrate` for Gate 1.
- **After Gate 1**: close the `ba` pane, run `init.sh --slug <slug> --branch` (or `--keep-branch`; if `<ROOT>` is busy on another run's branch, use an integration worktree per orca-ops.md § 4), then execute Flow steps 5–7 (Frontier DAG, `merge.sh`, parallel 2-axis review, optional Tester / DevOps).
- **Single source of state**: skip `plan.md`; `<TEAM>/board.md` holds ONLY `## Panes` (tasks, rulings and decisions live solely in `.howl/pm/runs/<slug>.md`).
- **End of build/test**: after the last merge run `DOCS` (templates.md § 1; `pm-orchestrate` rule 10), clean up (orca-ops.md § 5) and return `### Return — orca <slug>` (≤20 lines) naming the `DOCS` check line, the tester report and the screenshots in `.howl/pm/reports/<slug>.assets/` for the run report `.howl/pm/reports/<slug>.html`; `pm-orchestrate` continues at Step 5 (Gate 2).

## Configuration

`DOC_LANG`: Vietnamese for documents, English for code, comments, commits · `MAX_PARALLEL`: 3 (panes + subagents combined; overrides general subagent caps) · `AGENT_TIMEOUT_MS`: 1200000 (20 min). Provider order, accounts and models: `<ROOT>/.howl/orca.yaml` (providers.md § 1). Gate commands and test envs: `.howl/config.yaml` or detected from repo.

## Panes

| Pane | Model key | Works in (agy: `--add-dir <ROOT>/.howl`) |
|---|---|---|
| `ba` (when BA docs needed) | `ba` (`auto-neon`) | `<ROOT>` (read-only source; writes only `<ROOT>/.howl/ba/*` and report; no commits) |
| `dev-k` (mandatory) | task's tier | `<ROOT>/.howl/.wt/<slug>-dev-k`, branch `feat/<slug>-dev-k`; `REVIEW-*`, `DOCS`: `<ROOT>` |
| `tester-k` (optional) | `tester` | `<ROOT>/.howl` (blackbox; reads only `.howl/ba/*` and `.howl/tester/*`) |
| `devops` (optional) | `medium` | `<ROOT>/.howl/.wt/<slug>-devops`, branch `feat/<slug>-devops` |

- **Provider**: always pick via `pane.sh pick` (providers.md § 3). `muse` runs headless via `pane.sh exec`; `claude` runs as a subagent (providers.md § 6).
- **Label**: `<role> - <provider> <model> - <account>`. The `Panes` table (`Handle` + `Key`) is the source of truth.
- **Clear rule**: use `pane.sh send --clear` for every new brief that does not continue the pane's previous brief. Use plain `send` only for direct continuations (correction, `FIX-NN` of the pane's own task, `RETEST-NN` of its own `RUN`). On `RESULT=blocked:clear` (orca-ops.md § 3), close the pane and open a fresh one on the same model.
- **Lifecycle**: open on demand → reuse while idle for same role/model; a `dev-k` / `devops` pane takes its next task only once its current task is `MERGED` (its worktree branch would carry both) → close as soon as the role finishes (`ba` closes right after Gate 1). One agent per pane: another account or model is a new pane (orca-ops.md § 1).
- **Worktree isolation**: one writing agent per worktree; size each brief for ~10 minutes of work.

## Principles

1. Put instructions in `<TEAM>/briefs/<ID>.md` (≤15 lines) and send ONE sentence pointing at it. Keep briefs self-contained via file pointers (`<TEAM>/context.md`, SRS/Design §, `file:` skill path).
2. Workers write the brief's output file ending with `STATUS: DONE | BLOCKED — <reason> | NEED_INPUT — <question>` and print only that file path on screen.
3. **Event-driven waiting**: every hand-over is ONE background command (`pane.sh send` / `pane.sh exec`, or `… & … & wait` for parallel briefs; orca-ops.md § 1). Never shorten the timeout below `AGENT_TIMEOUT_MS`, never poll or sleep.
4. **DONE is a claim**: an output file counts only with `REPORT=fresh`; `merge.sh` (orca-ops.md § 4) re-checks scope, report and the targeted `Verify` before and after merging, and keeps verbose test logs out of PM context.
5. **Surface, don't absorb**: report unasked worker design decisions to the user; reject out-of-scope edits before merge.
6. **Stop for scope changes**: ask the user on SRS gaps, edits outside `May edit`, new dependencies or tier overruns.
7. **Carry decided constraints forward**: record settled constraints in the ledger / `board.md` and point later briefs at them.
8. **Interactive agy only**: run agy in an Orca pane and type briefs via `pane.sh send` (`pane.sh open` enforces this).
9. **Minimal user interrupts**: ask only for Step 0.5 decisions, plan gate, `NEED_INPUT`, ask-list dialogs (orca-ops.md § 3) and escalations. Print 1–3 progress lines per frontier milestone.

## Phase 0 — Setup & opening panes

### 0.1 Pre-flight
- `ORCA=<ORCA> bash <SKILL_DIR>/scripts/init.sh --preflight --root <ROOT> --slug <slug>` (read-only): git repo, `jq`, `git`, `orca` ≥ 1.4, tree clean outside `.howl/`. `git repo: FAIL` → do not use `pm-orca`; switch to `pm-orchestrate` with `executor: subagents`. `tree: FAIL` → ask to commit/stash. Other `FAIL` → name what is missing and stop.
- `board: exists` (an existing `<TEAM>/board.md`) → ask resume or new slug. Resume reads `board.md` + `team.env` (+ ledger / `plan.md`), runs `pane.sh find <Key>` per open pane, puts a `pane.sh wait` on every open pane whose ledger (or standalone `## Tasks`) task is `doing` / `IN_PROGRESS` (orca-ops.md § 3; never a second `send`) and skips `init.sh`.

### 0.2 Initialize `<TEAM>` (ONE command)

```bash
bash <SKILL_DIR>/scripts/init.sh --slug <slug>              # pre-gate (before BA pane; no branch switch)
bash <SKILL_DIR>/scripts/init.sh --slug <slug> --branch     # post-gate (creates/switches to feat/<slug>; use --keep-branch to stay on current branch; busy ROOT → orca-ops.md § 4)
```

Report any `orca.yaml WARNING` or missing core skill in one line (workers still run using the `file:` path in `skills.tsv`). When PM runs inside Orca (`$ORCA_TERMINAL_HANDLE` set), title the PM pane `pm - claude <model> - <account>` and record `$ORCA_PANE_KEY` in `board.md`; only in a Bash-tool session (never under a JS REPL harness), start once in the background: `ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh watchdog "$ORCA_PANE_KEY"`.

### 0.3 Open a pane

```bash
ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh pick <gemini|claude> --root <ROOT>
[ -d "<WT>" ] || git -C <ROOT> worktree add -b "<branch>" "<WT>" "<INTEGRATION>"   # dev-k / devops only
ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh open --mode <in-orca|new-tab|split> [--anchor <H>] --pick <gemini|claude> \
  --root <ROOT> --slug <slug> --cwd "<working dir, § Panes>" --title "<label>" --cmd '<start command, providers.md § 2>'
```

- `--pick <gemini|claude>` picks the agy model group (`claude` = opus/sonnet on agy, not a Claude Code pane; `PROVIDER=claude` runs a subagent, providers.md § 6).

- `--mode`: first team pane with PM inside Orca → `in-orca`; PM outside Orca → `new-tab`; later panes → `split` with `--anchor` from `pane.sh anchor <tabId> <PM handle>`.
- Handle `READY=idle` (proceed), `READY=blocked:<reason>` (read screen first, orca-ops.md § 3), exit 7 `PROVIDER=claude` (subagent, providers.md § 6).
- Hand-over prompt: `"Read <TEAM>/worker.md, then execute brief <TEAM>/briefs/<ID>.md"`.
- `PROVIDER=muse` → write prompt to `<TEAM>/briefs/<ID>.prompt` and run `pane.sh exec` (orca-ops.md § 1) in the background; Panes row `Handle: muse:<acct>, Key: -`.
