#!/usr/bin/env bash
# init.sh — Phase 0 setup for pm-orca (split into pre-gate and --branch so BA runs before Gate 1).
#   init.sh --slug <slug> [--root <ROOT>] [--branch | --keep-branch]
#     default (pre-gate): creates <TEAM>, .git/info/exclude, registers Orca repo, ensures orca.yaml,
#                         resolves agy auto-* aliases, writes skills.tsv, worker.md, team.env (no branch switch)
#     --branch          : switches to / creates feat/<slug> (or keeps it if already there), sets BRANCH_CREATED=true
#     --keep-branch     : keeps the current branch as the integration branch, sets BRANCH_CREATED=true
#   init.sh --self-check: runs isolated tests in a temp git repo with fake orca / agy
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
SKILL_DIR=$(cd "$HERE/.." && pwd)
ORCA=${ORCA:-$(command -v orca || echo /Applications/Orca.app/Contents/Resources/bin/orca)}
CORE="ba-srs ba-design ba-ui dev-codemap dev-implement dev-bugfix dev-review dev-docs tester-testcase tester-run tester-evidence tester-report devops-pipeline devops-deploy devops-release devops-monitor"

die() { echo "init.sh: $*" >&2; exit 1; }

run_init() {
  local slug="" root="" mode="pre-gate"
  while [ $# -gt 0 ]; do
    case "$1" in
      --slug) slug=${2:-}; shift 2 ;;
      --root) root=${2:-}; shift 2 ;;
      --branch) mode="branch"; shift ;;
      --keep-branch) mode="keep-branch"; shift ;;
      *) die "unknown flag: $1" ;;
    esac
  done
  [ -n "$slug" ] || die "--slug <slug> is required"
  case "$slug" in *[!a-z0-9-]*|'') die "invalid slug '$slug' (use kebab-case)" ;; esac

  root=${root:-$(git rev-parse --show-toplevel)}
  local repo base team cfg exclude rid branch_created int_branch
  repo=$(basename "$root")
  base=$(git -C "$root" branch --show-current)
  team="$root/.howl/orca/$slug"
  cfg="$root/.howl/orca.yaml"
  mkdir -p "$team"/{briefs,reports,reviews}

  # Preserve BASE if team.env already recorded it during pre-gate
  if [ -f "$team/team.env" ]; then
    local prev_base
    prev_base=$(sed -n "s/^BASE='\(.*\)'$/\1/p" "$team/team.env" | head -1 || true)
    [ -n "$prev_base" ] && base=$prev_base
  fi

  exclude="$(git -C "$root" rev-parse --path-format=absolute --git-common-dir)/info/exclude"
  mkdir -p "$(dirname "$exclude")"
  for p in .howl/orca/ .howl/.wt/; do
    grep -qxF "$p" "$exclude" 2>/dev/null || echo "$p" >> "$exclude"
  done

  "$ORCA" status --json | jq -e '.result.runtime.reachable' >/dev/null || "$ORCA" open --json >/dev/null
  rid=$("$ORCA" repo list --json | jq -r --arg p "$root" '.result.repos[]|select(.path==$p)|.id')
  [ -n "$rid" ] || rid=$("$ORCA" repo add --path "$root" --json | jq -r '.result.repo.id')
  "$ORCA" repo set --repo "id:$rid" --external-worktree-visibility show --json | jq -e '.ok' >/dev/null

  if [ ! -f "$cfg" ]; then
    awk '/^```yaml$/{f=1;next} /^```$/{if(f)exit} f' "$SKILL_DIR/references/providers.md" > "$cfg"
    echo "created $cfg (default)"
  fi
  cat "$cfg"
  grep -q 'muse' "$cfg" || echo "orca.yaml WARNING: no muse entry — add muse to fallback, accounts, models (providers.md § 1)"
  grep -q 'ba:' "$cfg" || echo "orca.yaml WARNING: no ba model key — defaulting agy ba to [auto-neon, auto-carbon] (providers.md § 1)"
  ! grep -qE '^  claude:' "$cfg" || echo "orca.yaml WARNING: accounts.claude / models.claude are ignored (providers.md § 6)"

  if command -v agy >/dev/null 2>&1; then
    local models alias fam resolved
    models=$(command agy models 2>/dev/null | awk '{print $1}' || true)
    for alias in $(grep -oE 'auto-[a-z]+' "$cfg" | sort -u); do
      fam=${alias#auto-}
      case "$fam" in
        opus|sonnet) resolved=$(echo "$models" | grep -i "$fam" | sort -V | tail -1 || true) ;;
        *) resolved=$(echo "$models" | grep -E "^gemini-[0-9][0-9.]*-$fam-high\$" | sort -V | tail -1 || true) ;;
      esac
      [ -n "$resolved" ] && echo "agy $alias=$resolved" || echo "orca.yaml WARNING: unresolved model alias: $alias"
    done
  fi

  local t
  for t in agy codex muse; do
    if command -v "$t" >/dev/null 2>&1 && command -v "${HOWL:-howl}" >/dev/null 2>&1; then
      echo "provider $t: ok"
    else
      echo "provider $t: CLI or howl missing"
    fi
  done

  local agy_g pj claude_p p dirs miss s f d
  agy_g=$(jq -r '.entries[]?.path' "$HOME/.gemini/config/skills.json" 2>/dev/null | sed "s|^~|$HOME|" || true)
  pj="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json"
  claude_p=$([ -f "$pj" ] && jq -r '.plugins|to_entries[]|select(.key|test("^howls-"))|.value[0].installPath+"/skills"' "$pj" || true)
  : > "$team/skills.tsv"
  for p in agy codex muse claude; do
    case "$p" in
      agy)    dirs="$root/.agents/skills $agy_g" ;;
      codex)  dirs="$root/.agents/skills $HOME/.agents/skills ${CODEX_HOME:-$HOME/.codex}/skills" ;;
      muse)   dirs="$root/.agents/skills $HOME/.agents/skills" ;;
      claude) dirs="$root/.claude/skills ${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills $claude_p" ;;
    esac
    miss=""
    for s in $CORE; do
      f=""
      for d in $dirs; do [ -f "$d/$s/SKILL.md" ] && { f="$d/$s/SKILL.md"; break; }; done
      if [ -n "$f" ]; then
        grep -q "^$s	" "$team/skills.tsv" || printf '%s\t%s\n' "$s" "$f" >> "$team/skills.tsv"
      else
        miss="$miss $s"
      fi
    done
    [ -n "$miss" ] && echo "skills $p: missing$miss" || echo "skills $p: complete"
  done

  branch_created="false"
  int_branch="feat/$slug"
  local cur_branch
  cur_branch=$(git -C "$root" branch --show-current)
  case "$mode" in
    pre-gate)
      [ "$cur_branch" = "feat/$slug" ] && branch_created="true"
      ;;
    branch)
      if [ "$cur_branch" = "feat/$slug" ]; then
        branch_created="true"
      elif git -C "$root" show-ref --verify --quiet "refs/heads/feat/$slug"; then
        git -C "$root" switch "feat/$slug"
        branch_created="true"
      else
        git -C "$root" switch -c "feat/$slug"
        branch_created="true"
      fi
      ;;
    keep-branch)
      int_branch="$cur_branch"
      branch_created="true"
      ;;
  esac

  sed -e "s|{{ROOT}}|$root|g" -e "s|{{TEAM}}|$team|g" -e "s|{{SLUG}}|$slug|g" \
      -e "s|{{BASE}}|$base|g" -e "s|{{ORCA}}|$ORCA|g" -e "s|{{REPO}}|$repo|g" \
      -e "s|{{INTEGRATION}}|$int_branch|g" \
      "$SKILL_DIR/assets/worker.md" > "$team/worker.md"

  printf "SLUG='%s'\nROOT='%s'\nREPO='%s'\nBASE='%s'\nINTEGRATION='%s'\nBRANCH_CREATED='%s'\nTEAM='%s'\nORCA='%s'\nRID='%s'\n" \
    "$slug" "$root" "$repo" "$base" "$int_branch" "$branch_created" "$team" "$ORCA" "$rid" > "$team/team.env"

  cat "$team/team.env"
  if grep -q '{{' "$team/worker.md"; then
    die "unreplaced placeholder in $team/worker.md"
  fi
  echo "worker.md OK"
}

