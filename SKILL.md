---
name: pm-orca
description: 'PM role, pane executor for pm-orchestrate on Orca: the root pane is PM and BA; Dev, Tester and DevOps each run as a split pane of one Orca tab (agy > codex, model by tier), or as a claude subagent of the root pane when both are out of quota, briefed through files. Use for "làm PM", "điều phối team", "chạy team orca", "pm-orca", "howls-orca", "gọi thẳng dev". Requires the Orca app, the `orca` CLI and a claude root pane. Not for: work one agent can do (pm-orchestrate), Orca''s own `orchestration` skill.'
argument-hint: <feature to build>
metadata:
  version: "0.10.0"
---

# pm-orca

Project override: when `.claude/skills/pm-orca-x-*/SKILL.md` exists in the project, read it first; its rules win over this file.

You run in the root pane (claude; inside or outside the Orca app) and you hold two roles: the PM for the whole run, and the BA whenever a step needs one (step 1, every SRS / design fix). As BA you write the SRS, the design and the `DESIGN.md` additions yourself with `ba-srs`, `ba-design` and `ba-ui` loaded, under the BA row of `pm-orchestrate` `## Roles`; there is no BA pane. One run (one epic, one `<slug>`) = ONE Orca tab; Dev, Tester and DevOps each work in a split pane of that tab, identified by a `term_…` handle. Never open a tab per role: a new tab is only for another epic (another slug). Roles, workflow, gates and ledger belong to `pm-orchestrate` (`## Roles`, `flow.md`, `run-state.md`). For Dev, Tester and DevOps this skill is only the **execution channel**: when a step needs one of them, open a pane for it (agy, codex) or, when both are out of quota, start a claude subagent (§ 5), hand over a brief, check the result, close the pane. You never write code or test cases, and never run tests or deploy.

Before the first `orca` command (and on a timeout, block, dialog, dead agent or cleanup): read [references/orca-ops.md](references/orca-ops.md); Phase 0, opening a pane, exhausted quota: [references/providers.md](references/providers.md). Every pane is picked, opened and driven through `<SKILL_DIR>/scripts/pane.sh` (`pick`, `open`, `send`, `find`, `anchor`), the only place that parses Orca's JSON; read it only when an Orca upgrade changes a JSON shape. `assets/worker.md` becomes `<TEAM>/worker.md` in block 0.2; open it only to change the worker protocol. Never use `orca orchestration`, `orca agent launch`, `orca worktree create --agent` or `orca account select`: run state lives in the ledger and the `STATUS:` files, panes come only from `pane.sh`.

`<SKILL_DIR>` = the directory of this SKILL.md. `<TEAM>` = `<ROOT>/.howl/orca/<slug>` — worker.md, briefs, worker plans, reports, reviews and team logs live only there. Role outputs (SRS, bug / fix batches, evidence, deploys) live under `.howl/<role>/` as each role's skill defines.

## Request

$ARGUMENTS

Empty or not replaced with real content → take the request from the user's message. Still unclear → ask before creating the team.

## 1. Entry points

