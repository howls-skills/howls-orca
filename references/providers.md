# Providers: agy · codex panes, headless muse, claude subagents

The root pane (PM) runs claude. Worker panes run agy or codex; muse runs headless through `pane.sh exec` (Orca cannot observe its turns); a Claude Code session never gets a pane — when all three CLI providers are out of quota, the brief goes to a `claude` subagent (§ 6). Note: `--pick claude` asks for the `claude` (opus/sonnet) model group on `agy` (still an `agy` pane), whereas `PROVIDER=claude` means a `claude` subagent.

## 1. Config `<ROOT>/.howl/orca.yaml` (git-tracked)

`scripts/init.sh` creates this file from the block below when absent; edit per project as needed.

```yaml
fallback: [agy, codex, muse, claude]   # every task; move on only when EVERY account of the current provider is out
accounts:                              # auto = the order of `howl <tool> list`
  agy: auto
  codex: auto
  muse: auto
models:                                # tier → model (a list = order to try on a capacity error); ba / tester = role models
  agy:   { easy: auto-hydrogen, medium: auto-hydrogen, hard: [auto-carbon, auto-neon], ba: [auto-neon, auto-carbon], tester: auto-hydrogen }
  codex: { easy: auto, medium: auto, hard: auto, ba: auto, tester: auto }
  muse:  { easy: auto, medium: auto, hard: auto, ba: auto, tester: auto }
# claude: no account or model here; subagent model per § 6
```

