# Operating Orca

CLI syntax: `orca --help` and `orca skills get orca-cli --full` (match the installed app). This file only says how the PM uses it. `orca` = the `ORCA` value in `<TEAM>/team.env` (the CLI may be off PATH); `<H>` = a pane's `term_…` handle from the Panes table; `pane.sh` = `<SKILL_DIR>/scripts/pane.sh`, called with `ORCA=<that value>` in front.

## 1. Standard commands

```bash
# Provider + account for an agent start (providers.md § 3) — group gemini (flash work) or claude (tester, hard plan)
ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh pick <gemini|claude> --root <ROOT> [--out <provider>[:<account>[:<minutes>]]]
#   `out: <provider> <account> <reason>` lines, then the last line:
#   PROVIDER=agy ACCOUNT=<a> · PROVIDER=codex ACCOUNT=<a> · PROVIDER=claude ACCOUNT=subagent (no pane: SKILL.md § 5) · PROVIDER=none (exit 2)

# Hand over work — ONE Bash command with run_in_background: true
ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh send <H> "Plan approved. Execute brief <TEAM>/briefs/T-03.md, write report <TEAM>/reports/T-03.md" <AGENT_TIMEOUT_MS> <TEAM>/reports/T-03.md
#   RESULT=idle (exit 0) · blocked:<reason> (3) · timeout (4) · not-started (5) · provider:quota|capacity (6) · error (1), then PANE=<H>
# A new brief to a pane that worked on another one before: --clear starts it on a fresh conversation (SKILL.md § 5 Lifecycle)
ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh send --clear <H> "Read <TEAM>/worker.md, then execute brief <TEAM>/briefs/T-04.md" <AGENT_TIMEOUT_MS> <TEAM>/reports/T-04.md
#   RESULT=blocked:clear (exit 3): the pane was not cleared and the prompt was NOT sent (§ 3)
#   Never type `/clear` or another slash command into a worker yourself with `orca terminal send … --enter`: Orca takes it for a
#   prompt that starts no turn, and from then on answers not-started for every hand-over to that pane
# Results handled together (SKILL.md § 6 principle 3) — still ONE background command, one RESULT line per pane
export ORCA=<ORCA>; bash "<SKILL_DIR>/scripts/pane.sh" send <H1> "<prompt>" <ms> <file1> & bash "<SKILL_DIR>/scripts/pane.sh" send <H2> "<prompt>" <ms> <file2> & wait
#   `wait` exits 0 whatever the panes returned: read the RESULT lines, not the exit code

# Diagnosis (only after the background command exited: timeout, idle without STATUS, incident)
orca terminal list --json                          # live panes: handle, tabId, leafId, connected, orphaned
orca worktree ps --json                            # agents per worktree
orca terminal read --terminal <H> --screen --json  # the current frame (dialog, status line)
orca terminal read --terminal <H> --limit 200 --json   # output history
ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh find <Key>   # HANDLE=… STATE=live|orphaned, or STATE=lost; brings an unmounted tab on screen first

# Pane label, closing a pane
orca terminal set-pane-title --terminal <H> --title "dev-1 - <provider> <model> - <acct>" --json   # lost on app restart → set again
orca terminal close --terminal <H> --json          # ONE team pane you opened; NEVER `--tab` (the tab may hold the PM's pane) or `--worktree … --all`

# Answering a dialog (only after reading the screen)
orca terminal send --terminal <H> --enter --json           # bare Enter
orca terminal send --terminal <H> --text $'\e[B' --json     # arrow down ($'\e[A' up); Enter as a separate command
orca terminal send --terminal <H> --text "1" --json        # a number key
orca terminal send --terminal <H> --interrupt --json       # ctrl+c

# URL of an app started in a pane (pane `app - local`, DevOps off) for the tester brief's `App:` line
orca ports --worktree path:<ROOT> --json           # .result.ports[]: `url` when the server printed one, else http://<connectHost>:<port>
```

## 2. Wait on events, never poll

- `pane.sh send` only starts waiting once Orca reports the turn started. `RESULT=not-started` = the input was accepted but nothing proves the agent took the turn: do NOT send again; read the screen (`--screen`) first.
- Parallel = several background commands, one per pane. Record each in the `## Background` table of `board.md` (start, timeout).

When the background command exits:
- `RESULT=idle` → read the output file named in the brief (plan, report, review …).
- `RESULT=blocked:<reason>` → § 3.
- `RESULT=provider:quota|capacity` → the output file has no fresh `STATUS:` and the screen shows a provider error: providers.md § 3.
- `RESULT=timeout` → `orca terminal read --terminal <H> --screen --json`.
  - Still working → run in the background again `orca terminal wait --terminal <H> --for tui-idle --timeout-ms <AGENT_TIMEOUT_MS> --json` (no new `send`).
  - 2 timeouts in a row on the same task → tell the user.