self_check() {
  local tmp bin repo home out
  tmp=$(mktemp -d)
  trap "rm -rf '$tmp'" EXIT
  bin="$tmp/bin"; repo="$tmp/sample-repo"; home="$tmp/home"
  mkdir -p "$bin" "$repo" "$home/.agents/skills/ba-ui" "$home/.agents/skills/ba-srs" "$home/.gemini/config"
  printf '{"entries":[{"path":"%s/.agents/skills"}]}\n' "$home" > "$home/.gemini/config/skills.json"
  printf -- "---\nname: ba-ui\n---\n" > "$home/.agents/skills/ba-ui/SKILL.md"
  printf -- "---\nname: ba-srs\n---\n" > "$home/.agents/skills/ba-srs/SKILL.md"

  cat > "$bin/orca" <<'SH'
#!/usr/bin/env bash
case "$1 $2" in
  "status --json") echo '{"ok":true,"result":{"runtime":{"reachable":true}}}' ;;
  "repo list")     echo '{"ok":true,"result":{"repos":[]}}' ;;
  "repo add")      echo '{"ok":true,"result":{"repo":{"id":"repo_test"}}}' ;;
  "repo set")      echo '{"ok":true}' ;;
  *)               echo '{"ok":true}' ;;
esac
SH
  cat > "$bin/agy" <<'SH'
