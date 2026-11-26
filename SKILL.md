---
name: pm-orca
description: 'PM role on Orca: Claude plans and writes the documents in plan mode (one gate: approving the plan), then agy / codex worker panes of one Orca tab and headless muse runs execute the tasks (claude subagents when all three are out of quota); Claude re-verifies every result and merges it. Also serves as the execution channel when pm-orchestrate chooses `executor: pm-orca`. Use for "làm PM", "điều phối team", "chạy team orca", "pm-orca", "howls-orca", "gọi thẳng dev". Requires the Orca app, the `orca` CLI and a claude root pane. Not for: Orca''s own `orchestration` skill.'
argument-hint: <feature to build>
metadata:
  version: "1.0.0"
---

# pm-orca

Project override: when `.claude/skills/pm-orca-x-*/SKILL.md` exists in the project, read it first; its rules win over this file.

You run in the root pane (claude) as PM: you plan, write the SRS / design, brief workers, verify and merge. You never write code or test cases, run the tester's tests or deploy. Workers (dev, tester, devops) run in split panes of ONE Orca tab per run (one `<slug>`); a new tab only for another slug. Panes are picked, opened and driven only through `<SKILL_DIR>/scripts/pane.sh` (`pick`, `open`, `send`, `find`, `anchor`, `watchdog`), the only place that parses Orca JSON. Never use `orca orchestration`, `orca agent launch`, `orca worktree create --agent` or `orca account select`.

Read before the first `orca` command and on any timeout, block, dialog, dead agent or cleanup: [references/orca-ops.md](references/orca-ops.md). Providers, quota, accounts, skills: [references/providers.md](references/providers.md). Brief / plan / board formats: [references/templates.md](references/templates.md). `assets/worker.md` becomes `<TEAM>/worker.md` in Phase 0.

`<SKILL_DIR>` = this file's directory. `<TEAM>` = `<ROOT>/.howl/orca/<slug>` (briefs, reports, reviews, board). Role outputs (bug / fix batches, evidence, deploys) live under `.howl/<role>/` as each role's skill defines.

## Request

$ARGUMENTS

Empty or not replaced → take the request from the user's message. Still unclear → ask before planning.

## Flow

1. **Plan (the single gate).** Call `EnterPlanMode` (already in plan mode → use it). Survey: read small code yourself; a big or unknown repo → one `Explore` subagent with `model: sonnet`. The plan holds:
   - `Team: dev · tester: off|happy|normal|carefully · devops: off|on` (default tester off, devops off).
   - Task table `ID · role · skill · tier · wave · depends · May edit · Verify` ([templates.md](references/templates.md) § 2). Tiers: `easy` = mechanical, one or two files; `medium` = a feature or bug fix inside known patterns; `hard` = cross-module, schema / public API, concurrency, security. Tasks of one wave share no file.
   - SRS content in the `ba-srs` shape only when the change has business states, roles or data rules; design content in the `ba-design` shape only when schema, API or module layout changes.
   - `ExitPlanMode` = the gate. Rejected → revise, ask again.
2. **Write files** after approval: `.howl/ba/srs/<slug>.md` and `.howl/ba/design/<slug>.md` (only when the plan has them), `<TEAM>/plan.md` (the approved plan verbatim, templates.md § 2).
3. **Phase 0** (below), then `<TEAM>/config.md` and `<TEAM>/board.md` (templates.md § 3–4).
4. **Waves.** Per wave, tasks whose `depends` are merged run in parallel up to `MAX_PARALLEL`: brief (templates.md § 1) → dispatch (§ Panes) → on return verify and merge (orca-ops.md § 4) into `feat/<slug>`. Tier `hard` task merged → one `REVIEW-T-nn` (`dev-review review`) on a pane of a provider different from the coder's; a `block` finding → a fix brief to the coder's pane.
5. **Test and deploy (only when the Team line switches them on).** devops on → `OPS-PIPE`, `OPS-ENV`, then `OPS-DEPLOY-<feature>` once a feature is merged; devops off + tester on → a `--no-wait` pane `app - local` runs the app (URL: orca-ops.md § 1). Tester: `TC-<module>` at the start, `RUN-<feature>` when deployed → bugs → `FIX-NN` to the dev pane that coded the task → `RETEST-NN` to the tester that ran `RUN`. Fix loop ≤ 3 rounds per batch; round 3 opens a new pane one tier higher; still failing → ask the user. `REPORT` when every module is done.
6. **Report + cleanup.** Merge every remaining side branch, rerun the gates on `feat/<slug>`, check `git log --oneline <BASE>..feat/<slug>` and `git diff --stat <BASE>...feat/<slug>`; clean up (orca-ops.md § 5); report ≤ 20 lines: files · verify commands + exit codes · tasks done · tests / bugs (tester on) · panes closed · worktrees removed / kept. Merge into `<BASE>`, push, tag and prod deploy only when the user says so.

