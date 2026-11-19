# Providers: agy · codex · claude

The root pane (PM and BA) runs claude; worker panes (Dev, Tester, DevOps) run any provider. Every worker role and task shares one provider order (agy > codex > claude) read from `<ROOT>/.howl/orca.yaml`; this file covers starting an agent, choosing an account, reading quota, and where each provider loads skills from.

## 1. Config `<ROOT>/.howl/orca.yaml` (git-tracked)

Phase 0 creates it with the defaults below when missing and tells the user in one line; the user edits it per project.

```yaml
fallback: [agy, codex, claude]      # every role, every task: the first provider with quota; move on only when EVERY account of the current one is exhausted
accounts:                           # account priority; auto = `hag list` / `hcx list` / `hcc list`
  agy: auto
  codex: auto
  claude: auto
models:                             # tier → model; hard = the model that plans hard tasks (a list = the order to try); hard tasks are coded on medium; tester = the tester role's model
  agy:    { easy: auto-flash, medium: auto-flash, hard: [auto-opus, auto-sonnet, auto-flash], tester: auto-sonnet }
  codex:  { easy: auto, medium: auto, hard: auto, tester: auto }
  claude: { easy: sonnet, medium: sonnet, hard: opus, tester: sonnet }
```

- `tester` missing from a provider's map (a file older than this key) → the value above for that provider, never `easy`: a flash tester marks cases Pass without checking them.

- agy: `auto-flash` = the highest-version `gemini-*-flash-high`; `auto-opus` / `auto-sonnet` = the highest-version opus / sonnet in `agy models` (block 0.2 of SKILL.md).
- `auto` (codex): pass no `-m`, codex uses its default model.

## 2. Provider table

| | agy | codex | claude |
|---|---|---|---|
| Command in `--cmd` (after the account `eval`) | `command agy` | `command codex` | `command claude` |
| Flags | `--model <m> --dangerously-skip-permissions --add-dir <dir>` | `[-m <m>] --dangerously-bypass-approvals-and-sandbox` | `--model <m> --dangerously-skip-permissions --add-dir <dir>` |
| Account (start of `--cmd`) | `eval "$(hag env <acct>)"` | `eval "$(hcx env <acct>)"` | `eval "$(hcc env <acct>)"` |
| Quota | `hag quota` — % **left** (5h, weekly), per model group | `hcx quota` — % **used** (5h, 7d) | `hcc quota` — % **used** (5h, 7d) |
| Has quota when | > 0% left in both 5h and weekly for the group needed | < 100% used in both 5h and 7d | < 100% used in both 5h and 7d |
| Global skills | `~/.gemini/config/skills.json` → `~/.agents/skills` (§ 4) | `~/.agents/skills` (read directly) | `~/.claude/skills` (or the howls plugins) |
| Project skills | `<repo>/.agents/skills` | `<repo>/.agents/skills` | `<repo>/.claude/skills` |

agy quota groups: flash → "Gemini Models"; opus, sonnet → "Claude and GPT models" (one shared group). A group `hag quota` does not print counts as having quota.

## 3. Choosing provider + account + model for a pane

Check quota (table § 2) before opening each pane. Switch account with `eval "$(hag|hcx|hcc env <acct>)"`.

1. Provider = the first element of `fallback` with at least one account that has quota for the model needed. Default agy > codex > claude, for every role and task.
2. Account = the first account in `accounts.<provider>` with quota (table § 2) for the model group needed.
3. agy, planning a `hard` task — walk the list `models.agy.hard`: `auto-opus`, then `auto-sonnet`, on any agy account with quota in the group "Claude and GPT models" (try every account before lowering the model). The group is exhausted on every agy account → `auto-flash`, still agy, no provider switch. Record the downgrade under `## Decisions`.
4. Role `tester`, every brief: `models.<provider>.tester`. agy: any account with quota in that model's group; the group exhausted on every agy account → the next provider (step 6), never a lower model.
5. agy, tiers `easy` / `medium` and coding a `hard` task: `auto-flash`; never spend opus / sonnet quota.
6. Switch provider ONLY when every account of the current provider is out of quota for the work, or on a capacity error (below): agy exhausted → codex; codex exhausted → claude; use the same tier's model (or `tester`) of the new provider.
7. Every provider exhausted → stop handing out new work, tell the user the earliest reset time.
8. Record provider + account + model in the Panes table; every switch (reason, from → to) under `## Decisions` of `board.md`.

Capacity error (`RESULT=provider:capacity`, or the screen says `503`, `No capacity`, `Model unavailable` or `overloaded`): the model is down for every account while the quota tool still shows quota. Read the screen once to confirm the last lines are the provider's own error, not the worker's output. Then never let the pane run a second timeout and never ask the user: quit the agent, take the next model of the tier's list, else the next provider of `fallback`, start it in the same pane and hand over as below (work already in the worktree stays). Record the switch under `## Decisions` and as a `Ruling:`.

Quota runs out midway (`RESULT=provider:quota`, or the wait returns, the output file has no `STATUS:` and the screen says quota / rate limit / usage limit / resource exhausted): read the screen to confirm → quit the agent to the shell → choose again per steps 1–6 → send into the same pane `eval "$(<tool> env <new acct>)" && command <cli> <flags>` (orca-ops.md § 3), relabel with `terminal set-pane-title` → hand over "Read <TEAM>/worker.md, brief <file>[, approved plan <file>], continue from the current worktree state". Never reset the worktree.

## 4. Skills: install once, every provider loads them

Install the howls-team set with `install.sh` from the howls-skills marketplace repo (`github.com/howls-skills/howls-skills-marketplace`): one real copy in the main provider's skills folder, symlinks for the other providers, user or project scope.

```bash
bash install.sh --main agy --workers codex,claude --scope user      # ~/.agents/skills (agy + codex) + links in ~/.claude/skills
bash install.sh --main agy --workers codex,claude --scope project   # <repo>/.agents/skills + links in <repo>/.claude/skills
bash install.sh --status                                            # what is installed, duplicates, drift
```

- agy reads the folders listed in `~/.gemini/config/skills.json` (`install.sh` adds `~/.agents/skills`); `~/.gemini/config` is shared by every `hag` account, `~/.claude/skills` through `hcc`, `~/.agents/skills` by codex through `hcx`.
- Claude may instead use the howls plugins from the marketplace; never both, or every skill is listed twice.
- Project skills made by `pm-evolve` (`<core>-x-*`, `<role>-x-*`): real copy in `<repo>/.agents/skills/<name>/` + symlink `<repo>/.claude/skills/<name>` → every provider loads them. Worktree `<ROOT>/.howl/.wt/<slug>-dev-k` checks out both folders.
- Every pane sees the whole howls-team set (no per-role filter): the brief names the role's skill, `worker.md` forbids the others.
- Skills load when an agent starts: after installing, restart the agent in the pane.

## 5. The pane's shell and accounts

`--cmd` runs in the user's interactive shell (zsh), so the user's aliases and functions apply: `claude`, `codex`, `agy` may be wrapped (extra flags, a forced account). Always call `command <cli>` to run the real binary with the flags of § 2 and the account just set by `eval`.

Accounts are chosen per pane with `hag` / `hcx` / `hcc` only. Never use `orca account select`: it selects per host (it changes the user's own default for every later launch), not per pane, and does not rotate on exhausted quota.
