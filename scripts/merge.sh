#!/usr/bin/env bash
# merge.sh — verifies a dev worker's finished side branch and merges it into the integration branch (orca-ops.md § 4).
#   merge.sh --root <ROOT> --wt <WT> --branch <side branch> --integration <branch>
#            --may-edit '<path or glob>' [--may-edit '<path or glob>' ...]   (a directory = everything under it)
#            --verify '<cmd>' [--typecheck '<cmd>'] [--require '<ERE>' ...]
#            --report <file> --log <file>
#            → STATUS: MERGED <short-sha> (0) | REJECTED — <reason> (3: the task as delivered, back to its worker)
#              | CONFLICT — <files> (4) | BLOCKED — <reason> (5: <ROOT> cannot take or give back a merge) | die (1/64: bad call)
#              then one line per check or command that ran, then "unasked decisions:" (≤ 12 lines); command output → --log
#   merge.sh --self-check   runs every path above on throwaway repos
# Order, stop at the first failure: lock, pin both HEADs, clean worktree + root, every file within --may-edit,
# no lockfile or secret unless a --may-edit names it literally, report lines, --verify in the worktree, merge --no-ff,
# --verify then --typecheck on the merged tip (red → reset --merge to the pinned tip while HEAD is still that merge).
# One merge at a time per repo: lock dir <git common dir>/howl-merge.lock, waits up to ${MERGE_LOCK_WAIT:-600} s.
# Safe to run again with the same --report: the merge commit's subject ends in the report's name, "… (T-03)", so a merge
# of this task that an earlier run left on the integration branch (it stopped before checking it) is checked now, undone
# when red and still the tip, and never repeated. The same commit already in under another name = nothing to merge.
# Never: reset --hard, --force, push, clean, stash, rebase.
set -uo pipefail

ROOT="" WT="" BRANCH="" INTEG="" VERIFY="" TYPECHECK="" REPORT="" LOG="" MAY="" REQ="" DETAIL="" LOCK="" tmp=""

