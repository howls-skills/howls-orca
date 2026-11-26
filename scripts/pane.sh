#!/usr/bin/env bash
# pane.sh — the one place in pm-orca that knows the JSON shapes of the Orca CLI.
#   pane.sh open   --mode in-orca|new-tab|split [--anchor <handle>] [--direction vertical|horizontal]
#                  --root <ROOT> --slug <slug> --cwd <dir> --cmd '<agent start command>' --title '<pane label>'
#                  --pick gemini|claude   (agent pane: runs `pick` first; --cmd must start the picked `howl agy|gpt env <account>)`)
#                  [--no-wait]   (a pane that runs no agent, e.g. `app - local`; needs no --pick)
#                  → PANE=<handle> KEY=<tabId>:<leafId> READY=idle|blocked:<reason>|timeout|unknown PROVIDER=<p> ACCOUNT=<a>
#                  | PANE=none PROVIDER=claude ACCOUNT=subagent (7: no pane, do it as a claude subagent) | die (1)
#   pane.sh pick   gemini|claude [--root <ROOT>] [--out <provider>[:<account>[:<minutes>]]]...
#                  → `out: <provider> <account> <reason>` lines, then PROVIDER=agy|codex ACCOUNT=<a> (0)
#                    | PROVIDER=claude ACCOUNT=subagent (0) | PROVIDER=none (2); --out marks an account (or all) out
#   pane.sh send   [--clear] <handle> '<prompt>' [timeout-ms] [output-file]      (run it as ONE background command)
#                  --clear: first put the pane's agent on a fresh conversation (agy: /clear; an agent without one keeps its context)
#                  → RESULT=idle (0) | blocked:<reason> (3; blocked:clear = not cleared, the prompt was NOT sent) | timeout (4)
#                    | not-started (5) | error (1)
#                    | provider:quota|capacity (6; only with output-file: no fresh STATUS line + provider error on screen)
#                    followed by PANE=<handle>, so several sends can share one background command
#   pane.sh watchdog <PM pane key> [interval-s]          (background, PM inside Orca; key = $ORCA_PANE_KEY) re-prompts a PM turn
#                                                        that died on an API error; exits after six lookups in a row without the pane
#   pane.sh find   <tabId>:<leafId>                      → HANDLE=<handle> STATE=live|orphaned (0) | STATE=lost (2)
#                                                        (an unmounted tab is switched to, i.e. brought on screen, before it counts as orphaned)
#   pane.sh anchor <tabId> [<handle to skip> ...]        → shallowest pane of the tab's layout tree (2 = unknown)
#   pane.sh --self-check                                 runs the filters and parsers on tests/fixtures/*
# The script does the waiting; the PM calls it once and never polls.
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ORCA=${ORCA:-$(command -v orca || echo /Applications/Orca.app/Contents/Resources/bin/orca)}
QDIR=${HOWL_QUOTA_DIR:-$HOME/.howl/quota}   # out markers <provider>-<account|ALL>-<gemini|claude|all>, content = expiry epoch

