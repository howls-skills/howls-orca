# Operating Orca

CLI syntax: `orca --help`, `orca skills get orca-cli --full`. `orca` = `ORCA` from `<TEAM>/team.env` (the CLI may be off PATH); `<H>` = a pane's `term_…` handle; `pane.sh` = `ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh`.

## 1. Standard commands

```bash
# Provider + account before any agent start (providers.md § 3)
pane.sh pick <gemini|claude> --root <ROOT> [--out <provider>[:<account>[:<minutes>]]]
#   `out: <provider> <account> <reason>` lines, then PROVIDER=agy|codex|muse ACCOUNT=<a> · PROVIDER=claude ACCOUNT=subagent · PROVIDER=none (exit 2)

# Hand over — ONE Bash command, run_in_background: true; --clear per the SKILL.md clear rule
pane.sh send [--clear] <H> "Read <TEAM>/worker.md, then execute brief <TEAM>/briefs/T-03.md" <AGENT_TIMEOUT_MS> <TEAM>/reports/T-03.md
#   RESULT=idle (0) · blocked:<reason> (3) · timeout (4) · not-started (5) · provider:quota|capacity (6) · error (1), then PANE=<H>
#   RESULT=blocked:clear: not cleared, prompt NOT sent (§ 3)
# muse (headless, never a pane; `open` refuses it) — same background rule; events in <output-file>.muse.jsonl
pane.sh exec muse --account <a> --cwd <WT> --prompt-file <TEAM>/briefs/T-03.prompt [--model <m>] [<timeout-ms>] <TEAM>/reports/T-03.md
#   RESULT=idle (0) · timeout (4) · provider:quota (6, account already marked out → pick again) · error (1), then PANE=muse:<a>
#   Never type `/clear` or any slash command yourself with `orca terminal send … --enter`: Orca takes it for a prompt that
#   starts no turn and answers not-started for that pane from then on
# Results handled together — still ONE background command; read the RESULT lines, `wait` always exits 0
export ORCA=<ORCA>; bash "<SKILL_DIR>/scripts/pane.sh" send <H1> "<prompt>" <ms> <file1> & bash "<SKILL_DIR>/scripts/pane.sh" send <H2> "<prompt>" <ms> <file2> & wait

# Diagnosis (only after the background command exited)
orca terminal list --json                              # handle, tabId, leafId, connected, orphaned
orca terminal read --terminal <H> --screen --json      # current frame (dialog, status line)
orca terminal read --terminal <H> --limit 200 --json   # history
pane.sh find <Key>                                     # HANDLE=… STATE=live|orphaned|lost

# Label, close
orca terminal set-pane-title --terminal <H> --title "<label>" --json
orca terminal close --terminal <H> --json              # ONE team pane you opened; NEVER `--tab` or `--worktree … --all`

# Dialog keys (only after reading the screen); Enter always a separate command
orca terminal send --terminal <H> --enter --json
orca terminal send --terminal <H> --text $'\e[B' --json    # arrow down ($'\e[A' up)
orca terminal send --terminal <H> --text "1" --json
orca terminal send --terminal <H> --interrupt --json       # ctrl+c

# URL of the `app - local` pane's app for the tester brief's App: line
orca ports --worktree path:<ROOT> --json
```

Quit an agent to the shell: `orca terminal send --terminal <H> --text "/exit" --enter --json` (or repeated `--interrupt`), then read `--screen` until the shell prompt shows.

## 2. Wait on events, never poll

`pane.sh send` waits only once Orca reports the turn started. Record each background command in `## Background` of `board.md`. When it exits:
- `idle` → read the output file, then § 4.
- `not-started` → do NOT send again; read the screen first.
- `blocked:<reason>` → § 3.
- `provider:quota|capacity` → providers.md § 3.
- `timeout` → read `--screen`. Still working → run `orca terminal wait --terminal <H> --for tui-idle --timeout-ms <AGENT_TIMEOUT_MS> --json` in the background (no new `send`). Two timeouts in a row on one task → tell the user.
- Idle but no `STATUS:` line → read the screen, then plain `send` "Status of <ID>? Write the file if you are done". Never restart the brief.

## 3. Incidents