die() { echo "merge.sh: $*" >&2; exit 1; }
usage() { awk 'NR > 1 && !/^#/ { exit } NR > 1' "$0" >&2; exit 64; }
words() { head -n "$1" | paste -sd ' ' -; }   # first <n> lines of stdin on one line
note() { DETAIL="$DETAIL$*"$'\n'; }            # buffers a detail line: STATUS is decided last but printed first
finish() { # <exit code> <status> → prints STATUS, the detail lines and the report's unasked decisions; logs STATUS + detail; exits
  echo "STATUS: $2"; printf '%s' "$DETAIL"
  [ -r "$REPORT" ] && echo "unasked decisions: $(unasked)"
  [ -n "$LOG" ] && { echo "STATUS: $2"; printf '%s' "$DETAIL"; } >> "$LOG"
  exit "$1"
}
reject() { finish 3 "REJECTED — $*"; }   # the task is not mergeable as delivered: back to its worker
block() { finish 5 "BLOCKED — $*"; }     # <ROOT> cannot take a merge (or give one back): the PM's or the user's to put right
unasked() { # → the report's unasked decisions (≤ 5 lines, trimmed, joined with "; ") or none
  awk 'function trim(s) { sub(/^[[:space:]*-]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
    on && (/^#/ || /^STATUS:/) { exit }
    on && /^[[:space:]]*$/ { if (n) exit; next }
    on { if ((t = trim($0)) != "") { out = out (n++ ? "; " : "") t; if (n == 5) exit }; next }
    tolower($0) ~ /^#+[[:space:]]*unasked decisions/ { on = 1; next }
    tolower($0) ~ /^[-*[:space:]]*unasked decisions[[:space:]]*:/ { on = 1; t = $0; if (sub(/^[^:]*:/, "", t) && (t = trim(t)) != "") { out = t; exit }; next }
    END { if (out == "" || tolower(out) == "none") out = "none"; print out }' "$REPORT"
}
in_scope() { # <path> → 0 when some --may-edit glob matches it
  local g lit
  while IFS= read -r g; do
    lit=${g%/}; lit=${lit%/\*\*}; lit=${lit%/\*}
    case "$1" in "$lit"|"$lit"/*) return 0 ;; esac   # read literally (a name may hold [ ] or *): the path itself or anything under it
    # ponytail: then as a case pattern, itself or as a directory; * also crosses /, so no real globstar semantics
    case "$1" in $g|${g%/}/*) return 0 ;; esac
  done <<< "$MAY"
  return 1
}
sensitive() { # <path> → 0 for a lockfile or secret, by basename in any letter case
  # ponytail: the usual names, not a secret scanner; put one (gitleaks) in the task's Verify where it matters
  case "$(printf %s "${1##*/}" | tr '[:upper:]' '[:lower:]')" in
    package-lock.json|pnpm-lock.yaml|yarn.lock|bun.lock|bun.lockb|cargo.lock|poetry.lock|uv.lock|go.sum|gemfile.lock|composer.lock) return 0 ;;
    .env|.env.*|.npmrc|.netrc|.pypirc|*.pem|*.key|*.p12|*.pfx|id_rsa*|id_ed25519*|id_ecdsa*) return 0 ;;
  esac
  return 1
}
lock() { # mkdir is the lock; a lock whose pid is dead is taken over, a live one waited for
  local waited=0 pid
  # ponytail: two runs that see the same dead pid can both remove the lock; per-run pid files if that ever bites
  until mkdir "$LOCK" 2>/dev/null; do
    pid=$(cat "$LOCK/pid" 2>/dev/null)
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then rm -rf "$LOCK" && continue; fi
    [ "$waited" -lt "${MERGE_LOCK_WAIT:-600}" ] || block "merge lock held by pid ${pid:-unknown}"
    sleep 2; waited=$((waited + 2))
  done
  echo $$ > "$LOCK/pid"; trap 'rm -rf "$LOCK"' EXIT
}
first_word() { # <cmd> → first shell word of cmd, unquoted, without running it
  V=$1 awk 'BEGIN {
    s = ENVIRON["V"]; sub(/^[[:space:]]+/, "", s)
    for (i = 1; i <= length(s); i++) {
      c = substr(s, i, 1)
      if (q == "\047") { if (c == "\047") q = ""; else w = w c }
      else if (q == "\"") { if (c == "\"") q = ""; else if (c == "\\" && substr(s, i + 1, 1) ~ /["\\$`]/) w = w substr(s, ++i, 1); else w = w c }
      else if (c == "\047" || c == "\"") q = c
      else if (c == "\\" && i < length(s)) w = w substr(s, ++i, 1)
      else if (c ~ /[[:space:];|&()]/) break
      else w = w c
    }
    print w
  }'
}
run() { # <label> <dir> <cmd> → runs cmd in dir (output → LOG), notes "<label>: <cmd> → exit <n>", returns that exit
  local rc; echo "--- $1: $3" >> "$LOG"
  ( cd "$2" && bash -c "$3" ) >> "$LOG" 2>&1; rc=$?
  note "$1: $3 → exit $rc"; return "$rc"
}
post() { # <label> <cmd> → runs it on the merged tip; red → undo the merge while HEAD is still that merge, reject
  local rc; [ -n "$2" ] || return 0
  run "$1 (integration)" "$ROOT" "$2"; rc=$?
  [ "$rc" -eq 0 ] && return 0
  [ "$(git -C "$ROOT" rev-parse HEAD^1)" = "$PRE" ] || block "post-merge $1 exit $rc, merge NOT undone: HEAD is not this merge"
  git -C "$ROOT" reset --merge "$PRE" >> "$LOG" 2>&1 || block "post-merge $1 exit $rc, reset --merge failed (log $LOG)"
  reject "post-merge $1 exit $rc, merge undone"
}

merge() {
  local x v d files bad miss="" last re n=0 rc short own
  for x in root:ROOT wt:WT branch:BRANCH integration:INTEG may-edit:MAY verify:VERIFY report:REPORT log:LOG; do
    v=${x#*:}; [ -n "${!v}" ] || die "missing --${x%%:*}"
  done
  echo "=== $(date '+%F %T') pid $$: $BRANCH → $INTEG" >> "$LOG" || die "cannot write --log $LOG"
  d=$(cd "$ROOT" && cd "$(git rev-parse --git-common-dir)" && pwd) || die "not a git repo: $ROOT"
  LOCK="$d/howl-merge.lock"; lock
  SIDE=$(git -C "$WT" rev-parse HEAD) || die "not a git worktree: $WT"
  PRE=$(git -C "$ROOT" rev-parse HEAD) || die "no HEAD in $ROOT"
  x=${REPORT##*/}; MSG="Merge branch '$BRANCH' into $INTEG (${x%.*})"   # the report's name is the task's: a later run knows this merge by it
  x=$(git -C "$WT" symbolic-ref -q --short HEAD); [ "$x" = "$BRANCH" ] || reject "worktree on ${x:-detached HEAD}, expected $BRANCH"
  x=$(git -C "$ROOT" symbolic-ref -q --short HEAD); [ "$x" = "$INTEG" ] || block "root on ${x:-detached HEAD}, expected $INTEG"

  x=$(git -C "$WT" status --porcelain); [ -z "$x" ] || reject "worktree dirty: $(echo "$x" | cut -c4- | words 3)"
  [ -z "$(git -C "$ROOT" status --porcelain --untracked-files=no -- . ':(exclude).howl/')" ] || block "root has uncommitted tracked changes"
  short=$(git -C "$ROOT" rev-parse --short "$SIDE")
  if git -C "$ROOT" merge-base --is-ancestor "$SIDE" "$PRE"; then
    # already in = nothing new, unless what brought it in is this task's own merge (by its subject), left by an earlier run
    # that may have stopped before checking it: check it now, and undo it when it is red and still the tip
    own=$(git -C "$ROOT" log --first-parent --merges --format='%H %P %s' "$PRE" |
      while read -r h p1 p2 s; do [ "$p2" = "$SIDE" ] && [ "$s" = "$MSG" ] && echo "$h" && break; done)
    [ -n "$own" ] || reject "nothing to merge: $BRANCH has no commit that $INTEG lacks"
    [ "$own" = "$PRE" ] && PRE=$(git -C "$ROOT" rev-parse "$own^1")
    own=$(git -C "$ROOT" rev-parse --short "$own")
    note "merge: $short already in $INTEG as $own, checked again"
    post verify "$VERIFY"; post typecheck "$TYPECHECK"
    finish 0 "MERGED $own"
  fi
  files=$(git -C "$ROOT" -c core.quotePath=false diff --name-only --no-renames "$PRE...$SIDE")   # both ends of a rename
  [ -n "$files" ] || reject "nothing to merge: $BRANCH changes no file"
  bad=$(while IFS= read -r x; do in_scope "$x" || echo "$x"; done <<< "$files")
  [ -z "$bad" ] || reject "out of scope: $(echo "$bad" | words 5)"
  bad=$(while IFS= read -r x; do sensitive "$x" && ! grep -qxF -- "$x" <<< "$MAY" && echo "$x"; done <<< "$files")
  [ -z "$bad" ] || reject "lockfile or secret not explicitly allowed: $(echo "$bad" | head -1)"
  note "scope: $(echo "$files" | wc -l | tr -d ' ') files within May edit"

  [ -f "$REPORT" ] || reject "report: no file $REPORT"
  # same window as pane.sh fresh_status (the last three non-empty lines: a closing fence may follow); the last STATUS line decides
  last=$(grep -v '^[[:space:]]*$' "$REPORT" | tail -n 3 | grep '^STATUS:' | tail -1)
  case "$last" in "STATUS: DONE"*) ;; *) miss="STATUS: DONE at the end" ;; esac
  grep -qiE '^[^[:alnum:]]*skills:' "$REPORT" || miss="${miss:+$miss, }skills: line"   # behind a bullet, bold or code mark too
  while IFS= read -r re; do
    [ -n "$re" ] || continue
    n=$((n + 1)); grep -qE -- "$re" "$REPORT"; rc=$?
    [ "$rc" -lt 2 ] || die "bad --require regex: $re"
    [ "$rc" -eq 0 ] || miss="${miss:+$miss, }line matching $re"
  done <<< "$REQ"
  [ -z "$miss" ] || reject "report: missing $miss"
  note "report: STATUS DONE, skills line, $n required lines"

  run "verify (worktree)" "$WT" "$VERIFY"; rc=$?
  if [ "$rc" -ne 0 ]; then
    if { [ "$rc" -eq 126 ] || [ "$rc" -eq 127 ]; } && ! (cd "$WT" && command -v -- "$(first_word "$VERIFY")" >/dev/null 2>&1); then
      x="merge.sh: bad --verify: command not found/not executable (exit $rc, log $LOG)"
      echo "$x" >&2; { echo "$x"; printf '%s' "$DETAIL"; } >> "$LOG"; exit 64
    fi
    reject "verify failed in worktree: exit $rc (log $LOG)"
  fi

  echo "--- merge $short" >> "$LOG"
  git -C "$ROOT" merge --no-ff --no-edit -m "$MSG" "$SIDE" >> "$LOG" 2>&1; rc=$?
  note "merge: $short into $INTEG → exit $rc"
  if [ "$rc" -ne 0 ]; then
    bad=$(git -C "$ROOT" -c core.quotePath=false diff --name-only --diff-filter=U | words 1000)
    git -C "$ROOT" rev-parse -q --verify MERGE_HEAD >/dev/null && git -C "$ROOT" merge --abort >> "$LOG" 2>&1
    [ -n "$bad" ] && finish 4 "CONFLICT — $bad"
    block "merge failed (log $LOG)"
  fi
  post verify "$VERIFY"
  post typecheck "$TYPECHECK"
  finish 0 "MERGED $(git -C "$ROOT" rev-parse --short HEAD)"
}

self_check() {
  local me="$0" n=0 R T REP LG OUT RC first pre tip dead
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/merge check.XXXXXX") || die "mktemp failed"   # a space in every path on purpose
  trap 'rm -rf "$tmp"' EXIT
  : > "$tmp/gitconfig"   # no user/system git config (hooks, signing) in the throwaway repos
  export GIT_CONFIG_GLOBAL="$tmp/gitconfig" GIT_CONFIG_NOSYSTEM=1 MERGE_LOCK_WAIT=4
  put() { # <checkout> <path> <content> → commits the file there
    mkdir -p "$(dirname "$1/$2")" && echo "$3" > "$1/$2" && git -C "$1" add -A && git -C "$1" commit -qm "$2"
  }
  repo() { # <case> → fresh root R on integ (one base commit), worktree T on side, a passing report REP
    n=$((n + 1)); R="$tmp/$1/root"; T="$tmp/$1/wt"; REP="$tmp/$1/report.md"; LG="$tmp/$1/merge.log"
    { mkdir -p "$R" && git -C "$R" init -q && git -C "$R" checkout -q -b integ &&
      git -C "$R" config user.name check && git -C "$R" config user.email check@example.invalid &&
      put "$R" base.txt base && git -C "$R" worktree add -q -b side "$T" integ; } >/dev/null 2>&1 || die "self-check: cannot build repo $1"
    printf 'RED: fails first\n- skills: dev-implement/SKILL.md\n\nSTATUS: DONE\n' > "$REP"
  }
  go() { # <args...> → OUT, RC and first of this script run on the current case
    OUT=$("$BASH" "$me" --root "$R" --wt "$T" --branch side --integration integ --report "$REP" --log "$LG" "$@"); RC=$?
    first=$(echo "$OUT" | head -1)
  }
  fail() { echo "fail $1: got '$2', want '$3'"; exit 1; }
  want() { # <case> <exit> <first line prefix>
    [ "$RC" = "$2" ] || fail "$1" "exit $RC: $first" "exit $2"
    case "$first" in "$3"*) ;; *) fail "$1" "$first" "$3" ;; esac
  }
  is() { # <case> <what> <test args...> → fails the case when the test is false
    local c=$1 w=$2; shift 2; [ "$@" ] || fail "$c" "not $w" "$w"
  }
  head_is() { [ "$(git -C "$R" rev-parse HEAD)" = "$1" ]; }

  repo merged; put "$T" src/a.txt a
  go --may-edit 'src/*' --verify 'test -f src/a.txt' --require '^RED:'
  want merged 0 "STATUS: MERGED "
  is merged "a merge commit" -n "$(git -C "$R" rev-parse -q --verify 'HEAD^2')"
  is merged "src/a.txt in root" -f "$R/src/a.txt"
  is merged "lock removed" ! -e "$R/.git/howl-merge.lock"
  is merged "≤ 12 lines" "$(echo "$OUT" | wc -l)" -le 12

  repo scope; put "$T" other/b.txt b; pre=$(git -C "$R" rev-parse HEAD)
  go --may-edit 'src/*' --verify true
  want scope 3 "STATUS: REJECTED — out of scope"
  head_is "$pre" || fail scope "root HEAD moved" "root HEAD unchanged"
  go --may-edit other --verify true   # a directory, no glob: everything under it
  want scope-dir 0 "STATUS: MERGED "

  repo rename; mkdir "$T/src" && git -C "$T" mv base.txt src/base.txt && git -C "$T" commit -qm move
  go --may-edit 'src/*' --verify true   # the path a rename leaves behind is a change too
  want rename 3 "STATUS: REJECTED — out of scope: base.txt"

  repo dirty; put "$T" src/a.txt a; echo x > "$T/src/junk.txt"
  go --may-edit 'src/*' --verify true
  want dirty 3 "STATUS: REJECTED — worktree dirty"

  repo conflict; put "$T" base.txt side; put "$R" base.txt integ; pre=$(git -C "$R" rev-parse HEAD)
  go --may-edit '*' --verify true
  want conflict 4 "STATUS: CONFLICT — base.txt"
  head_is "$pre" || fail conflict "root HEAD moved" "root HEAD unchanged"
  is conflict "no MERGE_HEAD" ! -e "$R/.git/MERGE_HEAD"

  repo red; put "$T" src/a.txt a; pre=$(git -C "$R" rev-parse HEAD)
  go --may-edit 'src/*' --verify '[ "$(basename "$PWD")" = wt ]'
  want red 3 "STATUS: REJECTED — post-merge verify exit 1, merge undone"
  head_is "$pre" || fail red "root HEAD moved" "root HEAD at the pre-merge sha"

  repo rerun; put "$T" src/a.txt a   # safe to repeat: a merge already in is checked again, never merged twice or sent back
  go --may-edit 'src/*' --verify true; pre=$(git -C "$R" rev-parse HEAD)
  go --may-edit 'src/*' --verify true
  want rerun 0 "STATUS: MERGED "
  head_is "$pre" || fail rerun "a second merge commit" "root HEAD unchanged"
  case "$OUT" in *"already in integ"*) ;; *) fail rerun "$OUT" "merge: … already in integ" ;; esac

  repo killed; put "$T" src/a.txt a; pre=$(git -C "$R" rev-parse HEAD)   # an earlier run died after merging, before checking
  git -C "$R" merge -q --no-ff -m "Merge branch 'side' into integ (report)" side
  go --may-edit 'src/*' --verify '[ "$(basename "$PWD")" = wt ]'
  want killed 3 "STATUS: REJECTED — post-merge verify exit 1, merge undone"
  head_is "$pre" || fail killed "the red merge still on integ" "root HEAD at the pre-merge sha"

  repo empty   # the worker committed nothing
  go --may-edit 'src/*' --verify true
  want empty 3 "STATUS: REJECTED — nothing to merge"
  git -C "$T" commit -q --allow-empty -m nothing   # nor does a commit that changes no file
  go --may-edit 'src/*' --verify true
  want empty-commit 3 "STATUS: REJECTED — nothing to merge"

  repo names; put "$T" 'app/[id]/page.txt' p; put "$T" src/a.txt a   # a name with pattern characters, a ./ prefix
  go --may-edit 'app/[id]/**' --may-edit ./src --verify true
  want names 0 "STATUS: MERGED "

  repo secret-case; put "$T" src/Deploy.PEM k   # a secret is a secret in any letter case
  go --may-edit 'src/*' --verify true
  want secret-case 3 "STATUS: REJECTED — lockfile or secret not explicitly allowed: src/Deploy.PEM"
  go --may-edit 'src/*' --may-edit src/Deploy.PEM --verify true
  want secret-case-named 0 "STATUS: MERGED "
  put "$T" src/.npmrc t
  go --may-edit 'src/*' --verify true
  want secret-npmrc 3 "STATUS: REJECTED — lockfile or secret not explicitly allowed: src/.npmrc"

  repo other-task; put "$T" src/a.txt a   # the same commit, brought in under another task's name: nothing new, and that merge stays
  git -C "$R" merge -q --no-ff -m "Merge branch 'side' into integ (T-00)" side; pre=$(git -C "$R" rev-parse HEAD)
  go --may-edit 'src/*' --verify '[ "$(basename "$PWD")" = wt ]'
  want other-task 3 "STATUS: REJECTED — nothing to merge"
  head_is "$pre" || fail other-task "another task's merge undone" "root HEAD unchanged"
  go --may-edit 'src/*' --verify true
  want other-task-green 3 "STATUS: REJECTED — nothing to merge"

  repo rerun-deep; put "$T" src/a.txt a   # this task's merge with another commit on top: checked again, named, left alone when red
  go --may-edit 'src/*' --verify true; pre=$(git -C "$R" rev-parse --short HEAD); put "$R" later.txt l; tip=$(git -C "$R" rev-parse HEAD)
  go --may-edit 'src/*' --verify true
  want rerun-deep 0 "STATUS: MERGED $pre"
  go --may-edit 'src/*' --verify '[ "$(basename "$PWD")" = wt ]'
  want rerun-deep-red 5 "STATUS: BLOCKED — post-merge verify exit 1, merge NOT undone"
  head_is "$tip" || fail rerun-deep-red "root HEAD moved" "root HEAD unchanged"

  repo blocked; put "$T" src/a.txt a; git -C "$R" checkout -q -b elsewhere
  go --may-edit 'src/*' --verify true   # <ROOT> itself is not ready: nothing the worker can fix
  want blocked-branch 5 "STATUS: BLOCKED — root on elsewhere"
  git -C "$R" checkout -q integ; echo x >> "$R/base.txt"
  go --may-edit 'src/*' --verify true
  want blocked-dirty 5 "STATUS: BLOCKED — root has uncommitted"

  repo root-howl; put "$R" .howl/pm/run.md v1; echo v2 >> "$R/.howl/pm/run.md"; put "$T" src/a.txt a
  go --may-edit 'src/*' --verify true
  want root-howl 0 "STATUS: MERGED "

  repo log-status; put "$T" src/a.txt a
  go --may-edit 'src/*' --verify true
  want log-status 0 "STATUS: MERGED "
  is log-status "STATUS in log" -n "$(grep -xF -- "$first" "$LG")"
  is log-status "detail in log" -n "$(grep -xF -- "scope: 1 files within May edit" "$LG")"
  put "$T" src/b.txt b
  go --may-edit 'src/*' --verify false
  want log-status-reject 3 "STATUS: REJECTED — verify failed in worktree: exit 1"
  is log-status-reject "STATUS in log" -n "$(grep -xF -- "$first" "$LG")"
  is log-status-reject "detail in log" -n "$(grep -xF -- "verify (worktree): false → exit 1" "$LG")"

  repo bad-verify; put "$T" src/a.txt a; pre=$(git -C "$R" rev-parse HEAD)
  go --may-edit 'src/*' --verify no_such_merge_verify_cmd_xyz 2>"$tmp/err"
  want bad-verify-127 64 ""
  case "$(cat "$tmp/err")" in *"bad --verify: command not found/not executable"*) ;; *) fail bad-verify-127 "$(cat "$tmp/err")" "bad --verify: command not found/not executable" ;; esac
  is bad-verify-127 "bad --verify in log" -n "$(grep -F -- "bad --verify: command not found/not executable (exit 127" "$LG")"
  : > "$LG"
  printf '#!/bin/sh\nexit 0\n' > "$tmp/noexec.sh" && chmod 644 "$tmp/noexec.sh"
  go --may-edit 'src/*' --verify "\"$tmp/noexec.sh\"" 2>"$tmp/err"
  want bad-verify-126 64 ""
  case "$(cat "$tmp/err")" in *"bad --verify: command not found/not executable"*) ;; *) fail bad-verify-126 "$(cat "$tmp/err")" "bad --verify: command not found/not executable" ;; esac
  is bad-verify-126 "bad --verify in log" -n "$(grep -F -- "bad --verify: command not found/not executable (exit 126" "$LG")"
  printf '#!/bin/sh\nno_such_merge_dep_xyz\n' > "$T/src/run.sh" && chmod 755 "$T/src/run.sh"
  git -C "$T" add src/run.sh && git -C "$T" commit -qm run.sh
  : > "$LG"
  go --may-edit 'src/*' --verify './src/run.sh --flag'
  want verify-inner-127 3 "STATUS: REJECTED — verify failed in worktree: exit 127"
  is verify-inner-127 "STATUS in log" -n "$(grep -xF -- "$first" "$LG")"
  : > "$LG"
  go --may-edit 'src/*' --verify "sh -c '\"$tmp/noexec.sh\"'"
  want verify-inner-126 3 "STATUS: REJECTED — verify failed in worktree: exit 126"
  is verify-inner-126 "STATUS in log" -n "$(grep -xF -- "$first" "$LG")"
  head_is "$pre" || fail bad-verify "root HEAD moved" "root HEAD unchanged"

  repo moved; put "$T" src/a.txt a   # the check commits on the merged tip, then fails: that merge is no longer ours to undo
  go --may-edit 'src/*' --verify '[ "$(basename "$PWD")" = wt ] || { git commit -q --allow-empty -m moved; false; }'
  want moved 5 "STATUS: BLOCKED — post-merge verify exit 1, merge NOT undone"
  is moved "the later commit kept" "$(git -C "$R" log -1 --format=%s)" = moved

  repo report; put "$T" src/a.txt a; printf 'RED: fails first\nskills: x\n' > "$REP"
  go --may-edit 'src/*' --verify true
  want report 3 "STATUS: REJECTED — report:"
  go --may-edit 'src/*' --verify true --require 'skills:.*[' 2>/dev/null   # the PM's own bad regex is a bad call, not the worker's report
  want report-badregex 1 ""
  printf 'skills: x\nSTATUS: DONE\nSTATUS: BLOCKED — later\n' > "$REP"   # the last STATUS line is the verdict
  go --may-edit 'src/*' --verify true
  want report-blocked 3 "STATUS: REJECTED — report:"
  printf -- '- **skills:** x\n```\nSTATUS: DONE\n```\n\n' > "$REP"   # bold key, STATUS inside a closing fence
  go --may-edit 'src/*' --verify true
  want report-fenced 0 "STATUS: MERGED "

  repo lockfile; put "$T" package-lock.json '{}'
  go --may-edit '*' --verify true
  want lockfile 3 "STATUS: REJECTED — lockfile or secret"
  go --may-edit 'package-lock.json' --verify true
  want lockfile-named 0 "STATUS: MERGED "

  repo stale-lock; put "$T" src/a.txt a
  sh -c 'exit 0' & dead=$!; wait "$dead"
  mkdir "$R/.git/howl-merge.lock" && echo "$dead" > "$R/.git/howl-merge.lock/pid"
  go --may-edit 'src/*' --verify true
  want stale-lock 0 "STATUS: MERGED "

  repo unasked; put "$T" src/a.txt a
  printf 'RED: x\nskills: y\nUnasked decisions: added a helper\n\nSTATUS: DONE\n' > "$REP"
  go --may-edit 'src/*' --verify true
  want unasked 0 "STATUS: MERGED "
  case "$OUT" in *"unasked decisions: added a helper"*) ;; *) fail unasked "$OUT" "unasked decisions: added a helper" ;; esac
  printf '## Unasked decisions\n- kept the old flag\n- renamed x\n\nSTATUS: DONE\n' > "$REP"; REPORT=$REP
  is unasked "list form joined" "$(unasked)" = "kept the old flag; renamed x"
  printf '## Unasked decisions\n\n- kept the old flag\n\n## Open questions\n- none\n' > "$REP"
  is unasked "blank line after the heading" "$(unasked)" = "kept the old flag"
  printf -- 'RED: x\n- skills: y\n\n## Files changed\n- foo — noted worker unasked decisions under Rulings\n\n## Commands + exit codes\n- test exit 0\n\n## Unasked decisions\n- first choice\n- second choice\n- third choice\n\n## Open questions\n- None.\n\nSTATUS: DONE\n' > "$REP"
  is unasked "prose mention ignored before heading" "$(unasked)" = "first choice; second choice; third choice"
  printf -- '- Unasked decisions:\n  - bullet one\n  - bullet two\n\nSTATUS: DONE\n' > "$REP"
  is unasked "key line with bullets below" "$(unasked)" = "bullet one; bullet two"
  printf -- 'Unasked decisions were avoided here.\n\nSTATUS: DONE\n' > "$REP"
  is unasked "prose without colon ignored" "$(unasked)" = "none"

  echo "self-check: ok ($n cases)"
}

[ "${1:-}" = --self-check ] && { self_check; exit; }
[ $# -gt 0 ] || usage
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT=${2-} ;; --wt) WT=${2-} ;; --branch) BRANCH=${2-} ;; --integration) INTEG=${2-} ;;
    --may-edit) x=${2-}; MAY="$MAY${x#./}"$'\n' ;; --require) REQ="$REQ${2-}"$'\n' ;;
    --verify) VERIFY=${2-} ;; --typecheck) TYPECHECK=${2-} ;; --report) REPORT=${2-} ;; --log) LOG=${2-} ;;
    *) usage ;;
  esac
  [ $# -ge 2 ] || die "$1 needs a value"
  shift 2
done
merge