# --- jq filters (the only place the JSON shapes live) -------------------------------------------------------------
F_HANDLE='.result.split.handle // .result.terminal.handle // ([.result? | .. | .handle? // empty][0]) // empty'
F_LEAF='[.. | .leafId? // empty][0] // empty'
F_ERR='.error.code // empty'
F_STARTED='[.. | .stages? // empty] | flatten | index("turn_started") != null'
F_SENT='.ok == true and .result.send.accepted == true'   # a raw write (no --enter) reached the pane
F_WAIT='if (.result.wait.satisfied // .result.satisfied) == true then "idle"
        elif ((.result.wait.blockedReason // .result.blockedReason) // "") != "" then "blocked:" + (.result.wait.blockedReason // .result.blockedReason)
        elif (.error.code // "") == "timeout" then "timeout" else "error" end'
F_ROW='.result.terminals[] | select(.handle == $h)'
# a pane whose tab is not mounted in the UI is listed under a pty: id and keeps its key in recordedPaneKey
F_KEYROW='.result.terminals[] | select((.tabId == $t and .leafId == $l) or .recordedPaneKey == $k)'
F_STATE='if .connected == true and .orphaned != true then "live" else "orphaned" end'
F_COUNT='.result.terminals | length'
F_SCREEN='(.result.terminal.tail // []) | map(select(length > 0)) | .[-15:] | join("\n")'
# --- provider failure texts on a worker's screen (the only place they live) ----------------------------------------
P_CAPACITY='\(code 503\)|No capacity available|Model unavailable|overloaded_error|API Error: (503|529)'   # case-sensitive
P_QUOTA='quota|rate limit|usage limit|resource[ _]exhausted'                                                # any case
P_API='^[^[:alnum:]]*API Error'       # the line Claude Code prints when a turn dies; not a sentence that mentions one
W_MARK='[pm-watchdog]'                # opens every watchdog prompt, so a frame shows whether an error is newer than it
# --- keys that put a worker's agent on a fresh conversation, by agent identity (the only place they live) -----------
# Written raw to the PTY, never as a prompt (--enter): a slash command sent as a prompt starts no turn, and from then on
# Orca no longer sees the turns of that pane start (every later `send` would answer not-started).
K_CLEAR_AGY=$'\x15/clear\r'           # ctrl+u empties the input box, /clear opens a new conversation
# --- account quota texts of `howl agy quota` / `howl gpt quota` (the only place they live) -----------------------------------
Q_ERR='^  lỗi:'                       # an account that cannot be used
Q_GROUP='^  [^ ]'                     # howl agy: a model group header; its window lines are indented 4 (a group not printed = unused)
Q_PCT='^[0-9]+%$'                     # the percent field of a window line: howl agy = share LEFT, howl gpt = share USED
# ponytail: depth = nesting of non-terminal objects in the layout tree, good enough to pick the largest pane;
# use real pane geometry if Orca ever exposes sizes.
F_ANCHOR='def leaves(d): if type == "object" then (if .type == "terminal" then {handle, d} else (.[]? | leaves(d + 1)) end)
                         elif type == "array" then (.[] | leaves(d)) else empty end;
          [.result.visualLayouts[] | .. | objects | select(.tabId? == $t and has("panes")) | .panes | leaves(0)]
          | map(select(.handle as $h | $skip | index($h) | not)) | sort_by(.d) | .[0].handle // empty'

die() { echo "pane.sh: $*" >&2; exit 1; }
jqr() { jq -r "$@" 2>/dev/null || true; }
screen() { "$ORCA" terminal read --terminal "$1" --screen --json 2>/dev/null | jqr "$F_SCREEN"; }
provider_error() { # stdin: screen text → capacity | quota | nothing ("Approaching usage limit" banners do not count)
  local s; s=$(grep -vi 'approaching' || true)
  if echo "$s" | grep -qE "$P_CAPACITY"; then echo capacity; elif echo "$s" | grep -qiE "$P_QUOTA"; then echo quota; fi
}
api_dead() { # stdin: screen text → 0 when an API error line near the bottom is newer than the last watchdog prompt
  awk -v pat="$P_API" -v mark="$W_MARK" '{ n++; if ($0 ~ pat) e = n; if (index($0, mark)) r = n }
                                         END { exit !(e > r && n - e <= 8) }'
}
quota_out() { # quota_out agy <Gemini|Claude> | quota_out codex; stdin: quota text → prints why the account is out (0) | nothing (1)
  awk -v kind="$1" -v grp="${2:-}" -v err="$Q_ERR" -v ghdr="$Q_GROUP" -v pct="$Q_PCT" '
    function why(s,   i, r) { for (i = 1; i <= NF; i++) if ($i ~ pct) break
                              r = (s == "" ? $1 : s " " $1); for (; i <= NF; i++) r = r " " $i; return r }
    $0 ~ err { sub(/^ +/, ""); print; out = 1; exit }
    kind == "agy" && $0 ~ ghdr { g = $0; sub(/^ +/, "", g); ing = index(g, grp) > 0; next }
    kind == "agy" && ing && /^    / { for (i = 1; i <= NF; i++) if ($i ~ pct && $i + 0 == 0) { print why(g); out = 1; exit } }
    kind == "codex" && /^  [^ ]/ { for (i = 1; i <= NF; i++) if ($i ~ pct && $i + 0 >= 100) { print why(""); out = 1; exit } }
    END { exit !out }'
}
yaml_list() { # <ROOT> <key> [<block>] → items of the one-line list `key: [a, b]` (top level, or under `<block>:`) of .howl/orca.yaml
  [ -n "$1" ] && [ -f "$1/.howl/orca.yaml" ] || return 0
  awk -v k="$2" -v b="${3:-$2}" '/^[^ #]/ { blk = $1 }
    blk == b ":" && $0 ~ "^ *" k ": *\\[" { sub(/^[^[]*\[/, ""); sub(/\].*/, ""); gsub(/,/, " "); print; exit }' "$1/.howl/orca.yaml"
}
marked() { # <marker> → prints "marked out until HH:MM" (0) while it is valid; an expired one is deleted (1)
  local f="$QDIR/$1" t; [ -f "$f" ] || return 1
  t=$(cat "$f")
  if [ "${t:-0}" -gt "$(date +%s)" ] 2>/dev/null; then
    echo "marked out until $(date -r "$t" +%H:%M 2>/dev/null || date -d "@$t" +%H:%M)"; return 0
  fi
  rm -f "$f"; return 1
}
mark_out() { # <provider>[:<account>[:<minutes>]] <gemini|claude> → writes the marker (no account = every account)
  local p a m g; IFS=: read -r p a m <<< "$1"
  case "$p" in agy) g=$2 ;; codex) g=all ;; *) die "pick: --out agy|codex[:<account>[:<minutes>]]" ;; esac
  case "${m:=60}" in *[!0-9]*) die "pick: --out minutes must be a number, got '$m'" ;; esac
  mkdir -p "$QDIR" && echo $(( $(date +%s) + m * 60 )) > "$QDIR/$p-${a:-ALL}-$g"
}
account_out() { # <provider> <howl provider> <account> <marker group> <Gemini|Claude> → prints why the account is out (0) | nothing (1)
  local q rc
  { marked "$1-$3-$4" || marked "$1-ALL-$4"; } && return 0
  q=$("${HOWL:-howl}" "$2" quota "$3" 2>&1); rc=$?
  echo "$q" | quota_out "$1" "$5" && return 0
  [ "$rc" -eq 0 ] || { echo "quota tool failed (exit $rc): $(echo "$q" | tail -1 | sed 's/^ *//')"; return 0; }
  return 1
}
pick_quota() { # see the header: the provider + account with quota for the work's agy model group
  local grp=${1:-} pat root="" outs="" s p g hp accts a why
  case "$grp" in gemini) pat=Gemini ;; claude) pat=Claude ;;
    *) die "pick: pick gemini|claude [--root <ROOT>] [--out <provider>[:<account>[:<minutes>]]]..." ;; esac
  shift
  while [ $# -gt 0 ]; do
    case "$1" in --root) root=$2 ;; --out) outs="$outs $2" ;; *) die "pick: unknown flag $1" ;; esac
    shift 2
  done
  for s in $outs; do mark_out "$s" "$grp"; done
  for p in $(yaml_list "$root" fallback | grep . || echo agy codex claude); do
    case "$p" in
      claude) echo "PROVIDER=claude ACCOUNT=subagent"; return 0 ;;
      agy) hp=agy g=$grp ;;
      codex) hp=gpt g=all ;;
      *) echo "out: $p ALL unknown provider"; continue ;;
    esac
    command -v "${HOWL:-howl}" >/dev/null && command -v "$p" >/dev/null || { echo "out: $p ALL CLI or account tool missing"; continue; }
    accts=$(yaml_list "$root" "$p" accounts)
    [ -n "$accts" ] || accts=$("${HOWL:-howl}" "$hp" list 2>/dev/null | awk '{ print ($1 == "*" ? $2 : $1) }')
    [ -n "$accts" ] || { echo "out: $p ALL no accounts"; continue; }
    for a in $accts; do
      if why=$(account_out "$p" "$hp" "$a" "$g" "$pat"); then echo "out: $p $a $why"
      else echo "PROVIDER=$p ACCOUNT=$a"; return 0; fi
    done
  done
  echo "PROVIDER=none"; return 2
}
keyrow() { # <tabId>:<leafId> → the pane's row of `terminal list`
  "$ORCA" terminal list --json 2>/dev/null | jq -c --arg t "${1%%:*}" --arg l "${1#*:}" --arg k "$1" "$F_KEYROW" 2>/dev/null | head -1
}

