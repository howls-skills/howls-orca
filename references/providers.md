# Providers: agy · codex panes, claude subagents

The root pane (PM and BA) runs claude. Worker panes (Dev, Tester, DevOps) run agy or codex only; claude never gets a pane: when agy and codex are out of quota for the work, the same brief goes to a claude subagent of the root pane (the `Agent` tool, [SKILL.md](../SKILL.md) § 5). Every worker role and task shares one order (agy > codex > claude) read from `<ROOT>/.howl/orca.yaml`; this file covers picking provider + account, starting an agent, reading quota, and where each provider loads skills from.

## 1. Config `<ROOT>/.howl/orca.yaml` (git-tracked)

Phase 0 creates it with the defaults below when missing and tells the user in one line; the user edits it per project.

```yaml
fallback: [agy, codex, claude]      # every role, every task: agy panes, then codex panes, then claude subagents; move on only when EVERY account of the current one is out of quota
accounts:                           # account priority; auto = the order of `howl agy list` / `howl gpt list`
  agy: auto
  codex: auto
models:                             # tier → model; hard = the model that plans hard tasks (a list = the order to try on a capacity error); hard tasks are coded on medium; tester = the tester role's model
  agy:    { easy: auto-flash, medium: auto-flash, hard: [auto-opus, auto-sonnet], tester: auto-sonnet }
  codex:  { easy: auto, medium: auto, hard: auto, tester: auto }
# claude has no account or model here: it runs as a subagent of the root pane, model per the tier table of pm-orchestrate references/delegation.md
```

- `tester` missing from a provider's map (a file older than this key) → the value above for that provider, never `easy`: a flash tester marks cases Pass without checking them.
- agy: `auto-flash` = the highest-version `gemini-*-flash-high`; `auto-opus` / `auto-sonnet` = the highest-version opus / sonnet in `agy models` (block 0.2 of SKILL.md).
- `auto` (codex): pass no `-m`, codex uses its default model.
- An older file's `accounts.claude` and `models.claude` are ignored, and so is `auto-flash` inside `models.agy.hard` (a hard task is never planned on flash); block 0.2 prints a WARNING for each.

## 2. Provider table

| | agy | codex |
|---|---|---|
| Command in `--cmd` (after the account `eval`) | `command agy` | `command codex` |
| Flags | `--model <m> --dangerously-skip-permissions --add-dir <dir>` | `[-m <m>] --dangerously-bypass-approvals-and-sandbox` |
| Account (start of `--cmd`) | `eval "$(howl agy env <acct>)"` | `eval "$(howl gpt env <acct>)"` |
| Quota (read by `pane.sh pick`) | `howl agy quota <acct>` — % **left** per window, per model group | `howl gpt quota <acct>` — % **used** per window |
| Out of quota when | a window of the group needed shows 0% left, or the tool prints an error | a window shows ≥ 100% used, or the tool prints an error |
| Global skills | `~/.gemini/config/skills.json` → `~/.agents/skills` (§ 4) | `~/.agents/skills` (read directly) |
| Project skills | `<repo>/.agents/skills` | `<repo>/.agents/skills` |

agy model groups: `gemini` = flash ("Gemini models"); `claude` = opus and sonnet ("Claude and GPT models", one shared group). `howl agy quota` prints a model group only while it has usage in the current window; a group it does not print counts as available, so a pane can still stop on a quota error: that is what `pick --out` is for (§ 3). claude (the root pane and its subagents) loads skills from `~/.claude/skills` or the howls plugins, project skills from `<repo>/.claude/skills`.

## 3. Choosing provider + account + model

Quota decides, never you: before every agent start (a new pane, a restart, a model switch, an account switch) run `ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh pick <gemini|claude> --root <ROOT>` and use the provider + account of its last line. `pane.sh open --pick <group>` runs the same check again and refuses any other account.

`pick` walks `fallback` in order and, inside a provider, `accounts.<provider>` in order (`auto` = the order of `howl agy list` / `howl gpt list`); it moves to the next provider only when EVERY account of the current one is out, and skips a provider without its CLI or account tool. Output: `out: <provider> <account> <reason>` lines, then one last line `PROVIDER=agy ACCOUNT=<a>` | `PROVIDER=codex ACCOUNT=<a>` | `PROVIDER=claude ACCOUNT=subagent` | `PROVIDER=none` (exit 2).

