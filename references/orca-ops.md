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

Quit an agent to the shell: `orca terminal send --terminal <H> --text "/exit" --enter --json` (or repeated `--interrupt`), then read `--screen` until the shell prompt shows. Never type `/clear` via `orca terminal send … --enter` (Orca treats slash commands sent as prompts as non-starting turns); always use `pane.sh send --clear`.

## 2. Wait on events, never poll

`pane.sh send` waits only once Orca reports the turn started. Record each background command in `## Background` of `board.md`. When it exits:
- `idle` → read the output file, then § 4 (for dev/devops code tasks) or verify files exist (for `ba` / `reviewer` / `tester`).
- `not-started` → read the screen first before sending anything.
- `blocked:<reason>` → § 3.
- `provider:quota|capacity` → providers.md § 3.
- `timeout` → read `--screen`. Still working → background `orca terminal wait --terminal <H> --for tui-idle --timeout-ms <AGENT_TIMEOUT_MS> --json` (no new `send`). Two timeouts in a row on one task → ask the user.
- Idle without a fresh `STATUS:` line → read the screen, then plain `send` `"Status of <ID>? Write the file if you are done"`.

## 3. Incidents

- **Read `--screen` first on every dialog** (`--limit 60` for small panes) before sending any key.
- **Auto-answer allowed**: trusting `<ROOT>`, `<ROOT>/.howl`, `<ROOT>/.howl/.wt/<slug>-*` (agy / codex preselect "Yes" → bare Enter); deploying to and calling `envs.test` when devops / tester is on; routine permissions within brief scope (read, edit in scope or `<TEAM>`, tests / lint / build, `git status/diff/log/add/commit`, merges between integration/side branches, lockfile-frozen installs).
- **Ask the user (stop, leave state intact)**: dependency or lockfile changes; network beyond lockfile installs and `envs.test`; `git push`, `reset --hard`, `rebase`, force; `rm -rf` or mass deletion; files outside the project and worktrees; deleting branches other than `branch -d` of merged side branches at cleanup; CI or infra; secrets, auth, prod; hook trust; CLI updates; anything uncertain.
- `blocked:agent_prompt_blocked`: answer per the lists above. If the prompt already sits in the input box, send one bare Enter, confirm turn start, and background `orca terminal wait … --for tui-idle`.
- `blocked:clear`: if still working → wait (§ 2); if dialog → answer, then retry `send --clear`. Repeats or unsupported agent → close the pane and open a fresh one on the same model.
- `blocked:agent-trust-workspace` → auto-answer, then `orca terminal wait … --for tui-idle --timeout-ms 60000`.
- `blocked:agent-sign-in-prompt` at start: wait once more (often clears in seconds); real login → ask the user.
- `blocked:agent-update-prompt` (default "Update now"): send the menu number for "Skip" (not Enter), then re-read screen.
- `blocked:agent-hooks-review-prompt` or interactive prompts beyond "Press enter to continue" → ask the user.
- `send` error or lost reply: repeat with `--retry-request <requestId>`; no id → read the screen.
- `pane.sh open` "no handle" with orphaned anchor: ask the user to focus the tab, then `pane.sh find <anchor Key>`; once `live`, retry `open`.
- Watchdog prompt (`[pm-watchdog]`): read `board.md`, `team.env` (+ ledger / `plan.md`), check `## Background` rows, continue.
- `terminal_handle_stale` or Orca restart: `orca status --json` (start with `orca open --json` if down), then `pane.sh find <Key>` per open pane: `live` → update handle and rerun wait; `orphaned` running → keep, rerun wait, ask user to focus tab; `orphaned` idle / `lost` → open a new pane.
- Agent exited to shell: `pane.sh pick` → pane provider: restart in same pane, relabel, wait for idle; `claude` → close pane and use subagent. Resend `worker.md` + brief.
- Flag error on start → ensure `command <cli>` bypasses shell aliases.
- Tester `NEED_INPUT` for test credentials → ask user, write `<ROOT>/.howl/tester/.env` (`chmod 600`), add to `.gitignore`, resume. OTP / captcha / SSO → let user sign in manually in that Orca browser tab.
- Worker lacks named skill → plain `send` `"Read <the brief's file: path> and follow it"`; give user the install command (providers.md § 5).
- agy cannot read `<ROOT>/.howl` despite `--add-dir` → copy needed files into `<wt>/.howl/orca/<slug>/` (git-excluded) and point the brief there.