open_pane() {
  local mode="" anchor="" dir="horizontal" root="" slug="" cwd="" cmd="" title="" nowait="" out h leaf key ready i src n0=""
  local want="" picked rc pv="" acct="" need
  while [ $# -gt 0 ]; do
    case "$1" in
      --no-wait) nowait=1; shift; continue ;;
      --mode) mode=$2 ;; --anchor) anchor=$2 ;; --direction) dir=$2 ;; --root) root=$2 ;; --slug) slug=$2 ;;
      --cwd) cwd=$2 ;; --cmd) cmd=$2 ;; --title) title=$2 ;; --pick) want=$2 ;; *) die "open: unknown flag $1" ;;
    esac
    shift 2
  done
  [ -n "$cwd" ] && [ -n "$cmd" ] && [ -n "$title" ] || die "open: --cwd, --cmd and --title are required"
  if [ -z "$nowait" ]; then   # an agent pane runs only the provider + account that quota picks
    [ -n "$want" ] || die "open: an agent pane needs --pick gemini|claude (quota picks provider + account)"
    picked=$(pick_quota "$want" ${root:+--root "$root"}); rc=$?
    [ "$rc" -eq 1 ] && exit 1
    echo "$picked" | grep '^out:' >&2
    pv=$(echo "$picked" | sed -n 's/^PROVIDER=\([^ ]*\).*/\1/p'); acct=$(echo "$picked" | sed -n 's/^PROVIDER=.* ACCOUNT=//p')
    case "$pv" in
      claude) echo "PANE=none PROVIDER=claude ACCOUNT=subagent"; exit 7 ;;
      agy) need="howl agy env $acct)" ;;
      codex) need="howl gpt env $acct)" ;;
      *) die "open: no provider has quota for $want (out lines above)" ;;
    esac
    case "$cmd" in *"$need"*) ;; *) die "open: quota picked $pv $acct; --cmd starts another one (it must contain '$need')" ;; esac
  fi
  cmd="cd $(printf '%q' "$cwd") && $cmd"
  case "$mode" in
    in-orca)  # the PM's tab becomes the run's tab; first team pane goes to the right of the PM
      [ -n "${ORCA_TERMINAL_HANDLE:-}" ] || die "open: --mode in-orca needs ORCA_TERMINAL_HANDLE (PM is not inside Orca)"
      [ -n "$slug" ] && "$ORCA" terminal rename --terminal "$ORCA_TERMINAL_HANDLE" --title "$slug" --json >/dev/null 2>&1
      set -- terminal split --terminal "$ORCA_TERMINAL_HANDLE" --direction vertical --command "$cmd" ;;
    new-tab)  # PM outside Orca: the run's tab is created by its first team pane
      [ -n "$root" ] && [ -n "$slug" ] || die "open: --mode new-tab needs --root and --slug"
      set -- terminal create --worktree "path:$root" --title "$slug" --command "$cmd" ;;
    split)
      [ -n "$anchor" ] || die "open: --mode split needs --anchor"
      set -- terminal split --terminal "$anchor" --direction "$dir" --command "$cmd" ;;
    *) die "open: --mode in-orca|new-tab|split" ;;
  esac
  [ "$mode" = new-tab ] || n0=$("$ORCA" terminal list --json 2>/dev/null | jqr "$F_COUNT")
  out=$("$ORCA" "$@" --json 2>&1); h=$(echo "$out" | jqr "$F_HANDLE")
  if [ -z "$h" ] && [ "$mode" != new-tab ]; then   # a split timeout may still have opened the pane
    leaf=$(echo "$out" | jqr "$F_LEAF")
    [ -n "$leaf" ] && { out=$("$ORCA" "$@" --retry-split "$leaf" --json 2>&1); h=$(echo "$out" | jqr "$F_HANDLE"); }
  fi
  if [ -z "$h" ] && [ "$mode" != new-tab ]; then   # the tab is not mounted in the UI (opened by CLI without focus): mount it, retry once
    src=${anchor:-$ORCA_TERMINAL_HANDLE}
    # only when the failed attempt created no pane (same terminal count): a second split would leave a duplicate
    if [ "$("$ORCA" terminal list --json 2>/dev/null | jqr --arg h "$src" "$F_ROW | $F_STATE")" = orphaned ] &&
       [ "$("$ORCA" terminal list --json 2>/dev/null | jqr "$F_COUNT")" = "$n0" ]; then
      "$ORCA" terminal switch --terminal "$src" --json >/dev/null 2>&1; sleep 2
      out=$("$ORCA" "$@" ${leaf:+--retry-split "$leaf"} --json 2>&1); h=$(echo "$out" | jqr "$F_HANDLE")
    fi
  fi
  [ -n "$h" ] || { echo "$out" >&2; die "open: no handle; read the tab with 'orca terminal list --json' before opening another pane"; }

  if [ -n "$nowait" ]; then ready=skipped; else
    for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do   # ≤ 30 s: wait for the agent CLI to replace the shell
      [ -n "$("$ORCA" terminal list --json 2>/dev/null | jqr --arg h "$h" "$F_ROW | .agentIdentity // empty")" ] && break
      sleep 2
    done
    ready=$("$ORCA" terminal wait --terminal "$h" --for tui-idle --timeout-ms 90000 --json 2>&1 | jqr "$F_WAIT")
  fi
  "$ORCA" terminal set-pane-title --terminal "$h" --title "$title" --json >/dev/null 2>&1
  key=$("$ORCA" terminal list --json 2>/dev/null | jqr --arg h "$h" "$F_ROW | \"\(.tabId):\(.leafId)\"")
  echo "PANE=$h KEY=${key:-unknown} READY=${ready:-unknown}${pv:+ PROVIDER=$pv ACCOUNT=$acct}"
}