## Called by pm-orchestrate

When pm-orchestrate chose `executor: pm-orca`, it owns sizing, the plan, Gate 1, Gate 2 and the ledger (`.howl/pm/plans/<slug>.md`, `.howl/pm/runs/<slug>.md`). Then:
- Skip Flow steps 1–2 (no own plan mode, no `plan.md`): briefs take tasks, tiers, waves and Team switches from pm-orchestrate's plan; `board.md` still holds Panes and Background; on resume or lost context read the ledger where this file says `plan.md`.
- BA work stays in the root pane: write the SRS / design with `ba-srs`, `ba-design`, `ba-ui` when pm-orchestrate's step 1 asks.
- Dev / Tester / DevOps steps run here unchanged: Phase 0, panes, briefs, clear rule, verify and merge (orca-ops.md § 4); no worker plan round.
- Ledger: task line `doing (<pane label>)` before its brief goes out, `done` after merge + check.
- End of the dev / test steps: clean up (orca-ops.md § 5), return a `### Return — orca <slug>` block (≤ 20 lines: files · verify commands + exit codes · tests / bugs · panes closed · worktrees) instead of the final report; pm-orchestrate continues with Gate 2.

## Configuration

`DOC_LANG`: Vietnamese for documents, English for code, comments, commits · `MAX_PARALLEL`: 3 (panes + subagents working at once) · `AGENT_TIMEOUT_MS`: 1200000 (20 minutes; past it → check the pane yourself).

Provider order, accounts, models by tier: `<ROOT>/.howl/orca.yaml` ([providers.md](references/providers.md) § 1); never hard-code a model name. Gate commands: `.howl/config.yaml` `commands:` or detected from the repo; test environment: `.howl/config.yaml` `envs.test`; never guess.

## Panes

| Pane | Model | Works in (agy: `--add-dir <ROOT>/.howl`) |
|---|---|---|
| `dev-k` (mandatory) | the task's tier | `<ROOT>/.howl/.wt/<slug>-dev-k`, branch `feat/<slug>-dev-k`; `REVIEW-T-nn`, `DOCS`: `<ROOT>` |
| `tester-k` (optional) | `tester` | `<ROOT>/.howl` (blackbox, never reads source) |
| `devops` (optional) | `medium` | `<ROOT>/.howl/.wt/<slug>-devops`, branch `feat/<slug>-devops` |

- **Provider**: from `pane.sh pick` only (providers.md § 3). `PROVIDER=muse` → no pane: headless `pane.sh exec` (providers.md § 2). `PROVIDER=claude` → no pane: a subagent (providers.md § 6).
- **Label**: `<role> - <provider> <model> - <account>`; the Panes table of `board.md` (handle + Key) is the source of truth, titles may be lost on an app restart.
- **Skills**: each brief names its skill; the worker may load extra skills it needs and lists them on its `skills:` line.
- **Clear rule (mandatory)**: a new brief that does not need the result of the pane's previous brief → `pane.sh send --clear`. Plain `send` (keep context) only for a direct continuation: a correction, a status question, the `FIX-NN` of the task the pane coded, the `RETEST-NN` of its own `RUN`. `RESULT=blocked:clear` after the screen check of orca-ops.md § 3, or a provider without a clear command → close the pane, open a new one on the same model. Never send a new brief onto old context.
- **Lifecycle**: open when a task needs it (Phase 0.3) → brief → verified → the pane stays idle for the next brief of the same role and model. New pane only when every fitting pane is busy, another model / provider is needed (tier, review ≠ coder, escalation, quota) or the agent died. Close when the role has no work left in the run.
- **Golden rule**: ONE writing agent per worktree; one fix batch has one writing dev. Size a brief for about 10 minutes of work; a brief that hits `AGENT_TIMEOUT_MS` was too big.

## Principles (mandatory)

