#!/usr/bin/env bash
# cleanup.sh — run-end cleanup of a pm-orca team (references/orca-ops.md § 5, steps 1–4 and the step 6 line).
#   cleanup.sh --slug <slug> [--root <ROOT>] [--apply]
#     default : read-only plan — every pane, worktree and side branch with what would happen to it
#     --apply : closes each `open` pane of <TEAM>/board.md (orca terminal close) and marks it `closed`;
#               `git worktree remove` each clean <ROOT>/.howl/.wt/<slug>-dev-<n> / <slug>-devops (never --force);
#               `git branch -d` its branch (never -D); keeps <slug>-int, <INTEGRATION> and <TEAM>
#   cleanup.sh --self-check
# Run it only after the final integration check is green. Last line, for the ledger / ## Decisions:
#   cleanup <slug>: panes closed n/m · worktree: removed n / kept n (<why>) · branches: deleted n / kept n
# Exit 0 · 1 a close / remove / branch -d failed (message verbatim above) · 2 bad arguments or no <TEAM>/team.env.
set -euo pipefail

die() { echo "cleanup.sh: $*" >&2; exit 2; }

run() {
  local slug="" root="" apply=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --slug) slug=${2:-}; shift 2 ;;
      --root) root=${2:-}; shift 2 ;;
      --apply) apply=1; shift ;;
      *) die "unknown flag: $1" ;;
    esac
  done
  case "$slug" in ''|*[!a-z0-9-]*) die "usage: cleanup.sh --slug <kebab-slug> [--root <ROOT>] [--apply]" ;; esac
  root=${root:-$(git rev-parse --show-toplevel)}
  local team="$root/.howl/orca/$slug" ORCA_BIN INTEGRATION=""
  [ -f "$team/team.env" ] || die "no $team/team.env"
  INTEGRATION=$(sed -n "s/^INTEGRATION='\(.*\)'$/\1/p" "$team/team.env" | head -1)
  ORCA_BIN=${ORCA:-$(sed -n "s/^ORCA='\(.*\)'$/\1/p" "$team/team.env" | head -1)}
  local failed=0 p_all=0 p_closed=0 removed=0 kept=0 why="" b_del=0 b_kept=0 h st
  say() { [ "$apply" = 1 ] && echo "$1" || echo "would: $1"; }

  # step 2: panes still open in board.md (column 1 Handle, last column State)
  if [ -f "$team/board.md" ]; then
    for h in $(awk -F'|' '/^## Panes/ {f = 1; next} /^## / {f = 0}
        f && /^\|/ { h = $2; s = $(NF - 1); gsub(/ /, "", h); gsub(/ /, "", s); if (s == "open") print h }' "$team/board.md"); do
      p_all=$((p_all + 1))
      if [ "$apply" = 0 ]; then say "close pane $h"; continue; fi
      if "$ORCA_BIN" terminal close --terminal "$h" --json >/dev/null 2>"$team/.close.err"; then
        awk -v h="$h" -F'|' 'BEGIN {OFS = "|"} /^\|/ { x = $2; gsub(/ /, "", x); if (x == h) sub(/\| *open *\| *$/, "| closed |") } {print}' \
          "$team/board.md" > "$team/board.md.tmp" && mv "$team/board.md.tmp" "$team/board.md"
        p_closed=$((p_closed + 1)); echo "closed pane $h"
      else
        failed=1; echo "pane $h: close failed: $(cat "$team/.close.err")"
      fi
      rm -f "$team/.close.err"
    done
  fi

  # steps 1, 3, 4: worktrees of this run's workers; -int and unknown suffixes are never touched
  local wt name br out
  for wt in "$root/.howl/.wt/$slug"-*; do
    [ -d "$wt" ] || continue
    name=${wt##*/}; name=${name#"$slug"-}
    case "$name" in
      int) echo "keep $wt (integration worktree)"; continue ;;
      dev-[0-9]|dev-[0-9][0-9]|devops) ;;
      *) continue ;;  # another slug sharing the prefix, or not a worker worktree
    esac
    if ! br=$(git -C "$wt" branch --show-current 2>/dev/null); then
      kept=$((kept + 1)); why="$why, $name not a worktree"; echo "keep $wt (not a git worktree)"; continue
    fi
    if [ -n "$(git -C "$wt" status --short)" ]; then
      kept=$((kept + 1)); why="$why, $name dirty"; echo "keep $wt (dirty)"; continue
    fi
    say "git worktree remove $wt"
    if [ "$apply" = 1 ]; then
      if ! out=$(git -C "$root" worktree remove "$wt" 2>&1); then
        failed=1; kept=$((kept + 1)); why="$why, $name remove failed"; echo "$out"; continue
      fi
    fi
    removed=$((removed + 1))
    [ -n "$br" ] && [ "$br" != "$INTEGRATION" ] || continue
    say "git branch -d $br"
    if [ "$apply" = 1 ]; then
      if out=$(git -C "$root" branch -d "$br" 2>&1); then b_del=$((b_del + 1)); else b_kept=$((b_kept + 1)); echo "keep branch $br: $out"; fi
    else
      git -C "$root" merge-base --is-ancestor "$br" "${INTEGRATION:-HEAD}" 2>/dev/null && b_del=$((b_del + 1)) || { b_kept=$((b_kept + 1)); echo "keep branch $br (not merged into ${INTEGRATION:-HEAD})"; }
    fi
  done
  why=${why#, }
  echo "$([ "$apply" = 1 ] || echo "dry-run ")cleanup $slug: panes closed $([ "$apply" = 1 ] && echo $p_closed || echo $p_all)/$p_all · worktree: removed $removed / kept $kept${why:+ ($why)} · branches: deleted $b_del / kept $b_kept"
  [ "$failed" = 0 ] || exit 1
}

