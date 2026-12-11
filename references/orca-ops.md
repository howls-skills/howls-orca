# Operating Orca

CLI syntax: `orca --help`, `orca skills get orca-cli --full`. `orca` = `ORCA` from `<TEAM>/team.env` (the CLI may be off PATH); `<H>` = a pane's `term_…` handle; `pane.sh` = `ORCA=<ORCA> bash <SKILL_DIR>/scripts/pane.sh`; `merge.sh` = `bash <SKILL_DIR>/scripts/merge.sh`.

## 1. Standard commands

```bash
# Provider + account before any agent start (providers.md § 3)
pane.sh pick <gemini|claude> --root <ROOT> [--out <provider>[:<account>[:<minutes>]]]
#   `out: <provider> <account> <reason>` lines, then PROVIDER=agy|codex|muse ACCOUNT=<a> · PROVIDER=claude ACCOUNT=subagent · PROVIDER=none (exit 2)

# Hand over — ONE background command (Bash `run_in_background: true`, or in a JS REPL harness an un-awaited `$(cmd, ms > AGENT_TIMEOUT_MS)` whose `.then` logs `RESULT`)
# Never shorten the command or `pane.sh` timeout below `AGENT_TIMEOUT_MS`; never poll `.sent` or sleep; `--clear` per the SKILL.md clear rule
pane.sh send [--clear] <H> "Read <TEAM>/worker.md, then execute brief <TEAM>/briefs/T-03.md" <AGENT_TIMEOUT_MS> <TEAM>/reports/T-03.md
#   RESULT=idle (0) · blocked:<reason> (3) · timeout (4) · not-started (5) · provider:quota|capacity (6) · error (1), then PANE=<H> REPORT=fresh|none
#   RESULT=blocked:clear: not cleared, prompt NOT sent (§ 3) · REPORT=fresh: the output file was written after this hand-over and ends in a STATUS line

# Wait again for a hand-over already made, sending nothing — same background rule, same RESULT line
pane.sh wait <H> <AGENT_TIMEOUT_MS> <TEAM>/reports/T-03.md   # REPORT is judged against T-03.md.sent, written by the last `send` for that file
pane.sh wait <H> 60000                                       # only: is the pane idle (after a dialog)

# muse (headless, never a pane; `open` refuses it) — same background rule; events in <output-file>.muse.jsonl
pane.sh exec muse --account <a> --cwd <WT> --prompt-file <TEAM>/briefs/T-03.prompt [--model <m>] [<timeout-ms>] <TEAM>/reports/T-03.md
#   RESULT=idle (0) · timeout (4) · provider:quota (6, account already marked out → pick again) · error (1), then PANE=muse:<a> REPORT=fresh|none

# Results handled together — still ONE background command (same background rule); read the RESULT lines (`wait` exits 0)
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

**One agent per pane, for the pane's whole life.** Never quit an agent to start another in the same pane, and never type a slash command (`/exit`, `/clear`) via `orca terminal send … --enter`: Orca then stops seeing that pane's turns start, and every later `pane.sh send` answers `not-started` although the agent works. Another account or model, or an agent that exited → close the pane and `pane.sh open` a new one (SKILL.md § 0.3), then update `## Panes`. A fresh conversation → `pane.sh send --clear`.

## 2. Wait on events, never poll

`pane.sh send` and `pane.sh wait` (with an output file) wait once Orca reports the turn started. If Orca reports `idle` while `REPORT=none` and the screen still shows the agent working (e.g. a worker turn paused between steps or left a background process running), `pane.sh` keeps waiting up to `<timeout-ms>` rather than returning early. When it exits, read its `RESULT` and `REPORT`:
- `REPORT=fresh` → the output file is this turn's report (with `idle`, and with `timeout` when the pane merely failed to go idle): read it, then § 4 (dev / devops code tasks) or verify files exist (`ba` / `reviewer` / `tester`).
- `idle` + `REPORT=none` → the worker stopped without writing its report; an older output file is not the result. Read the screen, then plain `send` `"Status of <ID>? Write the file if you are done"`. A second `REPORT=none` in a row on one brief → ask the user.
- `not-started` → read the screen first before sending anything (the prompt may sit in the input box, or already be running). `not-started` again on the next hand-over → the pane lost its turn tracking (§ 1): close it and open a new one.
- `blocked:<reason>` → § 3 first, also beside `REPORT=fresh`.
- `error` → the pane or the app did not answer: § 3 (`RESULT=error`). Never a blind second `send`.
- `provider:quota|capacity` → providers.md § 3.
- `timeout` + `REPORT=none` → read `--screen`. Still working → background `pane.sh wait <H> <AGENT_TIMEOUT_MS> <output file>` (never a second `send`). Two timeouts in a row on one task → ask the user.

## 3. Incidents

