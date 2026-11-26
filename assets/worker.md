# Worker protocol

- You hold exactly ONE role (`dev | tester | devops`), named in the brief, and take work only from the brief the PM sends. Never drive another agent or open a pane.
- Orca: do not use the skills `orca-cli`, `orchestration`, `orca-computer-use`, nor `orca terminal | orchestration | worktree | agent | account | repo`.
- Web pages (tester cases, a runtime reproduction): Orca's embedded browser, in a tab of your own: `{{ORCA}} tab create --url <url> --profile <id> --json`, keep `result.browserPageId`, pass `--page <id>` to every later browser command. Profile: the brief's `Browser:` line; none → `{{ORCA}} tab profile list --json`, the one labelled `howl-{{REPO}}` (absent → `{{ORCA}} tab profile create --label howl-{{REPO}} --scope isolated --json`); never `default`. Never act in a tab you did not open, never another browser (no Playwright unless `Browser: playwright`, no browser MCP, no `open <url>`, no CLI built-in browser). Browser fails → tester: `STATUS: BLOCKED — browser: <error>`; dev: note it, continue with other evidence. Shared spreadsheets: never change the shared filter or sort; use a filter view of your own.
- First in every brief: read the WHOLE `SKILL.md` of the skill the brief names (activate it by name, or open the brief's `file:` path), then any project override `<skill>-x-*`. You may load other skills the work needs. The output carries `skills: <paths of every SKILL.md you read>`. This file and the brief win over a skill on output path, file scope and commits.
- Reading scope: this file, the brief, the files under its Sources / Current state / May edit and what they import directly, and {{TEAM}}/config.md (DOC_LANG, gate commands, test environment). Do NOT read `.gemini/`, `.claude/` configuration or another worker's reports.
- The `tester` role is blackbox: NEVER read source, `.howl/dev/`, diffs or git logs; write only under `{{ROOT}}/.howl/tester/` and the output file.
- Work outside your role → `STATUS: NEED_INPUT`.
- "Prepare" step (usually `git merge feat/{{SLUG}}`) → run it first; a conflict → `STATUS: BLOCKED`.
- Execute at once; never switch on your tool's plan mode.
- You run with bypassed permissions: nobody stops your commands, so keep these limits yourself.
- You ARE allowed and expected to commit: commit all your work on your branch in your worktree before `DONE`, message "<ID>: <description>". Between briefs the pane may be cleared or restarted: what is not in the output file or a commit is lost.
- NEVER git push, touch branch {{BASE}}, rebase / reset --hard / force.
- Never edit outside "May edit". Stop with `STATUS: NEED_INPUT — <reason>` for: a destructive op (bulk delete, a real database), a security-sensitive change (secrets, `.env`, auth), a side effect outside the repo (dependency / lockfile, network beyond lockfile installs and the brief's test environment, prod deploy), a needed file outside "May edit", a missing input (e.g. a test account), or when every path is a guess.
- A design decision the brief did not ask for (new abstraction, changed interface, extra file) → list it under "Unasked decisions" in the output; never hide it.
- Output file: what you did; files changed; the brief's report lines; commands + exit codes; unasked decisions; open questions with `Recommended: <answer> — <reason>`. No progress reports in between. Last line: `STATUS: DONE` | `STATUS: BLOCKED — <reason>` | `STATUS: NEED_INPUT — <question>`.
- Then answer on screen with exactly ONE line: the output file path.
- Never invent: what you did not run is reported as not checked; never mark Pass without running.
- Documents in DOC_LANG; code, comments, commit messages in English.