- Idle but the output file has no `STATUS:` line → read the screen, then hand over "Status of <ID>? Write the file if you are done". Never restart the brief from scratch.

## 3. Incidents

- `RESULT=blocked:agent_prompt_blocked`: Orca saw a dialog or notice and did not submit the prompt. Read the screen (`--screen`, and `--limit 60` when the pane is too small to show it all). A permission / trust dialog → answer it (§ 5) with `--text` and `--enter` as two commands, then hand over again. The prompt text already sits in the agent's input box (seen with agy right after the trust dialog) → do NOT send it again: press bare Enter once, confirm on screen that the turn started, then run in the background `orca terminal wait --terminal <H> --for tui-idle --timeout-ms <AGENT_TIMEOUT_MS> --json`.
- `RESULT=blocked:clear`: `send --clear` could not put the agent on a fresh conversation (the pane was still working, showed a dialog, or Orca refused the keys) and did NOT send the prompt. Read the screen: still working → that brief is not finished, wait for it (§ 2); a dialog → answer it (§ 5). Then hand over again with `send --clear`.
- A `send` error or a lost reply midway: NEVER resend blindly — repeat the same command with `--retry-request <requestId>` from the receipt; no id → read the screen first.
- `blocked:agent-trust-workspace`: the folder-trust dialog → apply § 5. agy and codex preselect "Yes" → bare Enter. Then `orca terminal wait … --for tui-idle --timeout-ms 60000`.
- `blocked:agent-sign-in-prompt` at start: usually passes in seconds (the agent signs in with the account from `eval`). `wait` once more; still there → read the screen; a real login is needed → ask the user.
- `blocked:agent-update-prompt` (codex "Update available", default "Update now"): do NOT press Enter. Send the number of "Skip" (`--text "2"`), read the screen again. Updating a CLI is the user's job.
- `blocked:agent-hooks-review-prompt` (codex "Hooks need review"): trusting a hook is the user's decision → ask, leave the state as is.
- `blocked:agent-interactive-prompt`: another dialog (welcome screen, model picker …). Read the screen; only a "Press enter to continue" notice → bare Enter; anything outside the self-approval list of § 5 → ask the user.
- Every dialog: read `--screen` FIRST, never press Enter in a loop.
- `pane.sh open` reports "no handle" and `orca terminal list --json` shows the anchor pane `orphaned: true`: the run's tab is not mounted in the UI (it was opened by CLI without focus). `pane.sh open` and `pane.sh find` already ran `orca terminal switch` and looked again. Still failing → keep working through the handles, ask the user to bring the run's tab on screen, then run `pane.sh find <anchor pane Key>` once: `STATE=live` → open. A pane created meanwhile: read its screen, confirm its cwd, record it in the Panes table.
- You are prompted "The last turn ended on an API error" (the watchdog of SKILL.md § 0.3): read the ledger, `board.md` and `team.env` again, check each `## Background` row against the tasks still running, continue at `next:`.
- `terminal_handle_stale` or a command failing midway: usually the Orca app quit or restarted (panes survive through the terminal daemon, but a handle may be replaced and a pane may come back `orphaned`, i.e. alive with no visible tab). `orca status --json`; `runtime.state: not_running` → `orca open --json`; then `pane.sh find <Key>` for each open pane: `STATE=live` → use the printed handle (update the Panes table when it changed) and run the wait again in the background (no new `send`); `STATE=orphaned` (`find` already tried to mount the tab) → the pane still answers through its handle but nothing can be split from it: a brief still running in it (`## Background`) → keep it, run the wait again and ask the user to bring the run's tab on screen; idle → `orca terminal close --terminal <HANDLE>`, then open a new pane (the "agent died" bullet below); `STATE=lost` → the pane is gone, open a new one. Never send to both an old and a replacement handle.
- The Orca app quits repeatedly while a worker runs, or a worker sits on "Running command…" with no child process (`pgrep -P <agent pid>` empty). Stop handing out new work, tell the user; suggest moving that role to another provider or running the run with `subagents`.
- The agent died, the pane is at a shell prompt: run `pane.sh pick <group> --root <ROOT>` first (providers.md § 3). agy / codex answer → send the start command into that pane again — `orca terminal send --terminal <H> --text 'eval "$(<tool> env <acct>)" && command <cli> <flags>' --enter --json` (provider + account from `pick`, model by tier), relabel when it changed, wait for idle; `PROVIDER=claude` → close the pane (§ 6 step 2) and hand the brief to a subagent (SKILL.md § 5). The pane is gone → open a new split in the run's tab per SKILL.md § 0.4 (never a new tab), update the Panes table. Send `<TEAM>/worker.md` + the current brief again and note it on the board (the new agent remembers nothing).
- The start command reports a flag error (e.g. codex `--ask-for-approval … cannot be used with …`): it ran through a shell alias. Always call `command <cli>`.
- Tester `NEED_INPUT` for a missing test account → ask the user, write `<ROOT>/.howl/tester/.env` with mode `0600`, add it to `.gitignore`, hand over again; a failed login / OTP / 2FA / captcha → ask the user to log in by hand in the tester's Orca browser tab (driver `orca`) or in the Playwright Chrome window (driver `playwright`).
- A worker says it lacks the skill named in the brief: the skill is not installed for that provider (providers.md § 4) → hand over "Read <the brief's file: path> and follow it"; give the user the install command (skills load at start, so the agent must be restarted after installing).
- agy cannot read a file under `<ROOT>/.howl`: the main way is `--add-dir <ROOT>/.howl` at start. Still failing → copy the files needed (`worker.md`, `config.md`, brief, SRS, design, plan …) into `<worktree>/.howl/orca/<slug>/` (git-excluded like `<TEAM>`), use that path in the brief; you read the output there by absolute path.
- Lint / test / grep run at `<ROOT>` also scan `.howl/.wt/` (e.g. duplicate tests) → run the command inside the worktree; a tool's ignore list needs changing → ask the user.