- **Read `--screen` first on every dialog** (`--limit 60` for small panes) before sending any key.
- **Auto-answer allowed**: trusting `<ROOT>`, `<ROOT>/.howl`, `<ROOT>/.howl/.wt/<slug>-*` (agy / codex preselect "Yes" → bare Enter); deploying to and calling `envs.test` when devops / tester is on; routine permissions within brief scope (read, edit in scope or `<TEAM>`, tests / lint / build, `git status/diff/log/add/commit`, merges between integration/side branches, lockfile-frozen installs).
- **Ask the user (stop, leave state intact)**: dependency or lockfile changes; network beyond lockfile installs and `envs.test`; `git push`, `reset --hard`, `rebase`, force; `rm -rf` or mass deletion; files or workspace trust outside `<ROOT>`, `<ROOT>/.howl`, and `<ROOT>/.howl/.wt/<slug>-*`; deleting branches other than `branch -d` of merged side branches at cleanup; CI or infra; secrets, auth, prod; hook trust; CLI updates; anything uncertain.
- `blocked:agent_prompt_blocked`: answer per the lists above. If the prompt already sits in the input box, send one bare Enter, confirm on screen that the turn started, and background `pane.sh wait <H> <AGENT_TIMEOUT_MS> <output file>`.
- `blocked:clear`: if still working → wait (§ 2); if dialog → answer, then retry `send --clear`. Repeats or unsupported agent → close the pane and open a fresh one on the same model.
- `blocked:agent-trust-workspace` → `pane.sh open` auto-answers trust for `<ROOT>`, `<ROOT>/.howl`, and `<ROOT>/.howl/.wt/<slug>-*`; if a trust dialog still appears for one of those paths, auto-answer, then `pane.sh wait <H> 60000` and hand over on `RESULT=idle`; for a trust dialog outside those paths, ask the user.
- `blocked:agent-sign-in-prompt` at start: wait once more (often clears in seconds); real login → ask the user.
- `blocked:agent-update-prompt` (default "Update now"): send the menu number for "Skip" (not Enter), then re-read screen.
- `blocked:agent-hooks-review-prompt` or interactive prompts beyond "Press enter to continue" → ask the user.
- `RESULT=error` or a lost reply: `pane.sh find <Key>` (`lost` / stale handle: the `terminal_handle_stale` rule below), then read the screen: the prompt sits in the input box or the turn runs → `pane.sh wait <H> <AGENT_TIMEOUT_MS> <output file>`; nothing arrived → `send` again.
- `pane.sh open` "no handle" with orphaned anchor: ask the user to focus the tab, then `pane.sh find <anchor Key>`; once `live`, retry `open`.
- Resumed session (or watchdog prompt `[pm-watchdog]` in non-REPL sessions): read `board.md`, `team.env` (+ ledger / `plan.md`). For each task still `doing` / `IN_PROGRESS` whose background wait is gone → match its owner in `## Panes` and start `pane.sh wait <H> <AGENT_TIMEOUT_MS> <output file>` in the background (§ 1), never a second `send` (a `muse` task has no pane to wait on: run its `exec` again). Then continue.
- `terminal_handle_stale` or Orca restart: `orca status --json` (start with `orca open --json` if down), then `pane.sh find <Key>` per open pane: `live` → update handle and `pane.sh wait` (§ 1); `orphaned` running → keep, `pane.sh wait`, ask user to focus tab; `orphaned` idle / `lost` → open a new pane.
- Agent exited to shell: close the pane (§ 1: never restart inside it); `pane.sh pick` → pane provider: `pane.sh open` a new pane on the same working dir; `claude` → subagent. Hand over again: `"Read <TEAM>/worker.md and brief <file>, continue from the current working tree"`.
- Flag error on start → ensure `command <cli>` bypasses shell aliases.
- Tester `NEED_INPUT` for test credentials → ask user, write `<ROOT>/.howl/tester/.env` (`chmod 600`), add to `.gitignore`, resume. OTP / captcha / SSO → let user sign in manually in that Orca browser tab.
- Worker lacks named skill → plain `send` `"Read <the brief's file: path> and follow it"`; give user the install command (providers.md § 5).
- agy cannot read `<ROOT>/.howl` despite `--add-dir` → copy needed files into `<wt>/.howl/orca/<slug>/` (git-excluded) and point the brief there.

## 4. After DONE: verify & merge with `merge.sh`

Verifying and merging are mechanical, so a script does them, not an agent. For every `dev` / `devops` code task whose hand-over came back `REPORT=fresh` with `STATUS: DONE`, run ONE background command (same background rule as § 1); command output plus the final `STATUS:` and detail lines go to `--log`, the PM reads only the ≤12 stdout lines:

```bash
merge.sh --root <ROOT> --wt <WT> --branch <side branch> --integration <INTEGRATION> \
  --may-edit '<path or glob>' [--may-edit …] --verify '<the task's targeted Verify>' [--typecheck '<fast typecheck>'] \
  [--require '<regex>' …] --report <TEAM>/reports/<ID>.md --log <TEAM>/reports/<ID>.merge.log
```