self_check() {
  local d R out
  d=$(mktemp -d); trap "rm -rf '$d'" EXIT
  R="$d/repo"
  git init -q -b main "$R" && git -C "$R" config user.email t@t && git -C "$R" config user.name t
  echo a > "$R/a" && git -C "$R" add a && git -C "$R" commit -q -m init && git -C "$R" switch -q -c feat/s
  mkdir -p "$R/.howl/orca/s"
  printf "INTEGRATION='feat/s'\nORCA='%s/orca'\n" "$d" > "$R/.howl/orca/s/team.env"
  printf '#!/usr/bin/env bash\n[ "$4" = term_bad ] && { echo "no such terminal" >&2; exit 1; }\necho "$*" >> %s/orca.calls\n' "$d" > "$d/orca"; chmod +x "$d/orca"
  cat > "$R/.howl/orca/s/board.md" <<'MD'
# Board — s
## Panes
| Handle | Key | Label | Role | Provider | Model | Account | State |
|--------|-----|-------|------|----------|-------|---------|-------|
| term_a | t:1 | dev-1 - agy m - x | dev-1 | agy | m | x | open |
| term_b | t:2 | ba - agy m - x | ba | agy | m | x | closed |
MD
  git -C "$R" worktree add -q -b feat/s-dev-1 "$R/.howl/.wt/s-dev-1" feat/s
  git -C "$R" worktree add -q -b feat/s-dev-2 "$R/.howl/.wt/s-dev-2" feat/s
  git -C "$R" worktree add -q -b feat/s-devops "$R/.howl/.wt/s-devops" feat/s
  git -C "$R" worktree add -q -b feat/s-x-dev-1 "$R/.howl/.wt/s-x-dev-1" feat/s
  git -C "$R" worktree add -q "$R/.howl/.wt/s-int" -b feat/s-int feat/s
  echo dirty > "$R/.howl/.wt/s-dev-2/new"
  echo c > "$R/.howl/.wt/s-devops/c" && git -C "$R/.howl/.wt/s-devops" add c && git -C "$R/.howl/.wt/s-devops" commit -q -m unmerged
  out=$(run --slug s --root "$R")
  echo "$out" | tail -1 | grep -qx 'dry-run cleanup s: panes closed 1/1 · worktree: removed 2 / kept 1 (dev-2 dirty) · branches: deleted 1 / kept 1' || { echo "fail dry-run: $out"; exit 1; }
  [ -d "$R/.howl/.wt/s-dev-1" ] && [ ! -e "$d/orca.calls" ] || { echo "fail: dry-run changed something"; exit 1; }
  out=$(run --slug s --root "$R" --apply)
  echo "$out" | tail -1 | grep -qx 'cleanup s: panes closed 1/1 · worktree: removed 2 / kept 1 (dev-2 dirty) · branches: deleted 1 / kept 1' || { echo "fail apply: $out"; exit 1; }
  [ ! -e "$R/.howl/.wt/s-dev-1" ] && [ ! -e "$R/.howl/.wt/s-devops" ] && [ -d "$R/.howl/.wt/s-dev-2" ] && [ -d "$R/.howl/.wt/s-int" ] && [ -d "$R/.howl/.wt/s-x-dev-1" ] || { echo "fail worktrees: $out"; exit 1; }
  git -C "$R" show-ref -q --verify refs/heads/feat/s-dev-1 && { echo "fail: merged branch kept"; exit 1; }
  git -C "$R" show-ref -q --verify refs/heads/feat/s-devops || { echo "fail: unmerged branch deleted"; exit 1; }
  grep -q '^terminal close --terminal term_a --json$' "$d/orca.calls" && grep -q '| term_a .*| closed |$' "$R/.howl/orca/s/board.md" || { echo "fail panes: $(cat "$d/orca.calls")"; exit 1; }
  sed -i.b 's/| closed |$/| open |/' "$R/.howl/orca/s/board.md"; sed -i.b 's/term_a/term_bad/' "$R/.howl/orca/s/board.md"
  out=$(run --slug s --root "$R" --apply) && { echo "fail: close error ignored"; exit 1; }
  echo "$out" | grep -q '^pane term_bad: close failed: no such terminal' || { echo "fail close err: $out"; exit 1; }
  ( run --slug nope --root "$R" ) 2>/dev/null && { echo "fail: missing team accepted"; exit 1; }
  echo "self-check: ok (dry-run, panes open only, clean removed, dirty/int/other slug kept, branch -d merged only, close error)"
}

case "${1:-}" in
  --self-check) self_check ;;
  ''|-h|--help) sed -n '2,12p' "$0"; exit 2 ;;
  *) run "$@" ;;
esac