## 4. Plan gate (file-based)

Workers start with bypassed permissions. Never switch on a provider's plan mode (it differs between agy and codex and costs tool calls): the gate is the plan file + `worker.md`. Which briefs plan first: SKILL.md § 6 principle 4 (prompt "plan ONLY" → plan file → you approve → "Plan approved. Execute"); every other brief runs at once and the diff check of § 4.5 is its gate.

### 4.2 Planning
Prompt per SKILL.md § 0.4. The worker writes the plan to the brief's plan file (`T-nn`: `<ROOT>/.howl/dev/plans/<slug>-t<n>.md`; others `<TEAM>/plans/<ID>.md`; template in `<TEAM>/worker.md`), last line `STATUS: PLAN_READY`, then stops. `worker.md` forbids editing any other file before approval; the diff check of § 4.5 catches a violation.

### 4.3 Approval criteria (all four)
- Touches only files the brief allows.
- Adds no dependency, changes no schema / public API beyond the design.
- Covers the brief's `Verify` and its Sources / Batch rows; new logic has tests written first and the C1 gate (`dev-implement`), a bug has a regression unit test (`dev-bugfix`).
- Changes no decision of the approved SRS, design or task plan (a change → back to pm-orchestrate, SKILL.md § Contract).

A plan touching the "MUST ask the user" list of § 5 → ask the user.