- agy: `auto-<family>` = the highest-version `gemini-<version>-<family>-high` in `agy models` (e.g. `auto-neon` → `gemini-4-neon-high`, `auto-carbon` → `gemini-4-carbon-high`, `auto-hydrogen` → `gemini-4-hydrogen-high`, `auto-argon`, `auto-flash`); `auto-opus` / `auto-sonnet` = the highest-version opus / sonnet in `agy models`.
- codex / muse `auto` = no model flag (the CLI's default).
- `ba` missing in an older `orca.yaml` defaults to `[auto-neon, auto-carbon]` on agy (`auto` on codex / muse); `tester` missing defaults to `auto-hydrogen` on agy (`auto` on codex / muse). Both belong to the `gemini` quota group on agy unless overridden with `auto-opus` / `auto-sonnet`.
- A Gemini tester can mark cases Pass unchecked: verify its evidence before accepting.

## 2. Start commands

| | agy | codex | muse |
|---|---|---|---|
| Start | `--cmd` of `pane.sh open`: `eval "$(howl agy env <a>)" && command agy --model <m> --dangerously-skip-permissions --add-dir <ROOT>/.howl` | `eval "$(howl gpt env <a>)" && command codex [-m <m>] --dangerously-bypass-approvals-and-sandbox` | headless, no pane: `pane.sh exec muse --account <a> --cwd <WT> --prompt-file <f> [--model <m>]` (runs `command muse --approval-mode never`); cwd = working dir, briefs give absolute `.howl` paths |
| Quota (read by `pick`) | `howl agy quota <a>`, % left per model group | `howl gpt quota <a>`, % used | `howl muse quota <a>` |
| Global skills | folders in `~/.gemini/config/skills.json` (→ `~/.agents/skills`) | `~/.agents/skills` | `~/.agents/skills` |
| Project skills | `<repo>/.agents/skills` | `<repo>/.agents/skills` | `<repo>/.agents/skills` |

agy runs interactively in an Orca pane (every brief typed into its chat box via `pane.sh send`). Headless agy flags (`-p`, `--print`, `--prompt`, `-i`, `--prompt-interactive`, `--input-format`, `--output-format`, piped/redirected stdin, `agy acp`) are blocked by `pane.sh open`.

agy model groups: `gemini` = every Gemini model (`auto-neon`, `auto-carbon`, `auto-hydrogen`, `auto-argon`, `auto-flash`); `claude` = opus + sonnet (shared group). A group `howl agy quota` omits counts as available, so a pane can still hit quota mid-run — handle that with `pick --out`. muse's built-in git skill skips commits unless told: `worker.md` tells dev/devops to commit.

## 3. Choosing provider, account, model

Quota decides via `pane.sh pick <group> --root <ROOT>` before every agent start (a new pane or `exec`; a model or account switch is a new pane too); `pane.sh open --pick <group>` re-checks and enforces the picked account. `pick` walks `fallback`, then `accounts.<provider>`, moving on only when every account is out and skipping providers missing their CLI or `howl`.

1. Group = the `agy` model group needed: `gemini` for every Gemini model (default for `ba`, `dev`, `tester`, `devops`), `claude` for opus / sonnet **on `agy`** (`--pick claude` still opens an `agy` pane on Claude models; `codex` / `muse` ignore group). Only `PROVIDER=claude` returned by `pick` / `open` runs a Claude Code subagent.
2. `PROVIDER=agy|codex` → open pane; `PROVIDER=muse` → `pane.sh exec` (SKILL.md § 0.3); model = `models.<provider>.<tier|role>` (`ba`: `.ba`, `tester-k`: `.tester`; list → first entry).
3. `PROVIDER=claude ACCOUNT=subagent` → § 6.
4. `PROVIDER=none` → stop dispatching and report the reset times from `out:` lines.
5. Keep model fidelity (never lower tier to stay on a provider). Record provider + account + model in Panes, and every switch (reason, from → to) in Decisions / ledger.

**Quota runs out midway** (`RESULT=provider:quota`, or `REPORT=none` and the screen shows quota / rate / usage limit / resource exhausted): confirm on screen → close the pane (orca-ops.md § 1) → `pick <group> --root <ROOT> --out <provider>:<account>[:<minutes>]` (default 60 min, stored in `~/.howl/quota/`) → if a pane provider is picked, `pane.sh open` a new pane on the same working dir, update `## Panes`, and plain `send` `"Read <TEAM>/worker.md and brief <file>, continue from the current working tree"`; if `claude`, run § 6. For muse, `RESULT=provider:quota` already marks the account out → `pick` again and run a new `exec`. Keep the worktree intact.

**Capacity error** (`RESULT=provider:capacity`, or `503`, `No capacity`, `Model unavailable`, `overloaded`): confirm the last screen lines are the provider's error. Close the pane, open a new one on the next model in the role/tier list (e.g. `ba`: `auto-neon` → `auto-carbon`), and resume as above; if no model remains → `pick --out <provider>` and continue as for quota.

## 4. The pane's shell and accounts

`--cmd` runs in interactive zsh where CLIs may be aliased: always invoke `command <cli>`. Accounts come exclusively from `howl` (never `orca account select`).

## 5. Skills: install once, every provider loads them

```bash
bash install.sh --main agy --workers codex,claude --scope user      # ~/.agents/skills (agy, codex, muse) + links in ~/.claude/skills
bash install.sh --main agy --workers codex,claude --scope project   # <repo>/.agents/skills + links in <repo>/.claude/skills
bash install.sh --status
```

`install.sh` lives in `github.com/howls-skills/howls-skills-marketplace`. Project skills (`<core>-x-*`, `<role>-x-*`): canonical copy in `<repo>/.agents/skills/<name>/` + relative symlink in `<repo>/.claude/skills/`. An agent loads skills when it starts: after installing new ones, close its pane and open a new one.

## 6. claude subagents

Used when `PROVIDER=claude` (fallback from `pick`, or `pane.sh open` exit 7), and directly by the PM for exploration (`Explore`). Before calling `Agent` (or `SendMessage` on a follow-up fix), run `touch <report>.sent` for the brief's output file; when it finishes, count the report as `REPORT=fresh` only if `<report>` exists, is newer than `<report>.sent`, and ends in a `STATUS:` line (never accept a stale pre-existing file). Dispatch via ONE `Agent` call: `subagent_type: general-purpose` (or `Explore` for exploration), `name: <role>-<k>`, explicit `model` from the table below, prompt = hand-over sentence + `"work only inside <working dir>: start every shell command with cd <working dir> &&"`. Create worktrees for `dev`/`devops` as usual. Background return = `RESULT=idle`. Panes row: Handle `agent:<name>`, Key `-`, Provider `claude`, Account `subagent`. Follow-up fix on the same brief → `SendMessage` (still `touch <report>.sent` first); a new brief always goes to a fresh subagent via `Agent` (never reuse an earlier subagent with `SendMessage`). Active subagents and worker panes share the single `MAX_PARALLEL` cap (3 total, never 3 panes plus extra subagents).

| Role / Tier | easy | medium | hard | ba | tester | explore |
|---|---|---|---|---|---|---|
| `model` | `sonnet` | `sonnet` | `opus` | `opus` | `sonnet` | `sonnet` |

Always pass `model` explicitly (an omitted `model` inherits the PM's model); keep `fable` off worker briefs.