1. Group of the work: `claude` (agy opus / sonnet) for a `tester-k` pane and for planning a `hard` task; `gemini` (agy flash) for everything else (tiers `easy` / `medium`, coding a `hard` task, `devops`).
2. `PROVIDER=agy|codex` → a pane on that account, model `models.<provider>.<tier>` (a `tester-k` pane: `models.<provider>.tester`; agy planning a `hard` task: the first model of `models.agy.hard`).
3. `PROVIDER=claude ACCOUNT=subagent` → no pane: the brief goes to a claude subagent (SKILL.md § 5).
4. `PROVIDER=none` → stop handing out new work, tell the user the reset times shown in the `out:` lines.
5. Never skip ahead by hand and never lower the model to stay on a provider.
6. Record provider + account + model in the Panes table; every switch (reason, from → to, the `out:` lines) under `## Decisions` of `board.md`.

Quota runs out midway (`RESULT=provider:quota`, or the wait returns, the output file has no `STATUS:` and the screen says quota / rate limit / usage limit / resource exhausted): read the screen to confirm → quit the agent to the shell (orca-ops.md § 4.4, step 1 of the agy pane) → `pane.sh pick <group> --root <ROOT> --out <provider>:<account>[:<minutes until the reset the screen shows>]` (marks that account out for the group, default 60 minutes, in `~/.howl/quota/`, then picks again) → agy / codex answer: send into the same pane `eval "$(<tool> env <acct>)" && command <cli> <flags>` (orca-ops.md § 3), relabel with `terminal set-pane-title`, hand over "Read <TEAM>/worker.md, brief <file>[, approved plan <file>], continue from the current worktree state"; claude answer: close the pane (orca-ops.md § 6 step 2) and hand the same sentence to a subagent. Never reset the worktree.

Capacity error (`RESULT=provider:capacity`, or the screen says `503`, `No capacity`, `Model unavailable` or `overloaded`): the model is down for every account while the quota tool still shows quota. Read the screen once to confirm the last lines are the provider's own error, not the worker's output. Then never let the pane run a second timeout and never ask the user: quit the agent, take the next model of the tier's list (agy `hard`: `auto-opus` → `auto-sonnet`), start it in the same pane and hand over as above (work already in the worktree stays); no model left → `pane.sh pick <group> --root <ROOT> --out <provider>` and continue as in the quota paragraph. Record the switch under `## Decisions` and as a `Ruling:`.

## 4. Skills: install once, every provider loads them

Install the howls-team set with `install.sh` from the howls-skills marketplace repo (`github.com/howls-skills/howls-skills-marketplace`): one real copy in the main provider's skills folder, symlinks for the other providers, user or project scope.

```bash
bash install.sh --main agy --workers codex,claude --scope user      # ~/.agents/skills (agy + codex) + links in ~/.claude/skills
bash install.sh --main agy --workers codex,claude --scope project   # <repo>/.agents/skills + links in <repo>/.claude/skills
bash install.sh --status                                            # what is installed, duplicates, drift
```

- agy reads the folders listed in `~/.gemini/config/skills.json` (`install.sh` adds `~/.agents/skills`); `~/.gemini/config` is shared by every `howl agy` account, `~/.agents/skills` by codex through `howl gpt`; claude subagents read `~/.claude/skills` like the root pane.
- Claude may instead use the howls plugins from the marketplace; never both, or every skill is listed twice.
- Project skills made by `pm-evolve` (`<core>-x-*`, `<role>-x-*`): real copy in `<repo>/.agents/skills/<name>/` + symlink `<repo>/.claude/skills/<name>` → every provider loads them. Worktree `<ROOT>/.howl/.wt/<slug>-dev-k` checks out both folders.
- Every pane and subagent sees the whole howls-team set (no per-role filter): the brief names the role's skill, `worker.md` forbids the others.
- Skills load when an agent starts: after installing, restart the agent in the pane.

## 5. The pane's shell and accounts

`--cmd` runs in the user's interactive shell (zsh), so the user's aliases and functions apply: `codex`, `agy` may be wrapped (extra flags, a forced account). Always call `command <cli>` to run the real binary with the flags of § 2 and the account just set by `eval`.

Accounts are chosen per pane with `howl` only. Never use `orca account select`: it selects per host (it changes the user's own default for every later launch), not per pane, and does not rotate on exhausted quota.