- **(a) pm-orchestrate chose `executor: pm-orca`** → BA steps run in the root pane itself; every step pm-orchestrate hands to Dev, Tester or DevOps (steps 3–4; `tester-report`, `dev-docs`, `devops-release` …) runs in a pane instead of a subagent, per [§ 8](#8-flowmd-step--pane). [§ Contract](#2-pm-orchestrate-contract).
- **(b) "làm PM", "điều phối team"** → load `pm-orchestrate` with `executor: pm-orca`, then entry (a). Size S → say in one line that an Orca team is not worth it; the user still wants it → continue.
- **(c) Direct dev** ("dev làm X", "giao dev…") → [§ 3](#3-direct-dev).

`pm-orchestrate` not in the session's skill list → only entry (c); otherwise suggest installing howls-pm.

## 2. pm-orchestrate contract

| | |
|---|---|
| Condition | The user answered `executor: pm-orca` at pm-orchestrate `flow.md` step 0.7 (its availability check); at start re-check `orca status --json` → `runtime.reachable: true` and a claude root pane (any size; Gate 1 records it in the plan's `## Team` block: `tester: off\|happy\|normal\|carefully · devops: on\|off · executor: pm-orca`) |
| Input | `<slug>`; after Gate 1: task plan `.howl/pm/plans/<slug>.md` (task, tier, wave, dependencies, feature), SRS `.howl/ba/srs/<slug>.md`, design `.howl/ba/design/<slug>.md`, ledger `.howl/pm/runs/<slug>.md` |
| pm-orca does | BA steps (step 1, every SRS / design fix): the root pane itself with the BA skills loaded; no pane, no brief. From step 3: every step handed to Dev, Tester or DevOps → a pane (agy, codex) or, when both are out of quota, a claude subagent, per § 8. PM work (task plan, gates, finding classes, ledger) stays with pm-orchestrate in the root pane |
| Ledger writes | Per `run-state.md`: task `doing (<pane label>)` before the brief goes out, `done` after merge + check; `## Features`, `## Batches` at every batch move; `step:`, `task:`, `updated:` at every transition; `next:` starts with `orca: ` so a resume reloads this skill + `<TEAM>/board.md`; `## Evidence` gets `orca models: …`, diff-check results, commands + exit codes; a decision taken for the user → `Ruling:`. No ledger (entry c) → `board.md` only |
| Does not | Change pm-orchestrate's workflow or gates; hand BA work to a pane; change an approved SRS or design section without a new Gate 1 for it; deploy prod, push or tag before the user confirms |
| Plan change | Finding `intent_gap` / `bad_spec`, SRS gap, task over its size → stop handing out new work, handle per `flow.md` (you fix the SRS / design as BA, Gate 1 again for that part); continue after approval |
| Returns | End of step 4: block `### Return — orca <slug>` (≤ 20 lines, `format.md` of pm-orchestrate): **Files**; **Verify** (commands + exit codes, C1); **Tests** (`cases n · passed n · failed n`, `bugs: open n · fixed n · verified n`, `review: block N · nit N`, `tester-report` path); **orca** (`feat/<slug>` · `worktree: removed n / kept n (reason)` · side branches deleted · panes closed · background tasks still running). pm-orchestrate continues at step 5 (Gate 2) |

Finding classes: `flow.md` step 3; the `patch` loop follows the fix-loop breaker of `delegation.md` (≤ 5 rounds, round ≥ 4 opens a new pane on a higher tier). Bug / fix batches use the `handoff.md` formats.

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

Provider order (agy > codex panes, then claude subagents; shared by every role), accounts and models by tier for agy / codex: `<ROOT>/.howl/orca.yaml` ([providers.md](references/providers.md) § 1). Never hard-code a model name: `auto` always resolves to the newest version. Lint / typecheck / build / test / coverage commands: `.howl/config.yaml` `commands:` or detected from the repo; test environment: `.howl/config.yaml` `envs.test`; never guess.

## 5. Panes

BA has no pane: the root pane holds it. Each Dev, Tester and DevOps instance = one pane (agy, codex) or, when both are out of quota, one claude subagent; the worker reads `<TEAM>/worker.md` + its brief:

| Pane | Model tier | Works in (`--add-dir` for agy) |
|---|---|---|
| `dev-k` | by task tier: `easy` / `medium` / `hard` plan → `medium` code; review ≥ the coder's tier | code / fix: `<ROOT>/.howl/.wt/<slug>-dev-k`, `feat/<slug>-dev-k`, `--add-dir <ROOT>/.howl`; review and step 6: `<ROOT>` |
| `tester-k` | `tester` (its own key, never a flash model by default) | `<ROOT>/.howl` (blackbox, never reads source) |
| `devops` | `medium` | pipeline / deploy: `<ROOT>/.howl/.wt/<slug>-devops`, `feat/<slug>-devops`, `--add-dir <ROOT>/.howl`; step 6: `<ROOT>` |

Provider, account and model of a pane: provider + account come from `pane.sh pick` ([providers.md](references/providers.md) § 3), never from your own reading of quota; skills load per providers.md § 4. Web pages (tester web cases, a `dev-bugfix` runtime reproduction): the brief's `Browser:` line ([templates.md](references/templates.md) § 1), Orca's embedded browser with a dedicated profile unless the project says otherwise (`<TEAM>/worker.md`); tester driver rules in the tester skills' `conventions.md` § 3.

- **Label**: `<role> - <provider> <model> - <account>` (e.g. `dev-1 - agy gemini-3.8-flash-high - backup1`), set by `pane.sh open --title`, changed with `orca terminal set-pane-title` (titles may be lost on an app restart: the Panes table of `board.md` with handle + Key is the source of truth); the run's tab is named `<slug>`. Start flags per provider: [providers.md](references/providers.md) § 2.
- **Tier**: the task plan's `Tier` column (entry (c): you decide), defined in `pm-orchestrate` `references/delegation.md`; the pane's model = `models.<provider>.<tier>` of `.howl/orca.yaml` (a `tester-k` pane: `models.<provider>.tester`).
- **claude = subagent, never a pane**: `pane.sh pick` (or `pane.sh open`, exit 7) answers `PROVIDER=claude` → hand the same brief to a subagent of the root pane: ONE `Agent` call, `subagent_type: general-purpose`, `name: <role>-<k>`, `model` = the brief's tier in the tier table of `pm-orchestrate` `references/delegation.md` (tester briefs: `sonnet`; never `fable`, never omitted: an omitted `model` inherits yours), prompt = the hand-over sentence of § 0.4 plus "work only inside <the role's working dir of the table above>: start every shell command with `cd <that dir> &&`". A `dev-k` / `devops` worktree is still yours to create (§ 0.4). It runs in the background and the harness wakes you when it returns: handle it as `RESULT=idle` (read the brief's output file, principle 8). Panes table: Handle `agent:<name>`, Key `-`, Provider `claude`, Account `subagent`. A plan to approve or send back → `SendMessage` to that agent; any later brief → a new subagent (fresh context; briefs are self-contained). Subagents count towards `MAX_PARALLEL_DEVS` / `MAX_PARALLEL_TESTERS` together with the panes.
- **Lifecycle**: open when a step needs it (0.4) → brief → `DONE` checked (diff / merge / output) → the pane stays `idle` → later work of the same role and cwd (next task on the same model, the fix batch of a task it coded, retest, report) goes to that pane: no cold start. A new brief starts on a fresh conversation: hand it over with `pane.sh send --clear` (agy: `/clear`; old context is paid for again on every step). Keep the conversation (plain `send`) only when the worker really needs what is in it: the prompt continues the brief the pane just worked on ("Plan approved …", a plan sent back, a correction, a status question), or the new brief is the direct continuation of the pane's last brief (the `FIX-NN` of the task it coded in that brief, the `RETEST-NN` of the run it did in that brief). Briefs stay self-contained (the pane is usually cleared before a brief, and the agent may have died). Open a new pane only when every pane of the role is busy, another model / provider is needed (other tier, cross review ≠ coder, tier escalation, another provider or account answered by `pane.sh pick`), or the agent died. Close (orca-ops.md § 6) when the role has no work left in the run: `dev-k` / `tester-k` / `devops` at the end of the run (or when the remaining task plan has nothing for the pane's model). Worktree `<ROOT>/.howl/.wt/<slug>-dev-k` belongs to pane `dev-k`; later briefs still start with "Prepare: `git merge feat/<slug>`".
- **Golden rule**: ONE writing agent per worktree at a time; tasks of one wave share no file; one fix batch has one writing dev at a time. Independent tasks of a wave run in parallel up to `MAX_PARALLEL_DEVS`; separate modules → one `tester-k` each, up to `MAX_PARALLEL_TESTERS`.
- **Brief size**: a pane works one step after another (about 10 seconds a step on agy flash), so a brief's duration grows with the items it lists. Size a brief for about 10 minutes: independent items (documents to review, modules to test, bug rows of unrelated files) → one brief per group, the groups running at once up to `MAX_PARALLEL_DEVS` / `MAX_PARALLEL_TESTERS` (panes per Lifecycle: an `idle` one first, a new one when all are busy); never split one task's code across panes (Golden rule). Anchor: checking one ~150-line document against the code ≈ 2–3 minutes. A brief still working at `AGENT_TIMEOUT_MS` was too big: size the next one of its kind from the time this one takes.

## 6. Principles (mandatory)

1. Long instructions → a brief file in `<TEAM>/briefs/` ([templates.md](references/templates.md) § 1); the worker prompt is ONE sentence pointing at it. The brief gives absolute paths to the SRS §, design §, task, batch and the skill the worker must follow (plus the fallback `SKILL.md` path from `<TEAM>/skills.tsv`).
2. The worker writes its result to the output file named in the brief, last line `STATUS: PLAN_READY | DONE | BLOCKED — <reason> | NEED_INPUT — <question>`; on screen only one line: the file path.
3. **No polling.** Every hand-over is ONE Bash command with `run_in_background: true`: `bash <SKILL_DIR>/scripts/pane.sh send [--clear] <H> "<one-sentence prompt>" <AGENT_TIMEOUT_MS> <the brief's output file>` (`--clear` per § 5 Lifecycle); the harness tells you when it exits (`RESULT=… PANE=<H>`, orca-ops.md § 2). Hand-overs whose results you act on together (the plan-only briefs of a wave, the reviews of a wave, `TC-*` of several modules) share one background command, `pane.sh send … & pane.sh send … & wait`: one wake-up for all. A hand-over whose return unblocks other work (a dev task → its merge and review, a deploy → the tester run) keeps its own command. In between: no `terminal read / show / wait`, no `sleep`. A claude subagent (§ 5) is handed over with one `Agent` call instead; never wait on it, never poll. A codex / agy root pane is not supported.
4. Plan gate by tier, file-based (never the provider's plan mode): a brief for tier `hard` code, for a schema / public API / dependency change, and `OPS-PIPE` → prompt "plan ONLY" → the worker writes the plan (`T-nn`: `<ROOT>/.howl/dev/plans/<ID>.md`; others `<TEAM>/plans/<ID>.md`) → you approve or send it back (orca-ops.md § 4). `T-nn` / `FIX-NN` of tier `easy` / `medium` and every other brief → executed at once; safety rests on the brief's file scope + the diff check after `DONE` (orca-ops.md § 4.5).
5. Never wait on side work: review, test and deploy run in parallel; you move on and handle each when its wait returns.
6. Shell variables do not survive between Bash calls: use literal values, look them up in `<TEAM>/team.env`.
7. `<TEAM>/board.md` + the pm-orchestrate ledger are your memory: update after every event, all tables (Panes, Background, Approvals, ledger) in ONE tool call (one heredoc / script). A returned wait costs at most two messages: one Bash that reads the output file, checks the diff, merges and runs the unit tests (orca-ops.md § 4.5); then one message with the board + ledger update and the next hand-over as parallel tool calls. Waits that returned together share those two messages. Lost context → read both again + `team.env`.
8. A worker's `DONE` is a claim (`pm-orchestrate` rule 4): check `git log`, `git diff --stat`, tests and batch files yourself before merging, moving a batch, writing `done` or closing a pane. An output without a `skills:` line, or whose line lacks the core `SKILL.md` of the skill the brief named → not accepted: prompt the same pane to read the skill and redo the part that deviates.
9. Role boundary: a brief only assigns work from the role's "Does" cell and copies its "Does not" cell; a tester never receives a source path.
10. Browser and shared sheets: `pm-orchestrate` rules 13–14 bind the root pane (no `pm-orchestrate` in the session: the web-page line of `<TEAM>/worker.md`); workers get them through `worker.md`.

## 7. Phase 0 — Setup (the first time a step needs a pane)

### 0.1 Checks
- `jq`, `git` and the `orca` CLI exist (block 0.2 finds it: PATH, then `/Applications/Orca.app/Contents/Resources/bin/orca`); Orca app ≥ 1.4 runs (`orca open` starts it). agy and codex each need their CLI and account tool (`hag` / `hcx`); `pane.sh pick` skips a provider that lacks one (note it in `## Decisions`); claude needs neither (it is the root pane). `PROVIDER=none` → ask the user.
- `git status --short` shows nothing outside `.howl/`; otherwise ask the user (commit or stash).
- `<TEAM>/board.md` exists → ask the user: continue or change the slug. Continue = read board + `team.env` + ledger, then for every pane marked `open` run `pane.sh find <Key>`: `STATE=live` → keep it (update the handle when it changed); `STATE=orphaned` → the stale-handle bullet of orca-ops.md § 3 (never close a pane whose brief is still running); `STATE=lost` → closed. Never open a new pane for a role while its old pane is live. Resume at `next:`, skip 0.2–0.3. A branch `feat/<slug>*` or directory `.howl/.wt/<slug>-*` already exists without a board → stop, ask the user, delete nothing.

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
! grep -qE '^  claude:' "$CFG" || echo "orca.yaml WARNING: accounts.claude and models.claude are ignored: claude runs as a subagent, model per pm-orchestrate delegation.md"
! grep -qE 'hard:.*auto-flash' "$CFG" || echo "orca.yaml WARNING: auto-flash in models.agy.hard is ignored: a hard task is never planned on flash"
grep -oE 'auto-[a-z]+' "$CFG" | sort -u | grep -vxE 'auto-(flash|opus|sonnet)' | sed 's/^/orca.yaml WARNING: unknown model alias, use auto-flash instead: /' || true

# agy auto-*: the highest version (sort -V), never a hard-coded name
if command -v agy >/dev/null; then
  MODELS=$(command agy models 2>/dev/null | awk '{print $1}')
  newest() { echo "$MODELS" | grep -E "^gemini-[0-9][0-9.]*-$1(-high)?\$" | sort -V | tail -1 || true; }
  echo "agy auto: flash=$(newest flash) opus=$(echo "$MODELS" | grep -i opus | sort -V | tail -1 || true) sonnet=$(echo "$MODELS" | grep -i sonnet | sort -V | tail -1 || true)"
fi
for t in agy:hag codex:hcx; do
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

sed -e "s|{{ROOT}}|$ROOT|g" -e "s|{{TEAM}}|$TEAM|g" -e "s|{{SLUG}}|$SLUG|g" -e "s|{{BASE}}|$BASE|g" -e "s|{{ORCA}}|$ORCA|g" -e "s|{{REPO}}|$REPO|g" \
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

PM inside Orca (`$ORCA_TERMINAL_HANDLE` set) → label your own pane: `orca terminal set-pane-title --terminal "$ORCA_TERMINAL_HANDLE" --title "pm - claude <model> - <account>" --json`, and record it in the Panes table with `Key` = `$ORCA_PANE_KEY`; then start the watchdog once as a background command, `ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh watchdog "$ORCA_PANE_KEY"` (it re-prompts this pane when a turn dies on an API error; a row in `## Background`, stopped at cleanup; it exits by itself only when the pane is gone → start it again). After Gate 1 the root pane's work is orchestration (SRS / design fixes aside), the `medium` row of the tier table in `pm-orchestrate` `references/delegation.md`: it runs a model above that row's Subagent model → say once that switching it with `/model` lowers the PM cost; the user decides. With a ledger → `## Evidence` gets `orca providers: <role> <provider> <model> · …`, `next: orca: …`. Tell the user in one line: team created, provider + model per role, providers lacking core skills (with the install command).

### 0.4 Recipe "open a pane for a role"

```bash
# quota decides provider + account; PROVIDER=claude → no pane, subagent per § 5
ORCA="<ORCA from team.env>" bash <SKILL_DIR>/scripts/pane.sh pick <gemini|claude> --root <ROOT>
```

```bash
set -euo pipefail
# dev-k / devops: create the worktree when missing
[ -d "<WT>" ] || git -C <ROOT> worktree add -b "<branch>" "<WT>" "feat/<slug>"
ORCA="<ORCA from team.env>" bash <SKILL_DIR>/scripts/pane.sh open --mode <MODE> [--anchor <H>] --pick <gemini|claude> \
  --root <ROOT> --slug <slug> --cwd "<the role's working dir, § 5>" --title "<name> - <provider> <model> - <acct>" \
  --cmd 'eval "$(<hag|hcx> env <acct>)" && command <agy|codex> <flags from providers.md § 2>'
```

| Situation | `--mode` | Extra |
|---|---|---|
| The run has no team pane yet, PM inside Orca (`$ORCA_TERMINAL_HANDLE` set) | `in-orca` | the PM's tab is renamed `<slug>`, the pane opens to the right of the PM |
| The run has no team pane yet, PM outside Orca | `new-tab` | once per run |
| The run already has a team pane | `split` | `--anchor` = the handle printed by `pane.sh anchor <tabId> <PM handle>` (the largest pane of the tab, so panes stay readable); no answer → the oldest open team pane |

- Output `PANE=<handle> KEY=<tabId>:<leafId> READY=<state> PROVIDER=… ACCOUNT=…` → write handle, Key and label into the Panes table. `READY=idle` → the agent is ready. `READY=blocked:<reason>` → read the screen and act per orca-ops.md § 3; NEVER press Enter before reading (a dialog's default may be "Update now"). `READY=timeout|unknown` → read the screen once, then decide.
- `--pick` is required for an agent pane (not for a `--no-wait` pane such as `app - local`); `open` refuses a `--cmd` that starts another provider or account than its own check picks.
- Exit 7 with `PANE=none PROVIDER=claude ACCOUNT=subagent` → quota changed since `pick`: no pane, a subagent (§ 5). An "open: quota picked …" error → compose `--cmd` and `--title` again with the provider + account it names.
- `pane.sh open` fails with "no handle" → a pane may still have opened: `orca terminal list --json`, close a stray pane of this tab you did not record, then report to the user. Never `terminal create` a second tab for a later role.
- Hand-over: a pane of the same role, provider + model already open and `idle` → brief it directly, no new split; `send --clear` or plain `send` per § 5 Lifecycle. Brief that needs a plan: "Read <TEAM>/worker.md, then ONLY write the plan for brief <TEAM>/briefs/<ID>.md (write the plan file, `STATUS: PLAN_READY`, stop)". Brief executed at once: "Read <TEAM>/worker.md, then execute brief <TEAM>/briefs/<ID>.md". Wait per principle 3 (§ 6).

## 8. flow.md step → pane

| `flow.md` step | Pane opened (agy, codex; both out of quota → a claude subagent, § 5) | Brief | Closed when |
|---|---|---|---|
| 1 BA | none: the root pane | no brief: `ba-srs`, `ba-design`, `ba-ui` run in the root pane | — |
| 3 DevOps | `devops` | `OPS-PIPE` → merge `feat/<slug>-devops`; `OPS-ENV` | end of run (kept for `OPS-DEPLOY-*`) |
| 3 Dev, each task by wave | `dev-k` (an `idle` pane on the same model first) | `T-nn` (`dev-implement`, mode `deferred` by default) | end of run; merge + green unit tests → the pane takes the next task / fix |
| 3 cross review | `dev-k` ≠ the coder (an existing `idle` pane first) | `REVIEW-T-nn` | review written; a `patch` finding → the pane that coded the task |
| 3 feature fully merged | `devops` (off → pane `app - local` runs the app; its URL: orca-ops.md § 1) | `OPS-DEPLOY-<feature>` | deploy + health green → ledger `ready` |
| 3 Tester | `tester-k` (one pane per module for the whole run) | `TC-<module>` at the start of step 3; `RUN-<feature>` when `ready` | end of run |
| 4 fix loop | the `dev-k` that coded the failing task (closed / busy → new pane) | `FIX-NN` (`dev-bugfix batch bug-NN`) | fix batch checked + merged + redeployed → pane `idle` |
| 4 retest | the `tester-k` that ran `RUN` | `RETEST-NN` | bug batch updated to `verified` / `reopened` |
| before Gate 2 | the open `tester-1` | `REPORT` (`tester-report`) | report written |
| 6 | `dev-1`, `devops` (reused when still open) | `DOCS` (`dev-docs`), `OPS-RELEASE` (`devops-release`; prod only when the user confirms) | output written |

- `DONE` of `T-nn` / `FIX-NN` / `OPS-PIPE`: check the diff stays in scope + the `TEST-FIRST:` / `COVERAGE:` lines (`RED:` / `GREEN:` in `strict`) + the C1 gate line of `dev-implement` (diff check: orca-ops.md § 4.5), merge, run the unit tests. Conflict or red → `git merge --abort`, a fix brief to the same pane. Green → ledger `done` + evidence + files.
- Bug batches: checks, routing and escalation per `pm-orchestrate` `flow.md` step 4 / `handoff.md` (an escalation = a new dev pane); you assign `NN` in the brief so testers never collide.
- End of step 4: merge every side branch that still has commits into `feat/<slug>`, rerun the unit tests, check `git log --oneline <BASE>..feat/<slug>` and `git diff --stat <BASE>...feat/<slug>` yourself; clean up per orca-ops.md § 6; print the Return block. Conflict or red → `git merge --abort`, no cleanup, report to the user.

## 9. Talking to the user
- Interrupt the user only for pm-orchestrate's gates, the entry (c) question, open questions, permissions that need approval, escalations. Decision questions per `pm-orchestrate` `flow.md` step 0.5.
- Progress in 1–3 lines after each wave, each feature `ready`, each batch round.
- The user says "handoff" / "bàn giao" / "pause" during a run → that is the ledger's `## Handoff` (pm-orchestrate `run-state.md`), not the "full handoff" of Orca's `orca-cli` skill: never move the PM role to another agent or worktree unless the user asks for exactly that.