## 4. After DONE: verify & merge via `sonnet` merger subagent

Keep verification logs and git diffs out of the PM's context window. For every completed `dev` / `devops` code task, dispatch ONE Claude `Agent` subagent (`subagent_type: general-purpose`, `model: sonnet`, `name: merger-<ID>`). Serialize mergers (at most one active merger on `<ROOT>` at a time; worker panes continue coding in parallel worktrees).

Give the `merger` subagent: `<ROOT>`, `<WT>`, `<side branch>`, `<INTEGRATION>` branch, `May edit` paths, the task's targeted `Verify` command (plus fast `typecheck` if applicable), and `<TEAM>/reports/<ID>.md`. The `merger` executes in order:
1. Check `git -C <WT> status --short` is clean; `git -C <WT> diff --stat <INTEGRATION>...HEAD` stays strictly within `May edit` with no unapproved dependency / lockfile edits or secrets.
2. Check `<TEAM>/reports/<ID>.md` contains the mandatory report lines and a `skills:` line naming the core skill's `SKILL.md`, and extract any `Unasked decisions`.
3. Re-run the task's **targeted `Verify` command** inside `<WT>` (never the whole repo test suite on every slice); confirm exit code matches the report.
4. Merge in `<ROOT>`: `git -C <ROOT> merge --no-ff <side branch>` into `<INTEGRATION>`. On conflict → `git -C <ROOT> merge --abort` and return `CONFLICT: <files>`.
5. Run the targeted test + `typecheck` on `<INTEGRATION>` to verify the merged tip is green. On failure → `git -C <ROOT> reset --merge HEAD~1` (only if merge commit was just created locally) or report `RED` so PM sends a fix brief.
6. Return **≤12 lines** verbatim to PM:
   - `STATUS: MERGED <short-sha>` | `STATUS: REJECTED — <reason>` | `STATUS: CONFLICT — <files>`
   - Commands + exit codes (targeted verify, merge, post-merge check)
   - `skills:` verified · `unasked decisions:` list (or `none`)

**PM actions on merger return:**
- `MERGED` → mark task `MERGED`/`done`, surface any unasked decisions to the user, and immediately dispatch newly unblocked frontier tasks.
- `REJECTED` (out of scope, missing report lines, failed verify) or `CONFLICT` → plain `send` a concise fix brief to the same dev pane (on conflict, instruct `git merge <INTEGRATION>` first).
- Signs of ask-list actions (§ 3) → stop dispatching that worker and inform the user.
- **Full test suite + C1 ≥ 90% coverage gate** runs **ONCE** on `<INTEGRATION>` after all dev tasks (and integration review fixes) are merged, via `dev-review check`.
- **Non-code tasks (`ba`, `reviewer`, `tester`)**: PM checks the output files exist, expected counts / `STATUS: DONE` match, and (for `ba`) no git commits or edits outside `.howl/ba/` were made (`git -C <ROOT> status --short`).

## 5. Closing panes and cleaning up

Close a pane as soon as its role has no work left (`ba` closes right after Gate 1 approval): steps 1–2 for that pane only. At run end (only after the final integration check is green), using literal values from `team.env` and `board.md`:

1. Check `git -C <wt> status --short` for every `<ROOT>/.howl/.wt/<slug>-*`; skip and report any dirty worktree.
2. Close each pane marked `open` (`orca terminal close --terminal <H> --json`) and mark `closed`; mark `agent:<name>` rows closed; stop the watchdog background task.
3. Run `git worktree remove <wt>` for each clean worktree (never `--force`; report any error verbatim).
4. Run `git -C <ROOT> branch -d <side branch>` for removed worktrees (never `-D`; keep and report unmerged branches).
5. Keep `<INTEGRATION>` (`feat/<slug>`) and `<TEAM>`; merging into `<BASE>` and pushing belong to the user.
6. Record in `## Decisions` / ledger: `worktree: removed n / kept n (reason)`, side branches deleted / kept.