clear_pane() { # <handle> → 0: the agent is on a fresh conversation, or has no clear keys (context kept, said on stderr) | 1: not confirmed
  local h=$1 who keys out
  who=$("$ORCA" terminal list --json 2>/dev/null | jqr --arg h "$h" "$F_ROW | .agentIdentity // empty")
  case "$who" in
    antigravity) keys=$K_CLEAR_AGY ;;
    *) echo "pane.sh: send --clear: no clear command known for agent '${who:-none}', context kept" >&2; return 0 ;;
  esac
  # never clear under a working agent or an open dialog: that would throw away the turn in progress
  [ "$("$ORCA" terminal wait --terminal "$h" --for tui-idle --timeout-ms 1000 --json 2>&1 | jqr "$F_WAIT")" = idle ] || return 1
  out=$("$ORCA" terminal send --terminal "$h" --text "$keys" --json 2>&1)
  [ "$(echo "$out" | jqr "$F_SENT")" = true ] || { echo "$out" >&2; return 1; }
  [ "$("$ORCA" terminal wait --terminal "$h" --for tui-idle --timeout-ms 15000 --json 2>&1 | jqr "$F_WAIT")" = idle ]
}

send_prompt() {
  local clear=""; [ "${1:-}" = --clear ] && { clear=1; shift; }
  local h=${1:?handle} prompt=${2:?prompt} timeout=${3:-1200000} file=${4:-} out res mark pe
  if [ -n "$clear" ] && ! clear_pane "$h"; then echo "RESULT=blocked:clear PANE=$h"; return 3; fi
  mark=$(mktemp)   # a STATUS line only counts when the output file was written after this hand-over
  trap "rm -f '$mark'" EXIT   # also when the PM stops a stuck wait
  out=$("$ORCA" terminal send --terminal "$h" --text "$prompt" --enter --wait-submit 10 --json 2>&1)
  if [ "$(echo "$out" | jqr "$F_ERR")" = agent_prompt_blocked ]; then echo "RESULT=blocked:agent_prompt_blocked PANE=$h"; return 3; fi
  if [ "$(echo "$out" | jqr "$F_STARTED")" != true ]; then echo "$out" >&2; echo "RESULT=not-started PANE=$h"; return 5; fi
  res=$("$ORCA" terminal wait --terminal "$h" --for tui-idle --timeout-ms "$timeout" --json 2>&1 | jqr "$F_WAIT")
  if [ -n "$file" ] && { [ "$res" = idle ] || [ "$res" = timeout ]; } &&
     ! { [ -n "$(find "$file" -newer "$mark" 2>/dev/null)" ] && tail -n 3 "$file" | grep -q '^STATUS:'; }; then
    pe=$(screen "$h" | provider_error)
    [ "$res" = timeout ] && [ "$pe" = quota ] && pe=""   # a turn still running only fails on capacity; a quota error ends the turn
    [ -n "$pe" ] && res="provider:$pe"
  fi
  echo "RESULT=${res:-error} PANE=$h"
  case "$res" in idle) return 0 ;; blocked:*) return 3 ;; timeout) return 4 ;; provider:*) return 6 ;; *) return 1 ;; esac
}