1. Long instructions → a brief file `<TEAM>/briefs/<ID>.md`; the prompt is ONE sentence pointing at it. Briefs are self-contained: a cleared pane remembers nothing.
2. The worker writes the brief's output file, last line `STATUS: DONE | BLOCKED — <reason> | NEED_INPUT — <question>`, and prints only that path.
3. **No polling.** Every hand-over is ONE Bash command with `run_in_background: true` (orca-ops.md § 1); results you act on together share one command (`… & … & wait`). In between: no `terminal read / wait`, no `sleep`. A subagent is one `Agent` call; never poll it.
4. **DONE is a claim.** Never trust the self-report: rerun the gates, read the diff, check the report lines and the `skills:` line yourself before merging (orca-ops.md § 4).
5. **Surface, don't absorb.** A design decision the worker made that the brief did not ask for (new abstraction, changed interface, extra file, new dependency) → report it to the user; never keep it silently. Out of scope → no merge.
6. **Stop for scope changes.** An SRS gap, a needed file outside every `May edit`, a new dependency, a task far over its tier → stop dispatching that part and ask the user; never widen a brief's mandate yourself.
7. **Carry decided constraints forward.** A fact settled in an earlier task or by the user goes to `## Decisions` and is restated in every later brief it touches.
8. `board.md` is your memory: update every table in ONE tool call after each event. Lost context → read `board.md`, `plan.md`, `team.env`.
9. Never wait on side work: review, test and deploy run in parallel. Shell variables do not survive between Bash calls: literal values from `team.env`.
10. Role boundary: a brief assigns only its role's work; a tester never gets a source path.
11. Interrupt the user only for the plan gate, `NEED_INPUT`, scope changes, dialogs on the ask list (orca-ops.md § 3), escalations. Progress: 1–3 lines per wave and per batch round. "handoff" / "pause" from the user = update `board.md` and stop; never move the PM role to another agent.

## Phase 0 — Setup

### 0.1 Checks
- `jq`, `git`, the `orca` CLI (PATH or `/Applications/Orca.app/Contents/Resources/bin/orca`), Orca app ≥ 1.4 running. Each worker provider needs its CLI + `howl`; `pane.sh pick` skips one that lacks them. `PROVIDER=none` → ask the user.
- `git status --short` shows nothing outside `.howl/`; otherwise ask the user (commit or stash).
- `<TEAM>/board.md` exists → ask: resume or new slug. Resume = read `board.md`, `plan.md`, `team.env`; `pane.sh find <Key>` per open pane (`live` → keep, update the handle; `orphaned` → orca-ops.md § 3; `lost` → closed); skip 0.2. `feat/<slug>*` or `.howl/.wt/<slug>-*` exists without a board → ask, delete nothing.

### 0.2 Branch, provider config, skills, worker.md (ONE Bash command, exactly as below)

```bash
bash -c "$(cat <<'SH'
set -euo pipefail
SKILL_DIR="<SKILL_DIR>"; SLUG="<slug>"
ROOT=$(git rev-parse --show-toplevel); REPO=$(basename "$ROOT"); BASE=$(git branch --show-current)
TEAM="$ROOT/.howl/orca/$SLUG"; CFG="$ROOT/.howl/orca.yaml"
mkdir -p "$TEAM"/{briefs,reports,reviews}
EXCLUDE="$(git rev-parse --path-format=absolute --git-common-dir)/info/exclude"; mkdir -p "$(dirname "$EXCLUDE")"
for p in .howl/orca/ .howl/.wt/; do grep -qxF "$p" "$EXCLUDE" 2>/dev/null || echo "$p" >> "$EXCLUDE"; done
ORCA=$(command -v orca || echo /Applications/Orca.app/Contents/Resources/bin/orca)
"$ORCA" status --json | jq -e '.result.runtime.reachable' >/dev/null || "$ORCA" open --json >/dev/null
RID=$("$ORCA" repo list --json | jq -r --arg p "$ROOT" '.result.repos[]|select(.path==$p)|.id')
[ -n "$RID" ] || RID=$("$ORCA" repo add --path "$ROOT" --json | jq -r '.result.repo.id')
"$ORCA" repo set --repo "id:$RID" --external-worktree-visibility show --json | jq -e '.ok' >/dev/null
[ -f "$CFG" ] || { awk '/^```yaml$/{f=1;next} /^```$/{if(f)exit} f' "$SKILL_DIR/references/providers.md" > "$CFG"; echo "created $CFG (default)"; }
cat "$CFG"
grep -q 'muse' "$CFG" || echo "orca.yaml WARNING: no muse entry: add muse to fallback, accounts, models (providers.md § 1)"
! grep -qE '^  claude:' "$CFG" || echo "orca.yaml WARNING: accounts.claude / models.claude are ignored (providers.md § 6)"
! grep -qE 'hard:.*auto-(flash|gemini)' "$CFG" || echo "orca.yaml WARNING: auto-gemini in models.agy.hard is ignored"
! grep -q 'auto-flash' "$CFG" || echo "orca.yaml WARNING: auto-flash is read as auto-gemini (newest Gemini model): rename it"
grep -oE 'auto-[a-z]+' "$CFG" | sort -u | grep -vxE 'auto-(gemini|flash|opus|sonnet)' | sed 's/^/orca.yaml WARNING: unknown model alias: /' || true
if command -v agy >/dev/null; then
  MODELS=$(command agy models 2>/dev/null | awk '{print $1}')
  echo "agy auto: gemini=$(echo "$MODELS" | grep -E '^gemini-[0-9][0-9.]*-[a-z]+-high$' | sort -V | tail -1 || true) opus=$(echo "$MODELS" | grep -i opus | sort -V | tail -1 || true) sonnet=$(echo "$MODELS" | grep -i sonnet | sort -V | tail -1 || true)"
fi
for t in agy codex muse; do
  command -v "$t" >/dev/null && command -v howl >/dev/null && echo "provider $t: ok" || echo "provider $t: CLI or howl missing"
done
CORE="ba-srs ba-design dev-codemap dev-implement dev-bugfix dev-review dev-docs tester-testcase tester-run tester-evidence tester-report devops-pipeline devops-deploy devops-release devops-monitor"
AGY_G=$(jq -r '.entries[]?.path' "$HOME/.gemini/config/skills.json" 2>/dev/null | sed "s|^~|$HOME|" || true)
PJ="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json"
CLAUDE_P=$( [ -f "$PJ" ] && jq -r '.plugins|to_entries[]|select(.key|test("^howls-"))|.value[0].installPath+"/skills"' "$PJ" || true)
: > "$TEAM/skills.tsv"
for p in agy codex muse claude; do
  case $p in
    agy)    dirs="$ROOT/.agents/skills $AGY_G" ;;
    codex)  dirs="$ROOT/.agents/skills $HOME/.agents/skills ${CODEX_HOME:-$HOME/.codex}/skills" ;;
    muse)   dirs="$ROOT/.agents/skills $HOME/.agents/skills" ;;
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
printf "SLUG='%s'\nROOT='%s'\nREPO='%s'\nBASE='%s'\nTEAM='%s'\nORCA='%s'\nRID='%s'\n" "$SLUG" "$ROOT" "$REPO" "$BASE" "$TEAM" "$ORCA" "$RID" > "$TEAM/team.env"
cat "$TEAM/team.env"; grep -l '{{' "$TEAM/worker.md" || echo "worker.md OK"
SH
)"
```