- `--may-edit`: one per `May edit` entry. A directory (`src/a`) covers everything under it; in a glob `*` also crosses `/`. A lockfile or secret-like file (`.env*`, `*.pem`, `*.key`, `.npmrc`, an SSH key; in any letter case) passes only when a `--may-edit` names it exactly.
- `--require`: one per report line the ID asks for (templates.md § 1: `'^(- )?RED:'`, `'^(- )?GREEN:'`), plus `'skills:.*<core skill>'`.
- Order, stopping at the first failure: lock (one merge per repo at a time; a second call waits) → pin the worktree's commit → worktree clean and on `<side branch>`, `<ROOT>` on `<INTEGRATION>` with no tracked changes outside `.howl/` → every changed file (both ends of a rename) inside `--may-edit` → report ends in `STATUS: DONE`, has a `skills:` line and every `--require` line → `--verify` in `<WT>` → `merge --no-ff` of the pinned commit (conflict → aborted) → `--verify`, then `--typecheck`, on the merged `<INTEGRATION>` (red → the merge is undone).

Stdout: line 1 below (exit code), one line per check that ran (`<command> → exit <n>`), then `unasked decisions: <text | none>`. No `STATUS:` line: exit 1 / 64 → the call is wrong (a flag, a `--require` regex, a path that is no repo or worktree, or `--verify` exited 126/127 with its first word not found by `command -v` inside `<WT>`; message also appended to `--log`): fix the call or `--verify` command and re-run (not a worker `REJECTED`; 126/127 when the first word exists in `<WT>` is `REJECTED` as usual); killed or stopped (exit ≥ 128) → run it again with the same `--report`: `merge.sh` is safe to repeat. Its merge commit's subject ends in the report's name (`… (T-03)`), so a second run finds that task's merge, checks it again and does not repeat it.
- `STATUS: MERGED <short-sha>` (0) → mark the task `MERGED`, surface unasked decisions to the user, dispatch newly unblocked frontier tasks.
- `STATUS: REJECTED — <reason>` (3) or `STATUS: CONFLICT — <files>` (4): the task as delivered cannot merge, `<INTEGRATION>` is unchanged → task `CHANGES` (rounds: templates.md § 4); plain `send` a concise fix brief quoting line 1 to the same dev pane, with `Prepare: git merge <INTEGRATION>` on `CONFLICT` or a `post-merge` reason; on its `DONE` run `merge.sh` again.
- `STATUS: BLOCKED — <reason>` (5): `<ROOT>` cannot take the merge (wrong branch, tracked changes, lock held, merge failed) or could not give one back (`merge NOT undone`, `reset --merge failed`); the worker is not at fault and the task keeps its status. Put `<ROOT>` right when the cause is your own (e.g. `git -C <ROOT> checkout <INTEGRATION>`), otherwise ask the user; then run `merge.sh` again.

Also:
- Signs of ask-list actions (§ 3) → stop dispatching that worker and inform the user.
- **Full test suite + C1 ≥ 90% coverage gate** runs **ONCE** on `<INTEGRATION>` after all dev tasks (and integration review fixes) are merged, via `dev-review check`.
- **Non-code tasks (`ba`, `reviewer`, `tester`)**: no `merge.sh`; PM checks the output files exist, expected counts / `STATUS: DONE` match, and (for `ba`) no git commits or edits outside `.howl/ba/` were made (`git -C <ROOT> status --short`).
- **Parallel runs on a busy `<ROOT>`**: when `<ROOT>` is already on another run's branch, do NOT run `init.sh --branch` on `<ROOT>` (it switches `<ROOT>`'s branch). Create a dedicated integration worktree `<IT>` on `feat/<slug>` (`git -C <ROOT> worktree add -b feat/<slug> <ROOT>/.howl/.wt/<slug>-int <BASE>`), run `init.sh --slug <slug> --root <IT> --keep-branch` (or if pre-gate already placed `<TEAM>` under `<ROOT>`, pass `--root <IT>` to `merge.sh` and final `dev-review check`), branch worker worktrees from `feat/<slug>`, and keep `<IT>` at cleanup alongside `feat/<slug>`.

## 5. Closing panes and cleaning up

Close a pane as soon as its role has no work left (`ba` closes right after Gate 1 approval): steps 1–2 for that pane only. At run end (only after the final integration check is green), using literal values from `team.env` and `board.md`:

1. Check `git -C <wt> status --short` for every `<ROOT>/.howl/.wt/<slug>-*`, skipping the integration worktree `<ROOT>/.howl/.wt/<slug>-int`; skip and report any dirty worktree.
2. Close each pane marked `open` (`orca terminal close --terminal <H> --json`) and mark `closed`; mark `agent:<name>` rows closed; stop the watchdog background task if one was started.
3. Run `git worktree remove <wt>` for each clean worktree from step 1, skipping `<ROOT>/.howl/.wt/<slug>-int` (never `--force`; report any error verbatim).
4. Run `git -C <ROOT> branch -d <side branch>` for removed worktrees, skipping `<ROOT>/.howl/.wt/<slug>-int`'s branch (`<INTEGRATION>`) (never `-D`; keep and report unmerged branches).
5. Keep `<INTEGRATION>` (`feat/<slug>`, and `<ROOT>/.howl/.wt/<slug>-int` when used) and `<TEAM>`; merging into `<BASE>` and pushing belong to the user.
6. Record in `## Decisions` / ledger: `worktree: removed n / kept n (reason)`, side branches deleted / kept.