watchdog() {
  local key=${1:?PM pane key (ORCA_PANE_KEY)} every=${2:-300} prev="" cur h miss=0
  local msg="$W_MARK The last turn ended on an API error. Resume the run: read the ledger and the board again, continue at next:."
  while [ "$miss" -lt 6 ]; do   # the app may quit and restart, and the handle may change: follow the key
    sleep "$every"
    h=$(keyrow "$key" | jqr .handle)
    if [ -z "$h" ]; then miss=$((miss + 1)); continue; fi
    miss=0; cur=$(screen "$h")
    # two identical frames in a row = nothing is running (a retry countdown changes the frame)
    if [ -n "$cur" ] && [ "$cur" = "$prev" ] && echo "$cur" | api_dead; then
      "$ORCA" terminal send --terminal "$h" --text "$msg" --enter --json >/dev/null 2>&1
      echo "watchdog: resumed at $(date +%H:%M)"; prev=""
    else prev=$cur; fi
  done
  echo "watchdog: pane $key not found in six lookups"
}

find_pane() {
  local key=${1:?tabId:leafId} row h st
  row=$(keyrow "$key"); [ -n "$row" ] || { echo "STATE=lost"; exit 2; }
  h=$(echo "$row" | jqr .handle); st=$(echo "$row" | jqr "$F_STATE")
  if [ "$st" = orphaned ]; then   # maybe only unmounted (tab opened by CLI without focus): mount it, look again
    "$ORCA" terminal switch --terminal "$h" --json >/dev/null 2>&1; sleep 2
    row=$(keyrow "$key"); [ -n "$row" ] && { h=$(echo "$row" | jqr .handle); st=$(echo "$row" | jqr "$F_STATE"); }
  fi
  echo "HANDLE=$h STATE=$st"
}