- **Every dialog: read `--screen` FIRST** (`--limit 60` when the pane is small); never press Enter in a loop or before reading.
- You MAY answer: trusting `<ROOT>`, `<ROOT>/.howl`, `<ROOT>/.howl/.wt/<slug>-*` (agy / codex preselect "Yes" → bare Enter); deploying to and calling the **test** environment at `envs.test` when devops / tester is on; routine permissions inside the brief's scope (read, edit in scope or `<TEAM>`, tests / lint / build, `git status/diff/log/add/commit`, merges between `feat/<slug>*`, lockfile-frozen installs).
- You MUST ask the user (leave the state as is): a dependency or lockfile change; network beyond lockfile installs and the test environment; `git push`, `reset --hard`, `rebase`, force; `rm -rf` or mass deletion; files outside the project and its worktrees; deleting a branch other than `branch -d` of side branches at cleanup; CI or infrastructure; secrets, auth, prod; hook trust; CLI updates; anything you are unsure of.
- `blocked:agent_prompt_blocked`: a dialog stopped the prompt. Answer it per the lists above, then hand over again. The prompt already sits in the input box → do NOT resend: one bare Enter, confirm the turn started, background `orca terminal wait … --for tui-idle`.
- `blocked:clear`: still working → the brief is not finished, wait (§ 2); a dialog → answer it; then `send --clear` again. Repeats, or the provider has no clear command → close the pane, open a new one on the same model.
- `blocked:agent-trust-workspace` → may-answer list; then `orca terminal wait … --for tui-idle --timeout-ms 60000`.
- `blocked:agent-sign-in-prompt` at start: usually clears in seconds; `wait` once more; a real login → ask the user.
- `blocked:agent-update-prompt` (default "Update now"): do NOT press Enter; send the number of "Skip", read again.
- `blocked:agent-hooks-review-prompt`, `blocked:agent-interactive-prompt` beyond a plain "Press enter to continue" → ask the user.
- `send` error or lost reply: NEVER resend blindly; repeat with `--retry-request <requestId>`; no id → read the screen.
- `pane.sh open` "no handle" with the anchor `orphaned: true`: the tab is not mounted. Ask the user to bring the run's tab on screen, then `pane.sh find <anchor Key>`; `live` → open again.
- Watchdog prompt "The last turn ended on an API error": read `board.md`, `plan.md`, `team.env`, check each `## Background` row, continue.
- `terminal_handle_stale` or a command failing midway (Orca quit / restarted): `orca status --json`; not running → `orca open --json`; then `pane.sh find <Key>` per open pane: `live` → use the new handle, rerun the wait (no new `send`); `orphaned` with a brief running → keep it, rerun the wait, ask the user to show the tab; `orphaned` idle → close it, open a new pane; `lost` → open a new pane. Never send to both an old and a new handle.
- Orca quits repeatedly, or a worker hangs on "Running command…" → stop dispatching, tell the user.
- Agent died, pane at a shell prompt: `pane.sh pick` → agy / codex → send the start command (providers.md § 2) into that pane, relabel, wait for idle; `PROVIDER=claude` → close the pane, subagent. Pane gone → open a new split (SKILL.md § 0.3). Resend `worker.md` + the brief; note it on the board.
- Start command reports a flag error → it ran through an alias: always `command <cli>`.
- Tester `NEED_INPUT` for a test account → ask the user, write `<ROOT>/.howl/tester/.env` mode `0600`, add it to `.gitignore`, hand over again. Login / OTP / captcha fails → ask the user to log in by hand in the tester's browser tab.
- Worker lacks the named skill → plain `send` "Read <the brief's file: path> and follow it"; give the user the install command (providers.md § 5).
- agy cannot read `<ROOT>/.howl` despite `--add-dir` → copy the needed files into `<worktree>/.howl/orca/<slug>/` (git-excluded) and point the brief there.
- Lint / test at `<ROOT>` also scan `.howl/.wt/` → run them inside the worktree; changing a tool's ignore list → ask the user.

## 4. After DONE: verify, then merge

Never trust the report. One Bash command:
1. `git -C <wt> status --short` clean; `git -C <wt> diff --stat feat/<slug>...HEAD` touches only `May edit` files; no lockfile / new dependency.
2. Rerun the brief's Verify gates yourself inside the worktree; exit codes must match the report.
3. Report has the mandatory lines of templates.md § 1 and a `skills:` line naming the core skill's `SKILL.md`; missing → plain `send` to redo that part.
4. Unasked design decisions in the diff → note them for the user (SKILL.md principle 5).
5. Green → `git -C <ROOT> merge --no-ff <side branch>` into `feat/<slug>`, rerun the unit tests. Conflict or red → `git merge --abort`, a fix brief to the same pane.

Out of scope → no merge, a fix brief. Signs of anything on the ask list of § 3 → stop dispatching to that worker, tell the user. A tester / review output: check its files exist and its counts add up before moving a batch. No dialog stops a wrong command: the brief, `worker.md` and this check are the only limits.

## 5. Closing panes and cleaning up

A role with no work left: steps 1–2 for that pane only. End of run (after the last merge is green; a failed merge → no cleanup), real values from `team.env` and `board.md`:

1. `git -C <wt> status --short` per `<ROOT>/.howl/.wt/<slug>-*`; uncommitted changes → tell the user, skip that worktree.
2. Close exactly the panes marked `open` (`orca terminal close --terminal <H> --json`), mark them `closed`; an `agent:<name>` row is just marked. Stop the watchdog background task.
3. `git worktree remove <wt>` each; refused → give the user the error verbatim, NEVER `--force`.
4. `git -C <ROOT> branch -d <side branch>` whose worktree is gone; never `-D`; unmerged → keep, tell the user.
5. Keep `feat/<slug>` and `<TEAM>`; merging into `<BASE>` and pushing are the user's.
6. `## Decisions`: `worktree: removed n / kept n (reason)`, side branches deleted / kept.