Stops midway or `worker.md` still has `{{` → report the output to the user; never rerun the whole block once the branch exists. An `orca.yaml WARNING` → tell the user in one line. A provider missing a core skill → give the install command (providers.md § 5) and keep the provider (only quota switches providers); its briefs use the `file:` path from `skills.tsv`.

PM inside Orca (`$ORCA_TERMINAL_HANDLE` set) → label your pane `pm - claude <model> - <account>` (`orca terminal set-pane-title`), Panes row with Key `$ORCA_PANE_KEY`, and start once in the background `ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh watchdog "$ORCA_PANE_KEY"` (re-prompts this pane after an API-error turn; a `## Background` row; stopped at cleanup). Tell the user in one line: team ready, provider + model per role, missing skills.

### 0.3 Open a pane

```bash
ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh pick <gemini|claude> --root <ROOT>   # group: providers.md § 3
[ -d "<WT>" ] || git -C <ROOT> worktree add -b "<branch>" "<WT>" "feat/<slug>"   # dev-k / devops only
ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh open --mode <in-orca|new-tab|split> [--anchor <H>] --pick <gemini|claude> \
  --root <ROOT> --slug <slug> --cwd "<working dir, § Panes>" --title "<label>" --cmd '<start command, providers.md § 2>'
```

- `--mode`: first team pane with the PM inside Orca → `in-orca` (renames the PM's tab `<slug>`); first team pane with the PM outside Orca → `new-tab`; later panes → `split` with `--anchor` = the handle from `pane.sh anchor <tabId> <PM handle>` (no answer → the oldest open team pane).
- Output `PANE=<H> KEY=<tabId>:<leafId> READY=<state> PROVIDER=… ACCOUNT=…` → Panes row. `READY=idle` → ready; `READY=blocked:<reason>` → read the screen, orca-ops.md § 3; NEVER press Enter before reading. Exit 7 `PROVIDER=claude` → subagent. "open: quota picked …" → rebuild `--cmd` / `--title` with the provider + account it names. "no handle" → `orca terminal list --json`, close a stray pane of this tab you did not record, tell the user.
- Prompt: "Read <TEAM>/worker.md, then execute brief <TEAM>/briefs/<ID>.md", sent per principle 3 and the clear rule.
- `PROVIDER=muse` → no `open`: create the worktree, write the prompt to `<TEAM>/briefs/<ID>.prompt`, run `pane.sh exec` (orca-ops.md § 1) as one background command. Each exec is a fresh session (no clear; a continuation = a new exec whose brief restates what it needs). Panes row: Handle `muse:<acct>`, Key `-`.