### 4.4 Approve / send back
- **Approve**: prompt "Plan approved. Execute brief <TEAM>/briefs/<ID>.md, write report <TEAM>/reports/<ID>.md".
- **Approve a hard task** (planned on the tier `hard` model, coded on the tier `medium` model), by where it was planned:
  - **agy pane**:
    1. Quit the agent (`orca terminal send --terminal <H> --text "/exit" --enter --json`, or repeat `--interrupt` when needed); `orca terminal read --terminal <H> --screen --json` until the shell prompt shows.
    2. `pane.sh pick gemini --root <ROOT>`: the same account → `orca terminal send --terminal <H> --text 'command agy <providers.md § 2 flags with the tier medium model>' --enter --json` (the account stays in the pane's environment); another agy or codex account → the same send with `eval "$(<tool> env <acct>)" && command <cli> <flags>`; then `orca terminal wait --terminal <H> --for tui-idle --timeout-ms 90000 --json`. `PROVIDER=claude` → close the pane (§ 6 step 2) and hand the prompt of step 4 below to a subagent (SKILL.md § 5).
    3. `orca terminal set-pane-title --terminal <H> --title "<name> - <provider> <medium model> - <acct>" --json`, update Provider / Model / Account in the Panes table.
    4. Prompt "Read <TEAM>/worker.md and the approved plan <the brief's plan file>, execute brief <TEAM>/briefs/<ID>.md, write report <TEAM>/reports/<ID>.md".
  - **codex pane**: `models.codex.hard` equals `models.codex.medium` (the default) → the plain **Approve** prompt; they differ → the agy steps with `command codex`.
  - **claude subagent**: `SendMessage` to that agent with the plain **Approve** prompt.
- **Send back**: a one-line comment as the prompt (a claude subagent: through `SendMessage`; long → append it to the brief and point there). At most `MAX_PLAN_ROUNDS` rounds, then ask the user.
- Record every approval / send-back under `## Approvals` of `board.md` (brief, round, result). Deciding for the user past `MAX_PLAN_ROUNDS` → add a `Ruling:` to the pm-orchestrate ledger.

### 4.5 After DONE
- `git -C <wt> status --short` and `git -C <wt> diff --stat feat/<slug>...HEAD` contain only files the brief allows; no lockfile / new dependency.
- Out of scope → no merge, a fix brief naming the extra files. Signs that something from the "MUST ask the user" list was done → stop handing work to that worker, tell the user.

No dialog stops a wrong command before it runs: the only limits are the brief ("May edit" / "Must not edit"), `worker.md` and this diff check.

## 5. Approving on the user's behalf

The default is to ask the user before answering any dialog of another agent. The "MAY approve" list below is the user's explicit delegation to the PM role and overrides that default only within the scope listed.

You MAY approve:
- Trusting the folders `<ROOT>`, `<ROOT>/.howl`, `<ROOT>/.howl/.wt/<slug>-dev-k`, `<ROOT>/.howl/.wt/<slug>-devops` (and `<ROOT>/.howl` through `--add-dir`).
- Deploying to the **test** environment and calling the test app (browser / HTTP) when Gate 1 switched DevOps / Tester on, exactly at `envs.test` of `.howl/config.yaml`.
- A worker plan that meets every criterion of § 4.3.
- The rare permission dialog (agy in bypass mode usually asks nothing): reading / searching project files; creating / editing files inside the brief's scope and inside `<TEAM>`; running tests, lint, typecheck, build, formatter; `git status/diff/log/add/commit`; `git merge` between `feat/<slug>*` branches; installing dependencies from the existing lockfile without changing it (e.g. `npm ci`, `pnpm install --frozen-lockfile`); the out-of-tree coverage measurement of `dev-implement` (`references/coverage.md` §1b).

You MUST ask the user before approving anything under the four stop reasons of `pm-orchestrate` `references/delegation.md`, plus the pane-specific ones: a dependency or lockfile change, network beyond lockfile installs and the test environment (the coverage measurement above excepted), `git push` / `reset --hard` / `rebase` / force, `rm -rf` or mass deletion, editing files outside the project and the team's worktrees, deleting a branch other than `branch -d` of side branches during cleanup (§ 6), editing CI or infrastructure, anything you are not sure about (leave the blocked state as is and ask). Bypassed workers ask no permission: `worker.md` (`STATUS: NEED_INPUT`), the brief and the diff check of § 4.5 keep this list. Record every approval under `## Approvals` of `board.md`.

## 6. Closing panes and cleaning up

- When to close: SKILL.md § 5 Lifecycle. A role with no work left in the run: steps 1–2 for that pane only; the worktree stays for a later pane in the same slot.
- **End of run** (automatic, after the last side-branch merge of step 4 is green; a failed merge → no cleanup): the whole section, then stop the watchdog's background task. Use the real values from `<TEAM>/team.env` and `board.md`:

1. `git -C <wt> status --short` for each `<ROOT>/.howl/.wt/<slug>-dev-k` and `<ROOT>/.howl/.wt/<slug>-devops`. Uncommitted changes → tell the user, skip that worktree.
2. Panes still marked `open` in the Panes table → close exactly those, touch no other pane (closing a pane ends the agent inside), mark them `closed` (an `agent:<name>` row is a returned subagent: nothing to close, just mark it):
   ```bash
   orca terminal close --terminal <H> --json
   ```
3. `git worktree remove <wt>` for each worktree. The command refuses → give the user the error verbatim, NEVER add `--force`.
4. `git -C <ROOT> branch -d <branch>` for each `feat/<slug>-dev-k` / `feat/<slug>-devops` whose worktree is gone. Only `-d`, never `-D`; an unmerged branch → keep it, tell the user.
5. The repo stays registered in Orca; keep `feat/<slug>` and the `<TEAM>` directory (`.howl/orca/<slug>/`). Merging into `<BASE>` and pushing remain the user's.
6. Write to `## Decisions` of `board.md`: `worktree: removed n / kept n (reason)`, side branches deleted / kept; use the same line for the **orca** item of the Return block.

## 7. Quota, accounts, switching provider

[providers.md](providers.md) § 3.
