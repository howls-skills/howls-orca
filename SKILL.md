---
name: pm-orca
description: 'PM role, pane executor for pm-orchestrate on Orca terminals (stablyai/orca): roles and workflow come from pm-orchestrate; one run = one Orca tab, each role (`ba`, `dev-k`, `tester-k`, `devops`) a split pane running a worker agent (agy > codex > claude from `.howl/orca.yaml`, accounts rotated with hag / hcx / hcc, bypass permissions, model by tier). The PM briefs through files, approves worker plans, waits on events without polling, keeps panes warm for reuse, merges and cleans up worktrees under `.howl/.wt/`. Use when the user says "làm PM", "điều phối team", "chạy team orca", "pm-orca", "howls-orca", "orca pm", "gọi thẳng dev", "dev làm X", "giao dev". Requires the Orca app running, the `orca` CLI and a claude root pane. Commands: none (invoke by name). Not for: SRS / design (ba-srs, ba-design), code (dev-implement), tests (tester-run), deploy (devops-deploy), work one agent can do (pm-orchestrate), Herdr panes (pm-herdr, deprecated), Orca''s own `orchestration` skill.'
argument-hint: <feature to build>
metadata:
  version: "0.5.0"
---

# pm-orca

Project override: when `.claude/skills/pm-orca-x-*/SKILL.md` exists in the project, read it first; its rules win over this file.

You run in the root pane (claude; inside or outside the Orca app) and you are the PM. One run (one epic, one `<slug>`) = ONE Orca tab; each role in the run is a split pane in that tab, identified by a `term_…` handle. Never open a tab per role: a new tab is only for another epic (another slug). Roles and their boundaries: the `## Roles` table and Dispatch table of `pm-orchestrate`. Workflow, gates, ledger: `flow.md` / `run-state.md` of `pm-orchestrate` — this skill does not restate them. This skill is only the **execution channel**: when a step needs a role, open a pane for it, hand over a brief, check the result, close the pane. You never write an SRS, a design, code or test cases, and never run tests or deploy.

Before the first `orca` command: read [references/orca-ops.md](references/orca-ops.md) and [references/providers.md](references/providers.md). CLI syntax: `orca --help`, `orca skills get orca-cli --full` (matches the installed app). Every pane is opened and driven through `<SKILL_DIR>/scripts/pane.sh`, the only place that parses Orca's JSON. Native Orca features this skill does not use, and why:

- `orca orchestration` (tasks, gates, workers, mailbox): its state lives in the Orca runtime, not in git, and workers would have to call its CLI; the run ledger and the file `STATUS:` protocol stay the single source of truth and also work with `executor: subagents`.
- `orca agent launch`, `orca worktree create --agent`: they open their own tab or chat, cannot take a per-pane account (`hag` / `hcx` / `hcc`), bypass flags or `--add-dir`, and place worktrees outside `.howl/.wt/`.
- `orca account select`: host-wide (it changes the user's own default), not per pane, no rotation.

`<SKILL_DIR>` = the directory of this SKILL.md. `<TEAM>` = `<ROOT>/.howl/orca/<slug>` — worker.md, briefs, worker plans, reports, reviews and team logs live only there. Role outputs (SRS, bug / fix batches, evidence, deploys) live under `.howl/<role>/` as each role's skill defines.

## Request

$ARGUMENTS

Empty or not replaced with real content → take the request from the user's message. Still unclear → ask before creating the team.

## 1. Entry points

A skill "is installed" = its name is in the session's skill list.

- **(a) pm-orchestrate chose `executor: pm-orca`** → every step pm-orchestrate hands to a role (BA step 1; Dev / Tester / DevOps steps 3–4; `tester-report`, `dev-docs`, `devops-release` …) runs in a pane instead of a subagent, per [§ 8](#8-flowmd-step--pane). [§ Contract](#2-pm-orchestrate-contract).
- **(b) "làm PM", "điều phối team"** → load `pm-orchestrate` with `executor: pm-orca`, then entry (a). Size S → say in one line that an Orca team is not worth it; the user still wants it → continue.
- **(c) Direct dev** ("dev làm X", "giao dev…") → [§ 3](#3-direct-dev).

No `pm-orchestrate` → only entry (c); otherwise suggest installing howls-pm.

## 2. pm-orchestrate contract

The only definition of how `pm-orchestrate` uses pm-orca; pm-orchestrate links here.

| | |
|---|---|
| Condition | `pm-orca` installed, `orca status --json` reports `runtime.reachable: true`, root pane runs claude, the user answered `executor: pm-orca` at pm-orchestrate step 0.7 (any size; Gate 1 records it in the plan's `## Team` block: `tester: off\|happy\|normal\|carefully · devops: on\|off · executor: pm-orca`) |
| Input | `<slug>`; after Gate 1: task plan `.howl/pm/plans/<slug>.md` (task, tier, wave, dependencies, feature), SRS `.howl/ba/srs/<slug>.md`, design `.howl/ba/design/<slug>.md`, ledger `.howl/pm/runs/<slug>.md` |
| pm-orca does | From step 1: every step handed to a role → a pane per § 8. PM work (task plan, gates, finding classes, ledger) stays with pm-orchestrate in the root pane |
| Ledger writes | Per `run-state.md`: task `doing (<pane label>)` before the brief goes out, `done` after merge + check; `## Features`, `## Batches` at every batch move; `step:`, `task:`, `updated:` at every transition; `next:` starts with `orca: ` so a resume reloads this skill + `<TEAM>/board.md`; `## Evidence` gets `orca models: …`, diff-check results, commands + exit codes; a decision taken for the user → `Ruling:`. No ledger before Gate 1 → `board.md` only |
| Does not | Change pm-orchestrate's workflow or gates; edit the SRS / design / task plan (BA / PM work); deploy prod, push or tag before the user confirms |
| Plan change | Finding `intent_gap` / `bad_spec`, SRS gap, task over its size → stop handing out new work, handle per `flow.md` (the `ba` pane fixes it, Gate 1 again for that part); continue after approval |
| Returns | End of step 4: block `### Return — orca <slug>` (≤ 20 lines, `format.md` of pm-orchestrate): **Files**; **Verify** (commands + exit codes, C1); **Tests** (`cases n · passed n · failed n`, `bugs: open n · fixed n · verified n`, `review: block N · should N`, `tester-report` path); **orca** (`feat/<slug>` · `worktree: removed n / kept n (reason)` · side branches deleted · panes closed · background tasks still running). pm-orchestrate continues at step 5 (Gate 2) |

Finding classes: `flow.md` step 3; the `patch` loop follows the fix-loop breaker of `delegation.md` (≤ 5 rounds, round ≥ 4 opens a new pane on a higher tier). Bug / fix batches use the `handoff.md` formats.

Gate 1 hint (fewer serial steps): a run M with ≤ 2 code tasks and no schema / public API change → suggest `tester: happy`; the user's choice wins.

## 3. Direct dev

1. Pick the tier of the work (§ 5); find the SRS: `.howl/ba/srs/<slug>.md` or the document the user gave.
2. No SRS + tier `hard` → say so in one line, hand over to `pm-orchestrate` for the full workflow (not installed → suggest howls-pm, stop).
3. Otherwise → Phase 0 (§ 7), then ask one question: "Add a tester in parallel?" (default no).
4. With a tester: open `dev-1` (`T-01`, Work = the user's request verbatim) and `tester-1` together. `TC-<slug>`: `tester-testcase` from the SRS; no SRS → from the user's request, noted `source: request`. Dev `DONE` → check + merge → run the app → `RUN-<slug>` blackbox → bugs → `FIX-NN` to the same `dev-1` pane → `RETEST-NN` to the same `tester-1`. No open `block` bug → clean up (orca-ops.md § 6), report.
5. Without a tester: dev `DONE` → check, merge, clean up, report.

Report with the items of the Return block (§ 2). Progress lives in the `## Tasks` table of `board.md`.

## 4. Configuration (the user edits per project; defaults apply when nothing is said)

```
DOC_LANG            : Vietnamese for documents; English for code, comments, commit messages
MAX_PARALLEL_DEVS   : 3
MAX_PARALLEL_TESTERS: 2        # tester-k per module
MAX_PLAN_ROUNDS     : 2        # worker plan revisions before asking the user
AGENT_TIMEOUT_MS    : 1200000  # 20 minutes; past it without a worker report → check yourself
```

Provider order (agy > codex > claude, shared by every role), accounts, models by tier: `<ROOT>/.howl/orca.yaml` ([providers.md](references/providers.md) § 1). Never hard-code a model name: `auto` always resolves to the newest version. Lint / typecheck / build / test / coverage commands: `.howl/config.yaml` `commands:` or detected from the repo; test environment: `.howl/config.yaml` `envs.test`; never guess.

## 5. Panes

Each role instance = one pane; the worker reads `<TEAM>/worker.md` + its brief:

| Pane | Model tier | Works in (`--add-dir` for agy / claude) |
|---|---|---|
| `ba` | `hard` (the planning model, for SRS and design too) | `<ROOT>` (writes `.howl/ba/`) |
| `dev-k` | by task tier: `easy` / `medium` / `hard` plan → `medium` code; review ≥ the coder's tier | code / fix: `<ROOT>/.howl/.wt/<slug>-dev-k`, `feat/<slug>-dev-k`, `--add-dir <ROOT>/.howl`; review and step 6: `<ROOT>` |
| `tester-k` | `easy` | `<ROOT>/.howl` (blackbox, never reads source) |
| `devops` | `medium` | pipeline / deploy: `<ROOT>/.howl/.wt/<slug>-devops`, `feat/<slug>-devops`, `--add-dir <ROOT>/.howl`; step 6: `<ROOT>` |

Provider, account and model of a pane: the selection rules of [providers.md](references/providers.md) § 3, read from `.howl/orca.yaml` — the first provider in `fallback` with quota left (agy > codex > claude), tier → model from `models.<provider>`. Check quota with `hag quota` / `hcx quota` / `hcc quota` before opening each pane.

Skills: every provider loads the howls-team skills (global or project) and the project `-x-` skills by itself ([providers.md](references/providers.md) § 4). A pane sees every role's skills: the brief names the role's skill, `worker.md` forbids the others. Tester web tests use Orca's embedded browser (the brief line `Browser: orca`, a dedicated profile; rules in the tester skills' `conventions.md` § 3).

Cross review = a `dev-k` pane other than the coder runs `dev-review`.

- **Label**: `<role> - <provider> <model> - <account>` (e.g. `dev-1 - agy gemini-3.8-flash-high - backup1`), set by `pane.sh open --title`, changed with `orca terminal set-pane-title`; the run's tab is named `<slug>`. Start flags per provider: [providers.md](references/providers.md) § 2.
- **Tier** (the `Tier` column of the task plan; entry (c): you decide): `hard` = cross-module, data model, public API, security, concurrency, an algorithm with no pattern in the repo; `medium` = new logic inside one module or with an existing pattern; `easy` = small, mechanical.
- **Lifecycle**: open when a step needs it (0.4) → brief → `DONE` checked (diff / merge / output) → the pane stays `idle` → later work of the same role and cwd (next task on the same model, the fix batch of a task it coded, retest, report) goes to that pane: no cold start, the worker keeps its context. Briefs stay self-contained (the agent may have died). Open a new pane only when every pane of the role is busy, another model / provider is needed (other tier, cross review ≠ coder, tier escalation, provider fallback), or the agent died. Close (orca-ops.md § 6) when the role has no work left in the run: `ba` after Gate 1, `dev-k` / `tester-k` / `devops` at the end of the run (or when the remaining task plan has nothing for the pane's model). Worktree `<ROOT>/.howl/.wt/<slug>-dev-k` belongs to pane `dev-k`; later briefs still start with "Prepare: `git merge feat/<slug>`".
- **Golden rule**: ONE writing agent per worktree at a time; tasks of one wave share no file; one fix batch has one writing dev at a time. Independent tasks of a wave run in parallel up to `MAX_PARALLEL_DEVS`; separate modules → one `tester-k` each, up to `MAX_PARALLEL_TESTERS`.

## 6. Principles (mandatory)

1. Long instructions → a brief file in `<TEAM>/briefs/` ([templates.md](references/templates.md) § 1); the worker prompt is ONE sentence pointing at it. The brief gives absolute paths to the SRS §, design §, task, batch and the skill the worker must follow (plus the fallback `SKILL.md` path from `<TEAM>/skills.tsv`).
2. The worker writes its result to the output file named in the brief, last line `STATUS: PLAN_READY | DONE | BLOCKED — <reason> | NEED_INPUT — <question>`; on screen only one line: the file path.
3. **No polling.** Every hand-over is ONE Bash command with `run_in_background: true`: `bash <SKILL_DIR>/scripts/pane.sh send <H> "<one-sentence prompt>" <AGENT_TIMEOUT_MS>`; the harness tells you when it exits (`RESULT=`, orca-ops.md § 2). In between: no `terminal read / show / wait`, no `sleep`. A codex / agy root pane is not supported.
4. Plan gate by tier, file-based (never the provider's plan mode): a brief for tier `hard` code, for a schema / public API / dependency change, and `OPS-PIPE` → prompt "plan ONLY" → the worker writes the plan (`T-nn`: `<ROOT>/.howl/dev/plans/<ID>.md`; others `<TEAM>/plans/<ID>.md`) → you approve or send it back (orca-ops.md § 4). `T-nn` / `FIX-NN` of tier `easy` / `medium` and every other brief → executed at once; safety rests on the brief's file scope + the diff check after `DONE` (orca-ops.md § 4.5).
5. Never wait on side work: review, test and deploy run in parallel; you move on and handle each when its wait returns.
6. Shell variables do not survive between Bash calls: use literal values, look them up in `<TEAM>/team.env`.
7. `<TEAM>/board.md` + the pm-orchestrate ledger are your memory: update after every event, all tables (Panes, Background, Approvals, ledger) in ONE tool call (one heredoc / script). Lost context → read both again + `team.env`.
8. Never trust a report blindly: check `git log`, `git diff --stat`, tests and batch files yourself before merging, moving a batch, writing `done` or closing a pane. An output without a `skills:` line, or whose line lacks the core `SKILL.md` of the skill the brief named → not accepted: prompt the same pane to read the skill and redo the part that deviates.
9. Role boundary: a brief only assigns work from the role's "Does" cell and copies its "Does not" cell; a tester never receives a source path.

## 7. Phase 0 — Setup (the first time a step needs a pane)

### 0.1 Checks
- `jq`, `git` and the `orca` CLI exist (block 0.2 finds it: PATH, then `/Applications/Orca.app/Contents/Resources/bin/orca`); Orca app ≥ 1.4 runs (`orca open` starts it). Every provider in `.howl/orca.yaml` (`fallback`) needs its CLI (`agy` / `codex` / `claude`) and account tool (`hag` / `hcx` / `hcc`); a provider without its CLI → drop it from the fallback, note it in `## Decisions`; no provider left → ask the user.
- `git status --short` shows nothing outside `.howl/`; otherwise ask the user (commit or stash).
- `<TEAM>/board.md` exists → ask the user: continue or change the slug. Continue = read board + `team.env` + ledger, then for every pane marked `open` run `pane.sh find <Key>`: `STATE=live` → keep it (update the handle when it changed); `STATE=orphaned` → the agent still runs in a pane nobody can see: `orca terminal close --terminal <HANDLE>` first, then treat it as closed; `STATE=lost` → closed. Never open a new pane for a role while its old pane is live. Resume at `next:`, skip 0.2–0.3. A branch `feat/<slug>*` or directory `.howl/.wt/<slug>-*` already exists without a board → stop, ask the user, delete nothing.

### 0.2 Branch, provider config, skills, worker.md (ONE Bash command; no worker pane yet)

Run the block through bash exactly as below (`bash -c "$(cat <<'SH' … SH)"`): the tool's shell may be zsh, which does not word-split variables (`for s in $CORE`) and would report missing skills wrongly.

```bash
bash -c "$(cat <<'SH'
set -euo pipefail
SKILL_DIR="<SKILL_DIR>"; SLUG="<slug>"
ROOT=$(git rev-parse --show-toplevel); REPO=$(basename "$ROOT"); BASE=$(git branch --show-current)
TEAM="$ROOT/.howl/orca/$SLUG"; CFG="$ROOT/.howl/orca.yaml"

mkdir -p "$TEAM"/{briefs,plans,reports,reviews}
EXCLUDE="$(git rev-parse --path-format=absolute --git-common-dir)/info/exclude"
mkdir -p "$(dirname "$EXCLUDE")"
grep -qxF '.howl/orca/' "$EXCLUDE" 2>/dev/null || echo '.howl/orca/' >> "$EXCLUDE"
grep -qxF '.howl/.wt/' "$EXCLUDE" 2>/dev/null || echo '.howl/.wt/' >> "$EXCLUDE"

# Orca: find the CLI, start the runtime, register the repo, show git-made worktrees (the PM creates them in .howl/.wt/)
ORCA=$(command -v orca || echo /Applications/Orca.app/Contents/Resources/bin/orca)
"$ORCA" status --json | jq -e '.result.runtime.reachable' >/dev/null || "$ORCA" open --json >/dev/null
RID=$("$ORCA" repo list --json | jq -r --arg p "$ROOT" '.result.repos[]|select(.path==$p)|.id')
[ -n "$RID" ] || RID=$("$ORCA" repo add --path "$ROOT" --json | jq -r '.result.repo.id')
"$ORCA" repo set --repo "id:$RID" --external-worktree-visibility show --json | jq -e '.ok' >/dev/null

# Provider config: no .howl/orca.yaml → copy .howl/herdr.yaml (same schema) when present, else the default (providers.md § 1)
[ -f "$CFG" ] || [ ! -f "$ROOT/.howl/herdr.yaml" ] || { cp "$ROOT/.howl/herdr.yaml" "$CFG"; echo "copied herdr.yaml → $CFG"; }
[ -f "$CFG" ] || { awk '/^```yaml$/{f=1;next} /^```$/{if(f)exit} f' "$SKILL_DIR/references/providers.md" > "$CFG"; echo "created $CFG (default)"; }
cat "$CFG"
! grep -q '^roles:' "$CFG" || echo "orca.yaml WARNING: key roles: is no longer supported and is ignored"
grep -oE 'auto-[a-z]+' "$CFG" | sort -u | grep -vxE 'auto-(flash|opus|sonnet)' | sed 's/^/orca.yaml WARNING: unknown model alias, use auto-flash instead: /' || true

# agy auto-*: the highest version (sort -V), never a hard-coded name
if command -v agy >/dev/null; then
  MODELS=$(command agy models 2>/dev/null | awk '{print $1}')
  newest() { echo "$MODELS" | grep -E "^gemini-[0-9][0-9.]*-$1(-high)?\$" | sort -V | tail -1 || true; }
  echo "agy auto: flash=$(newest flash) opus=$(echo "$MODELS" | grep -i opus | sort -V | tail -1 || true) sonnet=$(echo "$MODELS" | grep -i sonnet | sort -V | tail -1 || true)"
fi
for t in agy:hag codex:hcx claude:hcc; do
  command -v "${t%%:*}" >/dev/null && command -v "${t##*:}" >/dev/null && echo "provider ${t%%:*}: ok" || echo "provider ${t%%:*}: CLI or account tool missing"
done

# Core skills each provider can load by itself (global + project; providers.md § 4). skills.tsv = name → fallback SKILL.md for the brief's file: line
CORE="ba-srs ba-design ba-ui dev-codemap dev-implement dev-bugfix dev-review dev-docs tester-testcase tester-run tester-evidence tester-report devops-pipeline devops-deploy devops-release devops-monitor"
AGY_G=$(jq -r '.entries[]?.path' "$HOME/.gemini/config/skills.json" 2>/dev/null | sed "s|^~|$HOME|" || true)
PJ="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json"
CLAUDE_P=$( [ -f "$PJ" ] && jq -r '.plugins|to_entries[]|select(.key|test("^howls-"))|.value[0].installPath+"/skills"' "$PJ" || true)
: > "$TEAM/skills.tsv"
for p in agy codex claude; do
  case $p in
    agy)    dirs="$ROOT/.agents/skills $AGY_G" ;;
    codex)  dirs="$ROOT/.agents/skills $HOME/.agents/skills ${CODEX_HOME:-$HOME/.codex}/skills" ;;
    claude) dirs="$ROOT/.claude/skills ${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills $CLAUDE_P" ;;
  esac
  miss=""
  for s in $CORE; do
    f=""; for d in $dirs; do [ -f "$d/$s/SKILL.md" ] && { f="$d/$s/SKILL.md"; break; }; done
    if [ -n "$f" ]; then grep -q "^$s	" "$TEAM/skills.tsv" || printf '%s\t%s\n' "$s" "$f" >> "$TEAM/skills.tsv"; else miss="$miss $s"; fi
  done
  [ -n "$miss" ] && echo "skills $p: missing$miss" || echo "skills $p: complete"
done

git switch -c "feat/$SLUG"

sed -e "s|{{ROOT}}|$ROOT|g" -e "s|{{TEAM}}|$TEAM|g" -e "s|{{SLUG}}|$SLUG|g" -e "s|{{BASE}}|$BASE|g" \
    "$SKILL_DIR/assets/worker.md" > "$TEAM/worker.md"

cat > "$TEAM/team.env" <<EOF
SLUG='$SLUG'
ROOT='$ROOT'
REPO='$REPO'
BASE='$BASE'
TEAM='$TEAM'
ORCA='$ORCA'
RID='$RID'
EOF
cat "$TEAM/team.env"; grep -l '{{' "$TEAM/worker.md" || echo "worker.md OK"
SH
)"
```

The block stops midway or worker.md still has `{{` → stop, report to the user with the output. Do not rerun the whole block once the branch exists. An `orca.yaml WARNING` line → tell the user in one line and apply the stated replacement. A provider lacks a core skill → give the user the install command (`install.sh` of the howls-skills marketplace repo, [providers.md](references/providers.md) § 4); meanwhile keep the provider per `fallback` (a missing skill is NOT a reason to switch provider, only exhausted quota is) and let that role's briefs use the `file:` line from `skills.tsv`. A skill no provider has → the brief carries a `Fallback` line from the Fallback section of pm-orchestrate; list them in `## Decisions`.

### 0.3 Write `<TEAM>/config.md` and `<TEAM>/board.md` ([templates.md](references/templates.md) § 2–3)

PM inside Orca (`$ORCA_TERMINAL_HANDLE` set) → label your own pane: `orca terminal set-pane-title --terminal "$ORCA_TERMINAL_HANDLE" --title "pm - claude <model> - <account>" --json`, and record it in the Panes table with `Key` = `$ORCA_PANE_KEY`. With a ledger → `## Evidence` gets `orca providers: <role> <provider> <model> · …`, `next: orca: …`. Tell the user in one line: team created, provider + model per role, providers lacking core skills (with the install command).

### 0.4 Recipe "open a pane for a role"

One run = one tab. The run's first team pane creates the tab (or splits the PM's pane); every later pane is a split inside that tab.

```bash
set -euo pipefail
# dev-k / devops: create the worktree when missing
[ -d "<WT>" ] || git -C <ROOT> worktree add -b "<branch>" "<WT>" "feat/<slug>"
ORCA="<ORCA from team.env>" bash <SKILL_DIR>/scripts/pane.sh open --mode <MODE> [--anchor <H>] \
  --root <ROOT> --slug <slug> --cwd "<the role's working dir, § 5>" --title "<name> - <provider> <model> - <acct>" \
  --cmd 'eval "$(<hag|hcx|hcc> env <acct>)" && command <agy|codex|claude> <flags from providers.md § 2>'
```

| Situation | `--mode` | Extra |
|---|---|---|
| The run has no team pane yet, PM inside Orca (`$ORCA_TERMINAL_HANDLE` set) | `in-orca` | the PM's tab is renamed `<slug>`, the pane opens to the right of the PM |
| The run has no team pane yet, PM outside Orca | `new-tab` | once per run |
| The run already has a team pane | `split` | `--anchor` = the handle printed by `pane.sh anchor <tabId> <PM handle>` (the largest pane of the tab, so panes stay readable); no answer → the oldest open team pane |

- The pane's shell is the user's interactive zsh: always `command <cli>` so aliases / functions are bypassed. `pane.sh` prepends `cd <cwd>`.
- Output `PANE=<handle> KEY=<tabId>:<leafId> READY=<state>` → write handle, Key and label into the Panes table. `READY=idle` → the agent is ready. `READY=blocked:<reason>` → read the screen and act per orca-ops.md § 3; NEVER press Enter before reading (a dialog's default may be "Update now"). `READY=timeout|unknown` → read the screen once, then decide.
- `pane.sh open` fails with "no handle" → a pane may still have opened: `orca terminal list --json`, close a stray pane of this tab you did not record, then report to the user. Never `terminal create` a second tab for a later role.
- Pane labels are for humans: the first pane of a tab may not keep its title, and titles are lost when the app restarts. The source of truth is handle + Key + label in the Panes table of `board.md`.
- Hand-over: a pane of the same role, provider + model already open and `idle` → brief it directly, no new split (§ 5 Lifecycle). Brief that needs a plan: "Read <TEAM>/worker.md, then ONLY write the plan for brief <TEAM>/briefs/<ID>.md (write the plan file, `STATUS: PLAN_READY`, stop)". Brief executed at once: "Read <TEAM>/worker.md, then execute brief <TEAM>/briefs/<ID>.md". Wait per principle 3 (§ 6).

## 8. flow.md step → pane

| `flow.md` step | Pane opened | Brief | Closed when |
|---|---|---|---|
| 1 BA | `ba` | `BA-SRS`, `BA-DESIGN` | Gate 1 approved (SRS / design fixes before Gate 1 reuse the pane) |
| 3 DevOps | `devops` | `OPS-PIPE` → merge `feat/<slug>-devops`; `OPS-ENV` | end of run (kept for `OPS-DEPLOY-*`) |
| 3 Dev, each task by wave | `dev-k` (an `idle` pane on the same model first) | `T-nn` (`dev-implement`, mode `deferred` by default) | end of run; merge + green unit tests → the pane takes the next task / fix |
| 3 cross review | `dev-k` ≠ the coder (an existing `idle` pane first) | `REVIEW-T-nn` | review written; a `patch` finding → the pane that coded the task |
| 3 feature fully merged | `devops` (off → pane `app - local` runs the app; its URL: orca-ops.md § 1) | `OPS-DEPLOY-<feature>` | deploy + health green → ledger `ready` |
| 3 Tester | `tester-k` (one pane per module for the whole run) | `TC-<module>` at the start of step 3; `RUN-<feature>` when `ready` | end of run |
| 4 fix loop | the `dev-k` that coded the failing task (closed / busy → new pane) | `FIX-NN` (`dev-bugfix batch bug-NN`) | fix batch checked + merged + redeployed → pane `idle` |
| 4 retest | the `tester-k` that ran `RUN` | `RETEST-NN` | bug batch updated to `verified` / `reopened` |
| before Gate 2 | the open `tester-1` | `REPORT` (`tester-report`) | report written |
| 6 | `dev-1`, `devops` (reused when still open) | `DOCS` (`dev-docs`), `OPS-RELEASE` (`devops-release`; prod only when the user confirms) | output written |

- `DONE` of `T-nn` / `FIX-NN` / `OPS-PIPE`: check the diff stays in scope + the `TEST-FIRST:` / `COVERAGE:` lines (`RED:` / `GREEN:` in `strict`) + C1 ≥ 90% or `C1: statement-only` (orca-ops.md § 4.5), merge, run the unit tests. Conflict or red → `git merge --abort`, a fix brief to the same pane. Green → ledger `done` + evidence + files.
- A tester's bug batch → check it against `handoff.md` (Testcase_ID, severity, evidence exists); a row that is really an SRS question → route to BA. You assign the number `NN` in the brief so testers never collide. The same row `reopened` twice → a dev pane on a higher tier with the batch history.
- End of step 4: merge every side branch that still has commits into `feat/<slug>`, rerun the unit tests, check `git log --oneline <BASE>..feat/<slug>` and `git diff --stat <BASE>...feat/<slug>` yourself; clean up per orca-ops.md § 6; print the Return block. Conflict or red → `git merge --abort`, no cleanup, report to the user.
- NEVER merge into `<BASE>`, push or deploy prod before the user confirms.

## 9. Talking to the user
- Interrupt the user only for pm-orchestrate's gates, the entry (c) question, open questions, permissions that need approval, escalations. Batch questions in one numbered list with a default each.
- Progress in 1–3 lines after each wave, each feature `ready`, each batch round.
- The user says "handoff" / "bàn giao" / "pause" during a run → that is the ledger's `## Handoff` (pm-orchestrate `run-state.md`), not the "full handoff" of Orca's `orca-cli` skill: never move the PM role to another agent or worktree unless the user asks for exactly that.

## 10. When to read what

| File | When |
|---|---|
| [references/orca-ops.md](references/orca-ops.md) | Before the first `orca terminal` command; when approving a plan, on a timeout, a block, a permission question, a dead agent; when closing panes and cleaning up (§ 6) |
| [references/providers.md](references/providers.md) | Phase 0; before opening a pane (provider, account, flags); when quota runs out |
| [references/templates.md](references/templates.md) | When writing a brief, `config.md`, `board.md` |
| [assets/worker.md](assets/worker.md) | No need to read — block 0.2 generates `<TEAM>/worker.md`. Open it only when the user wants to change the worker protocol |
| [scripts/pane.sh](scripts/pane.sh) | No need to read — call it (`open`, `send`, `find`, `anchor`). Open it only when an Orca upgrade changes a JSON shape |