anchor_pane() {
  local tab=${1:?tabId} skip h; shift
  skip=$(printf '%s\n' "$@" | jq -R . | jq -sc 'map(select(. != ""))')
  h=$("$ORCA" terminal list --include-visual-layouts --json 2>/dev/null | jqr --arg t "$tab" --argjson skip "$skip" "$F_ANCHOR")
  [ -n "$h" ] || exit 2
  echo "ANCHOR=$h"
}

self_check() {
  local fx="$HERE/../tests/fixtures" n=0
  t() { # t <name> <file> <expected> <jq args...>
    local name=$1 file=$2 want=$3 got; shift 3
    [ -f "$fx/$file" ] || { echo "skip $name (no $file)"; return; }
    got=$(jq -r "$@" "$fx/$file" 2>&1) || true
    [ "$got" = "$want" ] || { echo "fail $name: got '$got', want '$want'"; exit 1; }
    n=$((n + 1))
  }
  t split-handle   split.json         term_split   "$F_HANDLE"
  t create-handle  create.json        term_create  "$F_HANDLE"
  t retry-leaf     split-timeout.json leaf_9       "$F_LEAF"
  t send-started   send.json          true         "$F_STARTED"
  t send-accepted  send-accepted.json false        "$F_STARTED"
  t clear-agent    list.json          antigravity  --arg h term_b "$F_ROW | .agentIdentity // empty"
  t clear-sent     send-clear.json    true         "$F_SENT"
  t clear-refused  wait-timeout.json  false        "$F_SENT"
  t wait-idle      wait-idle.json     idle         "$F_WAIT"
  t wait-blocked   wait-blocked.json  "blocked:agent-trust-workspace" "$F_WAIT"
  t wait-timeout   wait-timeout.json  timeout      "$F_WAIT"
  t key-live       list.json          live         --arg t tab_1 --arg l leaf_2 --arg k tab_1:leaf_2 "$F_KEYROW | $F_STATE"
  t key-orphaned   list.json          orphaned     --arg t pty:1 --arg l pty:1  --arg k pty:1:pty:1  "$F_KEYROW | $F_STATE"
  t key-unmounted  list.json          term_unmounted --arg t tab_9 --arg l leaf_9 --arg k tab_9:leaf_9 "$F_KEYROW | .handle"
  t anchor         layouts.json       term_b       --arg t tab_1 --argjson skip '["term_pm"]' "$F_ANCHOR"
  t screen-tail    screen-503.json    "UNAVAILABLE (code 503): No capacity available for model gemini-flash" "$F_SCREEN | split(\"\n\") | .[-2]"
  p() { # p <name> <file> <expected provider_error>
    local got; [ -f "$fx/$2" ] || { echo "skip $1 (no $2)"; return; }
    got=$(jq -r "$F_SCREEN" "$fx/$2" | provider_error)
    [ "$got" = "$3" ] || { echo "fail $1: got '$got', want '$3'"; exit 1; }
    n=$((n + 1))
  }
  p provider-capacity screen-503.json   capacity
  p provider-quota    screen-quota.json quota
  p provider-none     screen-api.json   ""
  a() { # a <name> <file> <dead|alive>
    local got=alive; [ -f "$fx/$2" ] || { echo "skip $1 (no $2)"; return; }
    jq -r "$F_SCREEN" "$fx/$2" | api_dead && got=dead
    [ "$got" = "$3" ] || { echo "fail $1: got '$got', want '$3'"; exit 1; }
    n=$((n + 1))
  }
  a api-dead    screen-api.json         dead
  a api-resumed screen-api-resumed.json alive
  q() { # q <name> <file> <expected reason, "" = has quota> <quota_out args...>
    local name=$1 file=$2 want=$3 got; shift 3
    [ -f "$fx/$file" ] || { echo "skip $name (no $file)"; return; }
    got=$(quota_out "$@" < "$fx/$file")
    [ "$got" = "$want" ] || { echo "fail $name: got '$got', want '$want'"; exit 1; }
    n=$((n + 1))
  }
  local e='lỗi: chưa login (open /home/user/.agy-gweb/.gemini/antigravity-cli/antigravity-oauth-token: no such file or directory)'
  q quota-agy-claude-out   quota-howl-agy.txt            "Claude and GPT models weekly 0% reset 11-25 10:56" agy Claude
  q quota-agy-gemini-ok    quota-howl-agy.txt            ""   agy Gemini
  q quota-agy-claude-ok    quota-howl-agy-ok.txt         ""   agy Claude
  q quota-agy-gemini-ok2   quota-howl-agy-ok.txt         ""   agy Gemini
  q quota-agy-gemini-out   quota-howl-agy-gemini-out.txt "Gemini models quota 0% reset 11-20 12:41" agy Gemini
  q quota-agy-claude-ok2   quota-howl-agy-gemini-out.txt ""   agy Claude
  q quota-agy-error-claude quota-howl-agy-error.txt      "$e" agy Claude
  q quota-agy-error-gemini quota-howl-agy-error.txt      "$e" agy Gemini
  q quota-codex-out        quota-howl-gpt.txt            "30d 100% reset Sat 09:45" codex
  q quota-codex-ok         quota-howl-gpt-ok.txt         ""   codex
  [ "$n" -gt 0 ] || { echo "self-check: no fixtures in $fx"; exit 1; }
  echo "self-check: ok ($n filters)"
}

case "${1:-}" in
  open) shift; open_pane "$@" ;;
  pick) shift; pick_quota "$@" ;;
  send) shift; send_prompt "$@" ;;
  watchdog) shift; watchdog "$@" ;;
  find) shift; find_pane "$@" ;;
  anchor) shift; anchor_pane "$@" ;;
  --self-check) self_check ;;
  *) sed -n '2,23p' "$0" >&2; exit 64 ;;
esac