#!/usr/bin/env bash
if [ "${1:-}" = models ]; then
  printf '%s\n' "gemini-4-neon-high" "gemini-4-carbon-high" "gemini-4-hydrogen-high" "claude-opus-5-5-high"
fi
SH
  cat > "$bin/howl" <<'SH'
#!/usr/bin/env bash
exit 0
SH
  chmod +x "$bin/orca" "$bin/agy" "$bin/howl"

  git -C "$repo" init -q -b main
  git -C "$repo" config user.email "test@example.com"
  git -C "$repo" config user.name "Test"
  echo "hi" > "$repo/README.md"
  git -C "$repo" add README.md && git -C "$repo" commit -q -m "init"

  # 1. Pre-gate mode: creates TEAM, resolves auto-neon, records ba-ui, stays on main
  out=$(HOME="$home" PATH="$bin:$PATH" ORCA="$bin/orca" bash "$0" --slug test-feat --root "$repo")
  [ "$(git -C "$repo" branch --show-current)" = "main" ] || die "self-check: pre-gate changed branch"
  grep -q "BRANCH_CREATED='false'" "$repo/.howl/orca/test-feat/team.env" || die "self-check: expected BRANCH_CREATED=false"
  echo "$out" | grep -q "agy auto-neon=gemini-4-neon-high" || die "self-check: auto-neon not resolved"
  echo "$out" | grep -q "agy auto-carbon=gemini-4-carbon-high" || die "self-check: auto-carbon not resolved"
  echo "$out" | grep -q "agy auto-hydrogen=gemini-4-hydrogen-high" || die "self-check: auto-hydrogen not resolved"
  grep -q "^ba-ui	" "$repo/.howl/orca/test-feat/skills.tsv" || die "self-check: ba-ui missing from skills.tsv"
  ! grep -q '{{' "$repo/.howl/orca/test-feat/worker.md" || die "self-check: placeholder left in worker.md"

  # 2. Idempotent pre-gate rerun
  HOME="$home" PATH="$bin:$PATH" ORCA="$bin/orca" bash "$0" --slug test-feat --root "$repo" >/dev/null
  [ "$(grep -c '^\.howl/orca/$' "$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)/info/exclude")" -eq 1 ] || die "self-check: duplicate exclude"

  # 3. Post-gate --branch creates feat/test-feat and preserves BASE=main
  HOME="$home" PATH="$bin:$PATH" ORCA="$bin/orca" bash "$0" --slug test-feat --root "$repo" --branch >/dev/null
  [ "$(git -C "$repo" branch --show-current)" = "feat/test-feat" ] || die "self-check: --branch did not switch"
  grep -q "BASE='main'" "$repo/.howl/orca/test-feat/team.env" || die "self-check: BASE lost after --branch"
  grep -q "BRANCH_CREATED='true'" "$repo/.howl/orca/test-feat/team.env" || die "self-check: BRANCH_CREATED not true"

  # 4. --branch rerun when already on feat/test-feat is a no-op
  HOME="$home" PATH="$bin:$PATH" ORCA="$bin/orca" bash "$0" --slug test-feat --root "$repo" --branch >/dev/null

  echo "init.sh self-check: ok (4 checks)"
}

if [ "${1:-}" = "--self-check" ]; then
  self_check
else
  run_init "$@"
fi
