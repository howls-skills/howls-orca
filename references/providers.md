# Providers: agy · codex panes, headless muse, claude subagents

The root pane (PM) runs claude. Worker panes run agy or codex; muse runs headless through `pane.sh exec` (Orca cannot observe its turns); claude never gets a pane: when all three are out of quota the brief goes to a claude subagent (§ 6).

## 1. Config `<ROOT>/.howl/orca.yaml` (git-tracked)

Phase 0 creates it from this block when missing; the user edits it per project.

```yaml
fallback: [agy, codex, muse, claude]   # every task; move on only when EVERY account of the current provider is out
accounts:                              # auto = the order of `howl <tool> list`
  agy: auto
  codex: auto
  muse: auto
models:                                # tier → model (a list = order to try on a capacity error); tester = the tester role
  agy:   { easy: auto-hydrogen, medium: auto-hydrogen, hard: [auto-carbon, auto-neon], tester: auto-hydrogen }
  codex: { easy: auto, medium: auto, hard: auto, tester: auto }
  muse:  { easy: auto, medium: auto, hard: auto, tester: auto }
# claude: no account or model here; subagent model per § 6
```

- agy: `auto-<family>` = the highest-version `gemini-<version>-<family>-high` in `agy models` (today `auto-hydrogen` → `gemini-4-hydrogen-high`, `auto-carbon`, `auto-neon`, `auto-argon`, `auto-flash` → `gemini-3.8-flash-high`); `auto-opus` / `auto-sonnet` = the highest-version opus / sonnet in `agy models`.
- codex / muse `auto` = no model flag (the CLI's default).
- `tester` missing → the value above. A Gemini tester can mark cases Pass unchecked: re-check its evidence before accepting.

## 2. Start commands

| | agy | codex | muse |
|---|---|---|---|
| Start | `--cmd` of `pane.sh open`: `eval "$(howl agy env <a>)" && command agy --model <m> --dangerously-skip-permissions --add-dir <ROOT>/.howl` | `eval "$(howl gpt env <a>)" && command codex [-m <m>] --dangerously-bypass-approvals-and-sandbox` | headless, no pane: `pane.sh exec muse --account <a> --cwd <WT> --prompt-file <f> [--model <m>]` (runs `command muse --approval-mode never`); cwd = worktree, briefs give absolute `.howl` paths |
| Quota (read by `pick`) | `howl agy quota <a>`, % left per model group | `howl gpt quota <a>`, % used | `howl muse quota <a>` |
| Global skills | folders in `~/.gemini/config/skills.json` (→ `~/.agents/skills`) | `~/.agents/skills` | `~/.agents/skills` |
| Project skills | `<repo>/.agents/skills` | `<repo>/.agents/skills` | `<repo>/.agents/skills` |

agy runs only interactively: the agy CLI in an Orca pane (or the Antigravity app), every brief typed into its chat box like a user (`pane.sh send`). Never run agy headless: no `-p` / `--print` / `--prompt`, no `-i` / `--prompt-interactive` (prompt passed as an argument), no `--input-format` / `--output-format`, no piped or redirected stdin, no `agy acp`, no other one-shot mode. `pane.sh open` refuses an agy `--cmd` with any of them.

agy model groups: `gemini` = every Gemini model; `claude` = opus + sonnet (one shared group). A group `howl agy quota` does not print counts as available, so a pane can still stop on quota: that is what `pick --out` is for. muse's built-in git skill forbids commits unless told: `worker.md` tells it to commit.

## 3. Choosing provider, account, model

Quota decides, never you: before every agent start (new pane, restart, model or account switch) run `pane.sh pick <group> --root <ROOT>` and use its last line; `pane.sh open --pick <group>` checks again and refuses another account. `pick` walks `fallback`, and inside a provider `accounts.<provider>`; it moves on only when EVERY account is out and skips a provider lacking its CLI or `howl`.

1. Group = the agy model the pane will run: `claude` for opus / sonnet, `gemini` for every Gemini model (agy only; codex / muse ignore it).
2. `PROVIDER=agy|codex` → a pane; `PROVIDER=muse` → `pane.sh exec` (SKILL.md § 0.3); model `models.<provider>.<tier>` (`tester-k`: `.tester`; agy `hard`: the first model of the list).
3. `PROVIDER=claude ACCOUNT=subagent` → § 6.
4. `PROVIDER=none` → stop dispatching, tell the user the reset times from the `out:` lines.
5. Never skip ahead by hand, never lower the model to stay on a provider. Record provider + account + model in the Panes table, every switch (reason, from → to) in `## Decisions`.

**Quota runs out midway** (`RESULT=provider:quota`, or no fresh `STATUS:` and the screen says quota / rate / usage limit / resource exhausted): confirm on screen → quit the agent (orca-ops.md § 1) → `pick <group> --root <ROOT> --out <provider>:<account>[:<minutes to the reset shown>]` (default 60 minutes, stored in `~/.howl/quota/`) → a pane provider answers: send its start command into the same pane, relabel, plain `send` "Read <TEAM>/worker.md and brief <file>, continue from the current worktree state"; `claude` → close the pane, same sentence to a subagent. muse: `RESULT=provider:quota` already marked the account out → `pick` again, new exec. Never reset the worktree.

**Capacity error** (`RESULT=provider:capacity`, or `503`, `No capacity`, `Model unavailable`, `overloaded`): confirm the last lines are the provider's error, not the worker's output. Never wait a second timeout, never ask the user: quit the agent, start the tier list's next model in the same pane, hand over as above; no model left → `pick --out <provider>` and continue as for quota.

## 4. The pane's shell and accounts

`--cmd` runs in the user's interactive zsh, where `agy`, `codex`, `muse` may be aliased: always `command <cli>`. Accounts come only from `howl`; never `orca account select`.

## 5. Skills: install once, every provider loads them

```bash
bash install.sh --main agy --workers codex,claude --scope user      # ~/.agents/skills (agy, codex, muse) + links in ~/.claude/skills
bash install.sh --main agy --workers codex,claude --scope project   # <repo>/.agents/skills + links in <repo>/.claude/skills
bash install.sh --status
```

`install.sh` is in the howls-skills marketplace repo (`github.com/howls-skills/howls-skills-marketplace`). Claude may use the howls plugins instead, never both. Project skills (`<core>-x-*`, `<role>-x-*`): real copy in `<repo>/.agents/skills/<name>/` + symlink in `<repo>/.claude/skills/`; worktrees check out both. Skills load at agent start: restart the agent after installing.

## 6. claude subagents

`PROVIDER=claude` (from `pick`, or `pane.sh open` exit 7) → ONE `Agent` call: `subagent_type: general-purpose`, `name: <role>-<k>`, `model` by tier, prompt = the hand-over sentence + "work only inside <the role's working dir>: start every shell command with `cd <that dir> &&`". You still create the worktree. It runs in the background; its return = `RESULT=idle`. Panes row: Handle `agent:<name>`, Key `-`, Provider `claude`, Account `subagent`. A correction → `SendMessage`; a new brief → a new subagent. Subagents count towards `MAX_PARALLEL`.

| Tier | easy | medium | hard | tester |
|---|---|---|---|---|
| `model` | `sonnet` | `sonnet` | `opus` | `sonnet` |

Never `fable`, never omit `model` (an omitted model inherits yours).
