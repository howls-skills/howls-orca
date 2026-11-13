#!/usr/bin/env bash
# pane.sh — the one place in pm-orca that knows the JSON shapes of the Orca CLI.
#   pane.sh open   --mode in-orca|new-tab|split [--anchor <handle>] [--direction vertical|horizontal]
#                  --root <ROOT> --slug <slug> --cwd <dir> --cmd '<agent start command>' --title '<pane label>'
#                  [--no-wait]   (a pane that runs no agent, e.g. `app - local`)
#                  → PANE=<handle> KEY=<tabId>:<leafId> READY=idle|blocked:<reason>|timeout|unknown
#   pane.sh send   <handle> '<prompt>' [timeout-ms]      (run it as ONE background command)
#                  → RESULT=idle (0) | blocked:<reason> (3) | timeout (4) | not-started (5) | error (1)
#   pane.sh find   <tabId>:<leafId>                      → HANDLE=<handle> STATE=live|orphaned (0) | STATE=lost (2)
#   pane.sh anchor <tabId> [<handle to skip> ...]        → shallowest pane of the tab's layout tree (2 = unknown)
#   pane.sh --self-check                                 runs the jq filters on tests/fixtures/*.json
# The script does the waiting; the PM calls it once and never polls.
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ORCA=${ORCA:-$(command -v orca || echo /Applications/Orca.app/Contents/Resources/bin/orca)}

# --- jq filters (the only place the JSON shapes live) -------------------------------------------------------------
F_HANDLE='.result.split.handle // .result.terminal.handle // ([.result? | .. | .handle? // empty][0]) // empty'
F_LEAF='[.. | .leafId? // empty][0] // empty'
F_ERR='.error.code // empty'
F_STARTED='[.. | .stages? // empty] | flatten | index("turn_started") != null'
F_WAIT='if (.result.wait.satisfied // .result.satisfied) == true then "idle"
        elif ((.result.wait.blockedReason // .result.blockedReason) // "") != "" then "blocked:" + (.result.wait.blockedReason // .result.blockedReason)
        elif (.error.code // "") == "timeout" then "timeout" else "error" end'
F_ROW='.result.terminals[] | select(.handle == $h)'
F_KEYROW='.result.terminals[] | select(.tabId == $t and .leafId == $l)'
F_STATE='if .connected == true and .orphaned != true then "live" else "orphaned" end'
# ponytail: depth = nesting of non-terminal objects in the layout tree, good enough to pick the largest pane;
# use real pane geometry if Orca ever exposes sizes.
F_ANCHOR='def leaves(d): if type == "object" then (if .type == "terminal" then {handle, d} else (.[]? | leaves(d + 1)) end)
                         elif type == "array" then (.[] | leaves(d)) else empty end;
          [.result.visualLayouts[] | .. | objects | select(.tabId? == $t and has("panes")) | .panes | leaves(0)]
          | map(select(.handle as $h | $skip | index($h) | not)) | sort_by(.d) | .[0].handle // empty'

die() { echo "pane.sh: $*" >&2; exit 1; }
jqr() { jq -r "$@" 2>/dev/null || true; }

open_pane() {
  local mode="" anchor="" dir="horizontal" root="" slug="" cwd="" cmd="" title="" nowait="" out h leaf key ready i
  while [ $# -gt 0 ]; do
    case "$1" in
      --no-wait) nowait=1; shift; continue ;;
      --mode) mode=$2 ;; --anchor) anchor=$2 ;; --direction) dir=$2 ;; --root) root=$2 ;; --slug) slug=$2 ;;
      --cwd) cwd=$2 ;; --cmd) cmd=$2 ;; --title) title=$2 ;; *) die "open: unknown flag $1" ;;
    esac
    shift 2
  done
  [ -n "$cwd" ] && [ -n "$cmd" ] && [ -n "$title" ] || die "open: --cwd, --cmd and --title are required"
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
  out=$("$ORCA" "$@" --json 2>&1); h=$(echo "$out" | jqr "$F_HANDLE")
  if [ -z "$h" ] && [ "$mode" != new-tab ]; then   # a split timeout may still have opened the pane
    leaf=$(echo "$out" | jqr "$F_LEAF")
    [ -n "$leaf" ] && { out=$("$ORCA" "$@" --retry-split "$leaf" --json 2>&1); h=$(echo "$out" | jqr "$F_HANDLE"); }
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
  echo "PANE=$h KEY=${key:-unknown} READY=${ready:-unknown}"
}

send_prompt() {
  local h=${1:?handle} prompt=${2:?prompt} timeout=${3:-1200000} out res
  out=$("$ORCA" terminal send --terminal "$h" --text "$prompt" --enter --wait-submit 10 --json 2>&1)
  if [ "$(echo "$out" | jqr "$F_ERR")" = agent_prompt_blocked ]; then echo "RESULT=blocked:agent_prompt_blocked"; exit 3; fi
  if [ "$(echo "$out" | jqr "$F_STARTED")" != true ]; then echo "$out" >&2; echo "RESULT=not-started"; exit 5; fi
  res=$("$ORCA" terminal wait --terminal "$h" --for tui-idle --timeout-ms "$timeout" --json 2>&1 | jqr "$F_WAIT")
  echo "RESULT=${res:-error}"
  case "$res" in idle) exit 0 ;; blocked:*) exit 3 ;; timeout) exit 4 ;; *) exit 1 ;; esac
}

find_pane() {
  local key=${1:?tabId:leafId} row
  row=$("$ORCA" terminal list --json 2>/dev/null | jq -c --arg t "${key%%:*}" --arg l "${key#*:}" "$F_KEYROW" 2>/dev/null | head -1)
  [ -n "$row" ] || { echo "STATE=lost"; exit 2; }
  echo "HANDLE=$(echo "$row" | jqr .handle) STATE=$(echo "$row" | jqr "$F_STATE")"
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
  t wait-idle      wait-idle.json     idle         "$F_WAIT"
  t wait-blocked   wait-blocked.json  "blocked:agent-trust-workspace" "$F_WAIT"
  t wait-timeout   wait-timeout.json  timeout      "$F_WAIT"
  t key-live       list.json          live         --arg t tab_1 --arg l leaf_2 "$F_KEYROW | $F_STATE"
  t key-orphaned   list.json          orphaned     --arg t pty:1 --arg l pty:1  "$F_KEYROW | $F_STATE"
  t anchor         layouts.json       term_b       --arg t tab_1 --argjson skip '["term_pm"]' "$F_ANCHOR"
  [ "$n" -gt 0 ] || { echo "self-check: no fixtures in $fx"; exit 1; }
  echo "self-check: ok ($n filters)"
}

case "${1:-}" in
  open) shift; open_pane "$@" ;;
  send) shift; send_prompt "$@" ;;
  find) shift; find_pane "$@" ;;
  anchor) shift; anchor_pane "$@" ;;
  --self-check) self_check ;;
  *) sed -n '2,11p' "$0" >&2; exit 64 ;;
esac
