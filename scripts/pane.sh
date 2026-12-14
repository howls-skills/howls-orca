#!/usr/bin/env bash
# pane.sh — the one place in pm-orca that knows the JSON shapes of the Orca CLI.
#   pane.sh open   --mode in-orca|new-tab|split [--anchor [ANCHOR=]<handle>] [--direction vertical|horizontal]
#                  --root <ROOT> --slug <slug> --cwd <dir> --cmd '<agent start command>' --title '<pane label>'
#                  --pick gemini|claude   (agent pane: runs `pick` first; --cmd must start the picked `howl agy|gpt env <account>)`;
#                                          auto-accepts agent-trust-workspace in <ROOT>, <ROOT>/.howl, <ROOT>/.howl/.wt/<slug>-*)
#                  [--no-wait]   (a pane that runs no agent, e.g. `app - local`; needs no --pick)
#                  → PANE=<handle> KEY=<tabId>:<leafId> READY=idle|blocked:<reason>|timeout|unknown PROVIDER=<p> ACCOUNT=<a>
#                  | PANE=none PROVIDER=claude ACCOUNT=subagent (7: no pane, do it as a claude subagent) | die (1)
#   pane.sh pick   gemini|claude [--root <ROOT>] [--out <provider>[:<account>[:<minutes>]]]...
#                  → `out: <provider> <account> <reason>` lines, then PROVIDER=agy|codex|muse ACCOUNT=<a> (0)
#                    | PROVIDER=claude ACCOUNT=subagent (0) | PROVIDER=none (2); --out marks an account (or all) out
#                  order: `fallback:` of <ROOT>/.howl/orca.yaml, default agy codex muse claude; muse has no pane: use `exec`
#   pane.sh send   [--clear] <handle> '<prompt>' [timeout-ms] [output-file]      (run it as ONE background command)
#                  --clear: first put the pane's agent on a fresh conversation (agy, codex: /clear; another agent → blocked:clear)
#                  → RESULT=idle (0) | blocked:<reason> (3; blocked:clear = not cleared, the prompt was NOT sent) | timeout (4)
#                    | not-started (5) | error (1)
#                    | provider:quota|capacity (6; only with output-file: no fresh report + provider error on screen)
#                    followed by PANE=<handle> REPORT=fresh|none, so several sends can share one background command
#                    REPORT=fresh: output-file was written after this hand-over and ends in a STATUS line; none: it is not
#                    this turn's report (missing, older than the hand-over, or without a STATUS line)
#                    with output-file, `send` writes <output-file>.sent (the mark that dates the hand-over) and keeps
#                    waiting until timeout while Orca says idle without a fresh report and the screen still shows work
#   pane.sh wait   <handle> <timeout-ms> [<output-file>]                         (run it as ONE background command)
#                  waits, sending nothing: for a hand-over already made (its `send` timed out, was stopped, or ran in an
#                  earlier session; dated by <output-file>.sent), or without a file only for the pane to be idle
#                  → the RESULT / PANE / REPORT line and exit codes of `send`
#   pane.sh exec   muse --account <a> --cwd <dir> --prompt-file <file> [--model <m>] [timeout-ms] <output-file>
#                  (run it as ONE background command) runs `muse exec` headless, events in <output-file>.muse.jsonl
#                  → RESULT=idle (0: exit 0 + run.terminal.completed + fresh report) | timeout (4, process tree killed)
#                    | provider:quota (6; marks muse:<a> out) | error (1) followed by PANE=muse:<a> REPORT=fresh|none
#   pane.sh watchdog <PM pane key> [interval-s]          (background, PM inside Orca; key = $ORCA_PANE_KEY) re-prompts a PM turn
#                                                        that died on an API error; exits after six lookups in a row without the pane
#   pane.sh find   <tabId>:<leafId>                      → HANDLE=<handle> STATE=live|orphaned (0) | STATE=lost (2)
#                                                        (an unmounted tab is switched to, i.e. brought on screen, before it counts as orphaned)
#   pane.sh anchor <tabId> [<handle to skip> ...]        → shallowest pane of the tab's layout tree (2 = unknown)
#   pane.sh --self-check                                 runs the filters and parsers on scripts/fixtures/*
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
P_RUNNING='^(esc to cancel|[[:space:]]*(⠋|⠙|⠹|⠸|⠼|⠴|⠦|⠧|⠇|⠏|⣾|⣽|⣻|⢿|⡿|⣟|⣯|⣷) |(●|○) Running \(|  ● \[[0-9:]+\] .+ running$)|[1-9][0-9]* (task\(s\) · /tasks|subagent\(s\))|· esc to (cancel|interrupt)'
W_MARK='[pm-watchdog]'                # opens every watchdog prompt, so a frame shows whether an error is newer than it
# --- keys that put a worker's agent on a fresh conversation, by agent identity (the only place they live) -----------
# Written raw to the PTY, never as a prompt (--enter): a slash command sent as a prompt starts no turn, and from then on
# Orca no longer sees the turns of that pane start (every later `send` would answer not-started).
# Enter goes as its own write a moment later: codex takes a burst of keys for a paste and turns its \r into a newline.
# There is no `restart`: after an agent exits, agentIdentity stays set (Orca 1.4.287), so nothing tells that a pane is
# back at its shell; another agent means another pane.
K_CLEAR=$'\x15/clear'                 # ctrl+u empties the input box, /clear opens a new conversation
K_CLEAR_AGENTS=' antigravity codex '   # agentIdentity values where that holds (codex-cli 0.167: /new asks for a worktree first)
# --- account quota texts of `howl agy|gpt|muse quota` (the only place they live) ---------------------------------------
Q_ERR='^  lỗi:'                       # an account that cannot be used
Q_GROUP='^  [^ ]'                     # howl agy: a model group header; its window lines are indented 4 (a group not printed = unused)
Q_PCT='^[0-9]+%$'                     # the percent field of a window line: howl agy = share LEFT, howl gpt|muse = share USED
# howl muse prints this note instead of windows when `muse usage` reports a reason; no_allowance = every prompt fails
# with API error 402 "Monthly spend limit reached" (checked with `muse exec`, Muse Code 1.4.25), so the account is out.
# "(chưa có số liệu usage)" (no data yet) is not out.
Q_NOALLOW='không có allowance'
# ponytail: depth = nesting of non-terminal objects in the layout tree, good enough to pick the largest pane;
# use real pane geometry if Orca ever exposes sizes.
F_ANCHOR='def leaves(d): if type == "object" then (if .type == "terminal" then {handle, d} else (.[]? | leaves(d + 1)) end)
                         elif type == "array" then (.[] | leaves(d)) else empty end;
          [.result.visualLayouts[] | .. | objects | select(.tabId? == $t and has("panes")) | .panes | leaves(0)]
          | map(select(.handle as $h | $skip | index($h) | not)) | sort_by(.d) | .[0].handle // empty'

die() { echo "pane.sh: $*" >&2; exit 1; }
jqr() { jq -r "$@" 2>/dev/null || true; }
now_ms() { jq -n 'now * 1000 | floor'; }
screen() { "$ORCA" terminal read --terminal "$1" --screen --json 2>/dev/null | jqr "$F_SCREEN"; }
screen_running() { grep -qE "$P_RUNNING"; }
provider_error() { # stdin: screen text → capacity | quota | nothing ("Approaching usage limit" banners do not count)
  local s; s=$(grep -vi 'approaching' || true)
  if echo "$s" | grep -qE "$P_CAPACITY"; then echo capacity; elif echo "$s" | grep -qiE "$P_QUOTA"; then echo quota; fi
}
fresh_status() { # <output file> [<mark file>] → 0 when the file is this hand-over's report: written after the mark (when one is
  # given) and carrying a STATUS line in its last three non-empty lines (worker.md: the last line; a closing fence may follow)
  [ -f "$1" ] || return 1
  [ -z "${2:-}" ] || [ -n "$(find "$1" -newer "$2" 2>/dev/null)" ] || return 1
  grep -v '^[[:space:]]*$' "$1" | tail -n 3 | grep '^STATUS:' > /dev/null
}
sent_now() { # <output file> → writes <output file>.sent, the mark that dates a hand-over: `send` and `exec` write it, `wait` reads it
  # (a brief's own write time would not do: a fix round or a status question hands over again without a new brief)
  mkdir -p "$(dirname "$1")" && date +%s > "$1.sent" || die "cannot write $1.sent"
}
api_dead() { # stdin: screen text → 0 when an API error line near the bottom is newer than the last watchdog prompt
  awk -v pat="$P_API" -v mark="$W_MARK" '{ n++; if ($0 ~ pat) e = n; if (index($0, mark)) r = n }
                                         END { exit !(e > r && n - e <= 8) }'
}
quota_out() { # quota_out agy <Gemini|Claude> | quota_out codex|muse; stdin: quota text → prints why the account is out (0) | nothing (1)
  awk -v kind="$1" -v grp="${2:-}" -v err="$Q_ERR" -v ghdr="$Q_GROUP" -v pct="$Q_PCT" -v noallow="$Q_NOALLOW" '
    function why(s,   i, r) { for (i = 1; i <= NF; i++) if ($i ~ pct) break
                              r = (s == "" ? $1 : s " " $1); for (; i <= NF; i++) r = r " " $i; return r }
    $0 ~ err || (kind == "muse" && index($0, noallow)) { sub(/^ +/, ""); print; out = 1; exit }
    kind == "agy" && $0 ~ ghdr { g = $0; sub(/^ +/, "", g); ing = index(g, grp) > 0; next }
    kind == "agy" && ing && /^    / { for (i = 1; i <= NF; i++) if ($i ~ pct && $i + 0 == 0) { print why(g); out = 1; exit } }
    kind != "agy" && /^  [^ ]/ { for (i = 1; i <= NF; i++) if ($i ~ pct && $i + 0 >= 100) { print why(""); out = 1; exit } }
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
  case "$p" in agy) g=$2 ;; codex|muse) g=all ;; *) die "pick: --out agy|codex|muse[:<account>[:<minutes>]]" ;; esac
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
  for p in $(yaml_list "$root" fallback | grep . || echo agy codex muse claude); do
    case "$p" in
      claude) echo "PROVIDER=claude ACCOUNT=subagent"; return 0 ;;
      agy) hp=agy g=$grp ;;
      codex) hp=gpt g=all ;;
      muse) hp=muse g=all ;;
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
agy_headless() { # <start command> → 0 when it runs agy outside its chat box (banned: briefs go in with pane.sh send)
  # ponytail: string match on the PM's own --cmd, not a shell parser
  case " $1 " in *" agy "*|*"/agy "*) ;; *) return 1 ;; esac
  case " $1 " in *" -p "*|*" --print"*|*" --prompt"*|*" -i "*|*" --input-format"*|*" --output-format"*|*" acp "*|*"|"*|*"<"*) return 0 ;; esac
  return 1
}
clear_known() { # <agentIdentity> → 0 when K_CLEAR works for that agent
  case "$K_CLEAR_AGENTS" in *" ${1:-none} "*) return 0 ;; esac; return 1
}
keyrow() { # <tabId>:<leafId> → the pane's row of `terminal list`
  "$ORCA" terminal list --json 2>/dev/null | jq -c --arg t "${1%%:*}" --arg l "${1#*:}" --arg k "$1" "$F_KEYROW" 2>/dev/null | head -1
}
trusted_cwd() { # <root> <slug> <cwd> → 0 when `open` may auto-accept agent-trust-workspace (orca-ops.md § 3)
  local r=${1%/} s=$2 c=${3%/} rest
  [ -n "$r" ] || return 1
  case "$c" in
    *"/.."*|*"/./"*) return 1 ;;
    "$r"|"$r/.howl") return 0 ;;
    "$r/.howl/.wt/$s-"*) [ -n "$s" ] || return 1; rest=${c#"$r/.howl/.wt/$s-"}
      case "$rest" in ""|*/*) return 1 ;; esac; return 0 ;;
  esac
  return 1
}

open_pane() {
  local mode="" anchor="" dir="horizontal" root="" slug="" cwd="" cmd="" title="" nowait="" out h leaf key ready i src n0=""
  local want="" picked rc pv="" acct="" need
  while [ $# -gt 0 ]; do
    case "$1" in
      --no-wait) nowait=1; shift; continue ;;
      --mode) mode=$2 ;; --anchor) anchor=${2#ANCHOR=} ;; --direction) dir=$2 ;; --root) root=$2 ;; --slug) slug=$2 ;;
      --cwd) cwd=$2 ;; --cmd) cmd=$2 ;; --title) title=$2 ;; --pick) want=$2 ;; *) die "open: unknown flag $1" ;;
    esac
    shift 2
  done
  [ -n "$cwd" ] && [ -n "$cmd" ] && [ -n "$title" ] || die "open: --cwd, --cmd and --title are required"
  agy_headless "$cmd" && die "open: agy headless is banned (-p/--print/--prompt, -i, --input/--output-format, acp, stdin); start the agy CLI plain and hand the brief over with 'pane.sh send'"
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
      muse) die "open: quota picked muse $acct; muse is headless, run it with 'pane.sh exec muse --account $acct ...'" ;;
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
    if [ "$ready" = "blocked:agent-trust-workspace" ] && trusted_cwd "$root" "$slug" "$cwd"; then
      "$ORCA" terminal send --terminal "$h" --enter --json >/dev/null 2>&1
      ready=$("$ORCA" terminal wait --terminal "$h" --for tui-idle --timeout-ms 60000 --json 2>&1 | jqr "$F_WAIT")
    fi
  fi
  "$ORCA" terminal set-pane-title --terminal "$h" --title "$title" --json >/dev/null 2>&1
  key=$("$ORCA" terminal list --json 2>/dev/null | jqr --arg h "$h" "$F_ROW | \"\(.tabId):\(.leafId)\"")
  echo "PANE=$h KEY=${key:-unknown} READY=${ready:-unknown}${pv:+ PROVIDER=$pv ACCOUNT=$acct}"
}

clear_pane() { # <handle> → 0: the agent is on a fresh conversation | 1: not confirmed, or the agent has no known clear keys
  local h=$1 who keys out
  who=$("$ORCA" terminal list --json 2>/dev/null | jqr --arg h "$h" "$F_ROW | .agentIdentity // empty")
  clear_known "$who" || { echo "pane.sh: send --clear: no clear command known for agent '${who:-none}'; open a fresh pane" >&2; return 1; }
  # never clear under a working agent or an open dialog: that would throw away the turn in progress
  [ "$("$ORCA" terminal wait --terminal "$h" --for tui-idle --timeout-ms 1000 --json 2>&1 | jqr "$F_WAIT")" = idle ] || return 1
  for keys in "$K_CLEAR" $'\r'; do
    out=$("$ORCA" terminal send --terminal "$h" --text "$keys" --json 2>&1)
    [ "$(echo "$out" | jqr "$F_SENT")" = true ] || { echo "$out" >&2; return 1; }
    sleep 1
  done
  # timeout passes: codex-cli 0.167 keeps a spinner title after /clear, so Orca may not call the fresh chat idle; a dialog
  # still blocks, and `send` then needs Orca to see the turn start
  case "$("$ORCA" terminal wait --terminal "$h" --for tui-idle --timeout-ms 15000 --json 2>&1 | jqr "$F_WAIT")" in
    idle|timeout) return 0 ;; *) return 1 ;;
  esac
}

await_turn() { # <handle> <timeout-ms> <output file | ""> <mark file | ""> → the RESULT line of `send`, and its exit code
  local h=$1 timeout=$2 file=$3 mark=$4 end rem s res scr="" pe rep=none
  end=$(( $(now_ms) + timeout )); rem=$timeout
  while :; do
    res=$("$ORCA" terminal wait --terminal "$h" --for tui-idle --timeout-ms "$rem" --json 2>&1 | jqr "$F_WAIT")
    [ -n "$file" ] && [ "$res" = idle ] && ! fresh_status "$file" "$mark" || break
    scr=$(screen "$h")
    printf '%s\n' "$scr" | screen_running || break
    rem=$(( end - $(now_ms) ))
    if [ "$rem" -gt 0 ]; then
      s=$(( rem < 2000 ? rem : 2000 ))
      sleep "$(printf '%d.%03d' $((s / 1000)) $((s % 1000)))"
      rem=$(( end - $(now_ms) ))
    fi
    [ "$rem" -gt 0 ] || { res=timeout; scr=""; break; }
  done
  if [ -n "$file" ] && fresh_status "$file" "$mark"; then rep=fresh
  elif [ -n "$file" ] && { [ "$res" = idle ] || [ "$res" = timeout ]; }; then
    [ -n "$scr" ] || scr=$(screen "$h")
    pe=$(printf '%s\n' "$scr" | provider_error)
    [ "$res" = timeout ] && [ "$pe" = quota ] && pe=""   # a turn still running only fails on capacity; a quota error ends the turn
    [ -n "$pe" ] && res="provider:$pe"
  fi
  echo "RESULT=${res:-error} PANE=$h REPORT=$rep"
  case "$res" in idle) return 0 ;; blocked:*) return 3 ;; timeout) return 4 ;; provider:*) return 6 ;; *) return 1 ;; esac
}

send_prompt() {
  local clear=""; [ "${1:-}" = --clear ] && { clear=1; shift; }
  local h=${1:?handle} prompt=${2:?prompt} timeout=${3:-1200000} file=${4:-} out
  if [ -n "$clear" ] && ! clear_pane "$h"; then echo "RESULT=blocked:clear PANE=$h REPORT=none"; return 3; fi
  [ -z "$file" ] || sent_now "$file"
  out=$("$ORCA" terminal send --terminal "$h" --text "$prompt" --enter --wait-submit 10 --json 2>&1)
  if [ "$(echo "$out" | jqr "$F_ERR")" = agent_prompt_blocked ]; then echo "RESULT=blocked:agent_prompt_blocked PANE=$h REPORT=none"; return 3; fi
  if [ "$(echo "$out" | jqr "$F_STARTED")" != true ]; then echo "$out" >&2; echo "RESULT=not-started PANE=$h REPORT=none"; return 5; fi
  await_turn "$h" "$timeout" "$file" "${file:+$file.sent}"
}

wait_turn() { # see the header: the waiting half of `send`, for a turn this call did not start
  local h=${1:-} timeout=${2:-} file=${3:-}
  [ $# -eq 2 ] || [ $# -eq 3 ] || die "wait: wait <handle> <timeout-ms> [<output-file>]"
  case "$timeout" in *[!0-9]*|'') die "wait: timeout-ms must be a number, got '$timeout'" ;; esac
  await_turn "$h" "$timeout" "$file" "${file:+$file.sent}"   # no .sent file (never handed over by `send`) → REPORT=none
}

# --- muse exec events (`muse exec --json`, Muse Code 1.4.25; the only place their shape lives) ----------------------
# a run ends with one payload.kind == "run_terminal" event; success = terminal "completed" (as delegate-skills' muse relay)
F_MUSE_DONE='select(.payload.kind? == "run_terminal") | .payload.terminal // "completed"'
F_MUSE_FAIL='select(.payload.kind? == "run_terminal" and (.payload.terminal // "completed") != "completed") | .payload.reason // empty'
P_MUSE_QUOTA='API error 402|spend limit|billing_error|no_allowance'   # any case, with P_QUOTA
muse_result() { # <exit code> <events file> <output file> [timedout] [<mark file>] → idle | timeout | provider:quota | error
  local rc=$1 ev=$2 file=$3 done
  [ -n "${4:-}" ] && { echo timeout; return; }
  if jq -r "$F_MUSE_FAIL" "$ev" 2>/dev/null | grep -qiE "$P_MUSE_QUOTA|$P_QUOTA"; then echo provider:quota; return; fi
  done=$(jq -r "$F_MUSE_DONE" "$ev" 2>/dev/null | tail -1)
  # exit 0 without run.terminal.completed is not success
  if [ "$rc" -eq 0 ] && [ "$done" = completed ] && fresh_status "$file" "${5:-}"; then
    echo idle
  else echo error; fi
}
exec_muse() {
  local who=${1:-} acct="" cwd="" pf="" model="" timeout=1200000 file="" ev rc res pid dog tmo rep=none
  [ "$who" = muse ] || die "exec: only 'exec muse' is supported"; shift
  while [ $# -gt 0 ]; do
    case "$1" in
      --account) acct=$2 ;; --cwd) cwd=$2 ;; --prompt-file) pf=$2 ;; --model) model=$2 ;;
      --*) die "exec: unknown flag $1" ;;
      *) [ $# -ge 2 ] && { timeout=$1; shift; }; file=$1; shift; break ;;
    esac
    shift 2
  done
  [ -n "$acct" ] && [ -d "$cwd" ] && [ -f "$pf" ] && [ -n "$file" ] ||
    die "exec: exec muse --account <a> --cwd <dir> --prompt-file <file> [--model <m>] [timeout-ms] <output-file>"
  case "$timeout" in *[!0-9]*|'') die "exec: timeout-ms must be a number, got '$timeout'" ;; esac
  ev="$file.muse.jsonl"; tmo=$(mktemp); rm -f "$tmo"; sent_now "$file"
  set -m   # own process groups: a timeout kills muse and every child it started
  ( eval "$("${HOWL:-howl}" muse env "$acct")" && cd "$cwd" &&
    exec muse exec --json --prompt-file "$pf" --disable-approval --trust-workspace --workspace "$cwd" \
      --user-input-auto-resolve ${model:+--model "$model"} ) > "$ev" 2> "$ev.stderr" < /dev/null &
  pid=$!
  ( sleep $(( (timeout + 999) / 1000 )); touch "$tmo"; kill -TERM -- -"$pid" 2>/dev/null; sleep 10
    kill -KILL -- -"$pid" 2>/dev/null ) > /dev/null 2>&1 &
  dog=$!; disown "$dog"
  set +m
  trap "kill -TERM -- -$pid -$dog 2>/dev/null; rm -f '$tmo'" EXIT   # the PM stopping the command stops muse too
  exec 3>&2 2>/dev/null; wait "$pid"; rc=$?; exec 2>&3 3>&-   # no "Terminated" job notice on a timeout
  kill -TERM -- -"$dog" 2>/dev/null
  res=$(muse_result "$rc" "$ev" "$file" "$([ -f "$tmo" ] && echo 1)" "$file.sent"); fresh_status "$file" "$file.sent" && rep=fresh
  case "$res" in
    provider:quota) mark_out "muse:$acct" all ;;
    error) echo "pane.sh: exec: muse exit $rc; $(tail -1 "$ev.stderr" 2>/dev/null)" >&2 ;;
  esac
  echo "RESULT=$res PANE=muse:$acct REPORT=$rep"
  case "$res" in idle) return 0 ;; timeout) return 4 ;; provider:*) return 6 ;; *) return 1 ;; esac
}

watchdog() {
  local key=${1:?PM pane key (ORCA_PANE_KEY)} every=${2:-300} prev="" cur h miss=0
  local msg="$W_MARK The last turn ended on an API error. Resume the run: read <TEAM>/board.md, <TEAM>/plan.md and <TEAM>/team.env again (plus the pm-orchestrate ledger when one exists), continue from the board."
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
  local fx="$HERE/fixtures" n=0  # beside the script: installs copy scripts/ but not tests/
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
  c() { # c <name> <handle in list.json> <yes|no: send --clear knows its keys>
    local got=no; clear_known "$(jq -r --arg h "$2" "$F_ROW | .agentIdentity // empty" "$fx/list.json")" && got=yes
    [ "$got" = "$3" ] || { echo "fail $1: got '$got', want '$3'"; exit 1; }
    n=$((n + 1))
  }
  c clear-agy    term_b      yes
  c clear-codex  term_codex  yes
  c clear-muse   term_muse   no
  c clear-claude term_claude no
  c clear-none   term_old    no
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
  q quota-muse-noallow     quota-howl-muse.txt           "không có allowance (no_allowance)" muse
  q quota-muse-out         quota-howl-muse-out.txt       "5h 100% reset 16:20" muse
  q quota-muse-ok          quota-howl-muse-ok.txt        ""   muse
  q quota-muse-error       quota-howl-agy-error.txt      "$e" muse
  m() { # m <name> <events file> <exit code> <STATUS line or ""> <expected muse_result> [timedout]
    local of got; [ -f "$fx/$2" ] || { echo "skip $1 (no $2)"; return; }
    of=$(mktemp); [ -n "$4" ] && printf 'report\n%s\n' "$4" > "$of"
    got=$(muse_result "$3" "$fx/$2" "$of" "${6:-}"); rm -f "$of"
    [ "$got" = "$5" ] || { echo "fail $1: got '$got', want '$5'"; exit 1; }
    n=$((n + 1))
  }
  m muse-ok          muse-exec-ok.jsonl         0 "STATUS: done" idle
  m muse-no-status   muse-exec-ok.jsonl         0 ""             error
  m muse-exit1       muse-exec-ok.jsonl         1 "STATUS: done" error
  m muse-no-terminal muse-exec-noterminal.jsonl 0 "STATUS: done" error
  m muse-402         muse-exec-402.jsonl        1 ""             provider:quota
  m muse-failed      muse-exec-failed.jsonl     1 ""             error
  m muse-timeout     muse-exec-ok.jsonl         0 "STATUS: done" timeout 1
  a() { # a <yes|no: agy_headless> <start command>
    local got=no; agy_headless "$2" && got=yes
    [ "$got" = "$1" ] || { echo "fail agy-headless '$2': got $got, want $1"; exit 1; }
    n=$((n + 1))
  }
  a no  'eval "$(howl agy env main)" && command agy --model m --dangerously-skip-permissions --add-dir /r/.howl'
  a no  'eval "$(howl gpt env w)" && command codex -m m --dangerously-bypass-approvals-and-sandbox'
  a yes 'eval "$(howl agy env main)" && command agy -p "do it"'
  a yes 'command agy --prompt-interactive "do it"'
  a yes 'cat brief.md | command agy'
  a yes 'command agy acp'
  f() { # f <name> <yes|no: fresh_status> <output file> [<mark file>]
    local name=$1 want=$2 got=no; shift 2
    fresh_status "$@" && got=yes
    [ "$got" = "$want" ] || { echo "fail $name: got '$got', want '$want'"; exit 1; }
    n=$((n + 1))
  }
  local d; d=$(mktemp -d)   # a report counts when it ends in a STATUS line and is newer than the hand-over's mark
  printf 'report\nSTATUS: DONE\n\n\n' > "$d/new"; printf 'report\nSTATUS: DONE\n' > "$d/old"; printf 'report\n' > "$d/nostatus"
  : > "$d/mark"; touch -t 201001010000 "$d/mark"; touch -t 200001010000 "$d/old"
  f fresh-new      yes "$d/new" "$d/mark"
  f fresh-stale    no  "$d/old" "$d/mark"
  f fresh-nostatus no  "$d/nostatus" "$d/mark"
  f fresh-missing  no  "$d/none" "$d/mark"
  f fresh-nomark   yes "$d/old"
  [ "$(muse_result 0 "$fx/muse-exec-ok.jsonl" "$d/old" "" "$d/mark")" = error ] || { echo "fail muse-stale: a report older than the run counted"; exit 1; }
  n=$((n + 1))
  w() { # w <name> <wait fixture> <screen fixture> <expected RESULT line> <function> <args...>; a stub answers for Orca
    local name=$1 want=$4 got rc wrc=1; export WAIT_FX="$fx/$2" SCREEN_FX="$fx/$3"; shift 4
    rm -f "$d/wc"
    case "$want" in
      RESULT=idle*) wrc=0 ;; RESULT=blocked:*) wrc=3 ;; RESULT=timeout*) wrc=4 ;;
      RESULT=not-started*) wrc=5 ;; RESULT=provider:*) wrc=6 ;;
    esac
    got=$(ORCA="$d/orca" "$@"); rc=$?
    [ "$got" = "$want" ] && [ "$rc" -eq "$wrc" ] || { echo "fail $name: got '$got' (exit $rc), want '$want' (exit $wrc)"; exit 1; }
    n=$((n + 1))
  }
  cat > "$d/orca" <<'EOF'
#!/bin/sh
echo "$*" >> "${ORCA_STATE_DIR}/orca.calls"
case "$2" in
  list) cat "$LIST_FX" ;;
  split) cat "$SPLIT_FX" ;;
  set-pane-title|rename|switch) printf '{"ok":true}\n' ;;
  send) cat "$SEND_FX" ;;
  wait)
    c=$(( $(cat "${ORCA_STATE_DIR}/wc" 2>/dev/null || echo 0) + 1 )); echo "$c" > "${ORCA_STATE_DIR}/wc"
    [ "$c" -ge 2 ] && [ -n "${WAIT2_REP:-}" ] && printf 'done\nSTATUS: DONE\n' > "$WAIT2_REP"
    if [ "$c" -ge 2 ] && [ -n "${WAIT_FX2:-}" ]; then cat "$WAIT_FX2"; else cat "$WAIT_FX"; fi ;;
  read)
    c=$(cat "${ORCA_STATE_DIR}/wc" 2>/dev/null || echo 0)
    if [ "$c" -ge 2 ] && [ -n "${SCREEN_FX2:-}" ]; then cat "$SCREEN_FX2"; else cat "$SCREEN_FX"; fi ;;
esac
EOF
  cat > "$d/howl" <<EOF
#!/bin/sh
case "\$2" in list) echo main ;; quota) cat "$fx/quota-howl-agy-ok.txt" ;; esac
EOF
  printf '#!/bin/sh\nexit 0\n' > "$d/agy"
  chmod +x "$d/orca" "$d/howl" "$d/agy"; export ORCA_STATE_DIR="$d" LIST_FX="$fx/list.json" SPLIT_FX="$fx/split.json"
  export SEND_FX="$fx/send.json"
  w turn-fresh       wait-idle.json    screen-api.json      "RESULT=idle PANE=h REPORT=fresh"              await_turn h 1 "$d/new" "$d/mark"
  w turn-stale       wait-idle.json    screen-api.json      "RESULT=idle PANE=h REPORT=none"               await_turn h 1 "$d/old" "$d/mark"
  w turn-quota       wait-idle.json    screen-quota.json    "RESULT=provider:quota PANE=h REPORT=none"     await_turn h 1 "$d/old" "$d/mark"
  w turn-fresh-quota wait-idle.json    screen-quota.json    "RESULT=idle PANE=h REPORT=fresh"              await_turn h 1 "$d/new" "$d/mark"
  w turn-running     wait-timeout.json screen-quota.json    "RESULT=timeout PANE=h REPORT=none"            await_turn h 1 "$d/old" "$d/mark"
  w turn-capacity    wait-timeout.json screen-503.json      "RESULT=provider:capacity PANE=h REPORT=none"  await_turn h 1 "$d/old" "$d/mark"
  w turn-nofile      wait-blocked.json screen-quota.json    "RESULT=blocked:agent-trust-workspace PANE=h REPORT=none" await_turn h 1 "" ""
  w turn-agy-bg      wait-idle.json    screen-agy-bg.json   "RESULT=timeout PANE=h REPORT=none"            await_turn h 1 "$d/old" "$d/mark"
  w turn-agy-mid     wait-idle.json    screen-agy-turn.json "RESULT=timeout PANE=h REPORT=none"            await_turn h 80 "$d/old" "$d/mark"
  w turn-agy-idle    wait-idle.json    screen-agy-idle.json "RESULT=idle PANE=h REPORT=none"               await_turn h 1 "$d/old" "$d/mark"
  w turn-agy-nofile  wait-idle.json    screen-agy-bg.json   "RESULT=idle PANE=h REPORT=none"               wait_turn h 1
  w turn-agy-fresh   wait-idle.json    screen-agy-bg.json   "RESULT=idle PANE=h REPORT=fresh"              await_turn h 1 "$d/new" "$d/mark"
  printf 'stale\nSTATUS: DONE\n' > "$d/bg"; touch -t 200001010000 "$d/bg"
  WAIT2_REP="$d/bg" SCREEN_FX2="$fx/screen-agy-idle.json" \
    w turn-agy-resume wait-idle.json   screen-agy-bg.json   "RESULT=idle PANE=h REPORT=fresh"              await_turn h 2500 "$d/bg" "$d/mark"
  touch -t 200001010000 "$d/bg"
  SCREEN_FX2="$fx/screen-agy-idle.json" \
    w turn-agy-stops  wait-idle.json   screen-agy-bg.json   "RESULT=idle PANE=h REPORT=none"               await_turn h 2500 "$d/bg" "$d/mark"
  # a fix round: the pane's earlier report is on disk when the next hand-over goes out, and must not count for it
  printf 'round 1\nSTATUS: DONE\n' > "$d/rep"; touch -t 201001010000 "$d/rep"
  w seq-send-agy-bg   wait-idle.json    screen-agy-bg.json "RESULT=timeout PANE=h REPORT=none" send_prompt h "fix it" 1 "$d/rep"
  w seq-send-fixround wait-timeout.json screen-api.json "RESULT=timeout PANE=h REPORT=none" send_prompt h "fix it" 1 "$d/rep"
  w seq-wait-fixround wait-timeout.json screen-api.json "RESULT=timeout PANE=h REPORT=none" wait_turn h 1 "$d/rep"
  touch -t 201501010000 "$d/rep.sent"; printf 'round 2\nSTATUS: DONE\n' > "$d/rep"
  w seq-wait-fixed    wait-idle.json    screen-api.json "RESULT=idle PANE=h REPORT=fresh"   wait_turn h 1 "$d/rep"
  w seq-wait-unsent   wait-idle.json    screen-api.json "RESULT=idle PANE=h REPORT=none"    wait_turn h 1 "$d/new"
  w seq-wait-ready    wait-idle.json    screen-api.json "RESULT=idle PANE=h REPORT=none"    wait_turn h 1
  o() { # o <name> <wait1> <wait2> <yes|no: bare Enter expected> <expected READY> <open_pane args...>
    local name=$1 w1=$2 w2=$3 ent=$4 want="PANE=term_split KEY=tab_1:leaf_6 READY=$5 PROVIDER=agy ACCOUNT=main" got sent=no
    shift 5; rm -f "$d/wc" "$d/orca.calls"
    got=$(QDIR="$d/q" HOWL="$d/howl" PATH="$d:$PATH" ORCA="$d/orca" WAIT_FX="$fx/$w1" WAIT_FX2="$fx/$w2" \
      open_pane --mode split --anchor term_b --pick gemini --title dev --cmd 'eval "$(howl agy env main)" && command agy' "$@")
    grep -qx 'terminal send --terminal term_split --enter --json' "$d/orca.calls" 2>/dev/null && sent=yes
    [ "$got" = "$want" ] && [ "$sent" = "$ent" ] ||
      { echo "fail $name: got '$got' (enter=$sent), want '$want' (enter=$ent)"; exit 1; }
    n=$((n + 1))
  }
  o open-already-idle wait-idle.json           wait-idle.json no  idle --root /r --slug s --cwd /r
  o open-trust-root   wait-blocked.json        wait-idle.json yes idle --root /r --slug s --cwd /r
  o open-trust-howl   wait-blocked.json        wait-idle.json yes idle --root /r/ --slug s --cwd /r/.howl/
  o open-trust-wt     wait-blocked.json        wait-idle.json yes idle --root /r --slug s --cwd /r/.howl/.wt/s-dev-2
  o open-untrust-out  wait-blocked.json        wait-idle.json no  blocked:agent-trust-workspace --root /r --slug s --cwd /other
  o open-untrust-slug wait-blocked.json        wait-idle.json no  blocked:agent-trust-workspace --root /r --slug s --cwd /r/.howl/.wt/other-dev-1
  o open-untrust-sub  wait-blocked.json        wait-idle.json no  blocked:agent-trust-workspace --root /r --slug s --cwd /r/.howl/.wt/s-dev-2/sub
  o open-untrust-trav wait-blocked.json        wait-idle.json no  blocked:agent-trust-workspace --root /r --slug s --cwd /r/.howl/.wt/s-../x
  o open-untrust-nor  wait-blocked.json        wait-idle.json no  blocked:agent-trust-workspace --slug s --cwd /r
  o open-untrust-nos  wait-blocked.json        wait-idle.json no  blocked:agent-trust-workspace --root /r --cwd /r/.howl/.wt/s-dev-2
  o open-untrust-bare wait-blocked.json        wait-idle.json no  blocked:agent-trust-workspace --root /r --slug s --cwd /r/.howl/.wt/s-
  o open-other-block  wait-blocked-update.json wait-idle.json no  blocked:agent-update-prompt --root /r --slug s --cwd /r
  rm -f "$d/orca.calls"
  [ "$(ORCA="$d/orca" open_pane --mode split --anchor ANCHOR=term_b --no-wait --cwd /r --cmd 'npm start' --title app)" = \
    "PANE=term_split KEY=tab_1:leaf_6 READY=skipped" ] &&
    grep -q '^terminal split --terminal term_b ' "$d/orca.calls" ||
    { echo "fail open-anchor-prefix: $(cat "$d/orca.calls" 2>/dev/null)"; exit 1; }
  n=$((n + 1))
  if ( ORCA="$d/orca" open_pane --mode split --anchor ANCHOR= --no-wait --cwd /r --cmd 'npm start' --title app ) 2>/dev/null; then
    echo "fail open-anchor-empty: accepted bare ANCHOR="; exit 1
  fi
  n=$((n + 1))
  rm -rf "$d"
  [ "$n" -gt 0 ] || { echo "self-check: no fixtures in $fx"; exit 1; }
  echo "self-check: ok ($n filters)"
}

case "${1:-}" in
  open) shift; open_pane "$@" ;;
  pick) shift; pick_quota "$@" ;;
  send) shift; send_prompt "$@" ;;
  wait) shift; wait_turn "$@" ;;
  exec) shift; exec_muse "$@" ;;
  watchdog) shift; watchdog "$@" ;;
  find) shift; find_pane "$@" ;;
  anchor) shift; anchor_pane "$@" ;;
  --self-check) self_check ;;
  *) awk 'NR > 1 { if (/^#/) print; else exit }' "$0" >&2; exit 64 ;;   # the header comment
esac
