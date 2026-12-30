#!/usr/bin/env bash
# gate.sh — the MECHANICAL layer of the Frostbound test gate.
#
# Runs the headless suite against the COMMITTED state (a git worktree pinned at
# <sha>, never the developer's live tree), sharded across cores, and optionally
# delivers the verdict to a pi-web chat.
#
#   PASS -> mechanical layer only. The JUDGMENT layer (chunk verification with
#   fresh eyes) is an agent's job: the test-gate prompt (subagent mode) or the
#   detached tester (mailbox mode). gate.sh never replaces that.
#
# Usage:
#   tools/gate.sh <sha> <chunk-line> [--lan] [--jobs N] [--deliver <workspace-cwd>]
#
#   <sha>               commit to test (required; usually `git rev-parse --short HEAD` at arm time)
#   <chunk-line>        one line describing the chunk (goes into the report)
#   --lan               also run the two-process LAN pairs (serial, fixed ports —
#                       never while another suite run is active)
#   --jobs N            parallel test workers (default 6; box has 12 cores)
#   --deliver <cwd>     deliver verdict to the live pi-web chat whose cwd == <cwd>:
#                       steer (followup) if the chat is busy, prompt if idle
#
# Outputs:
#   .testloop/gate-<sha>.log        full mechanical report (per-test verdicts, timings)
#   .testloop/verdict-<sha>.txt     one line: PASS|FAIL <n>/<n> <failed tests>
#
# Design notes (verified by probe 12-27):
#   - Persistent worktree at .testloop/worktrees/gate, re-detached to <sha> each
#     run (clean -fd keeps game/.godot across runs; it is gitignored).
#   - game/.godot is rsynced from the main tree first (1.1 GB first time,
#     incremental after) -> warm import ~7 s instead of ~95 s cold.
#   - Each test gets its own XDG_DATA_HOME so user:// config writes (visual
#     settings, sound mute, ...) cannot race between parallel workers.
#   - Light tests run ~3.5 s each; P=6 keeps the suite wall under ~1 min.
set -u

SHA="${1:?usage: gate.sh <sha> <chunk-line> [--lan] [--jobs N] [--deliver <workspace-cwd>]}"
CHUNK="${2:?usage: gate.sh <sha> <chunk-line> [--lan] [--jobs N] [--deliver <workspace-cwd>]}"
shift 2
LAN=0; JOBS=6; DELIVER_CWD=""
while [ $# -gt 0 ]; do
  case "$1" in
    --lan) LAN=1; shift ;;
    --jobs) JOBS="$2"; shift 2 ;;
    --deliver) DELIVER_CWD="$2"; shift 2 ;;
    *) echo "unknown flag: $1" >&2; exit 2 ;;
  esac
done

REPO="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="$HOME/bin/godot"
WT="$REPO/.testloop/worktrees/gate"
LOG="$REPO/.testloop/gate-$SHA.log"
VERDICT="$REPO/.testloop/verdict-$SHA.txt"
RES="$REPO/.testloop/gate-res-$SHA"
mkdir -p "$REPO/.testloop" "$RES"
: > "$LOG"; rm -f "$RES"/*.result

exec 9>/tmp/frostbound_gate.lock
flock -n 9 || { echo "another gate run holds the lock" >&2; exit 1; }

log() { echo "$*" >> "$LOG"; }
log "== gate start $(date -u +%FT%TZ) sha=$SHA jobs=$JOBS lan=$LAN =="
log "chunk: $CHUNK"

# --- pin the worktree at the committed SHA -------------------------------
if [ ! -d "$WT/.git" ] && [ ! -f "$WT/.git" ]; then
  git -C "$REPO" worktree add --detach "$WT" "$SHA" >> "$LOG" 2>&1 || { log "FATAL: worktree add failed"; echo "FAIL worktree-add"; exit 1; }
else
  git -C "$WT" checkout --detach "$SHA" >> "$LOG" 2>&1 || { log "FATAL: checkout failed"; echo "FAIL checkout"; exit 1; }
  git -C "$WT" clean -fd >> "$LOG" 2>&1   # keeps game/.godot (gitignored)
fi
git -C "$WT" rev-parse HEAD >> "$LOG"

# --- warm the import cache, then import incrementally ---------------------
if [ -d "$REPO/game/.godot" ]; then
  rsync -a "$REPO/game/.godot/" "$WT/game/.godot/" >> "$LOG" 2>&1
fi
# Gitignored runtime art the tests load (the ~306 MB GLB sidecar PNGs): a
# worktree is a pure checkout, so copy them in. The ignore is deliberate
# (public cloners regenerate via run_buildings3d.sh) — do not un-ignore.
if [ -d "$REPO/game/art/models3d" ]; then
  rsync -a --include='*/' --include='*_Image_*.png' --exclude='*' \
    "$REPO/game/art/models3d/" "$WT/game/art/models3d/" >> "$LOG" 2>&1
fi
$GODOT --headless --path "$WT/game" --import >> "$LOG" 2>&1
log "import exit=$?"

# --- boot smoke: the main scene boots clean for 300 frames ------------------
# Unit tests never load main.tscn; boot-time errors (broken autoload, failed
# resource load) would pass the suite unnoticed. Error-line grep only — rc can
# stay 0 while SCRIPT ERRORs print (headless trap, game/README.md).
BOOT_LOG="$RES/boot.log"
BOOT_XDG="$(mktemp -d /tmp/gate_boot.XXXXXX)"
XDG_DATA_HOME="$BOOT_XDG" \
  timeout 60 "$GODOT" --headless --path "$WT/game" --quit-after 300 res://scenes/main.tscn \
  > "$BOOT_LOG" 2>&1
BOOT_RC=$?
rm -rf "$BOOT_XDG"
BOOT_ERRS="$(grep -cE 'SCRIPT ERROR|Failed loading resource|Can.t load dependency|^ERROR:' "$BOOT_LOG")"
log "boot smoke: rc=$BOOT_RC error-lines=$BOOT_ERRS"
if [ "$BOOT_RC" -ne 0 ] || [ "$BOOT_ERRS" -ne 0 ]; then
  BOOT_OK=0
else
  BOOT_OK=1
fi

# --- test list comes from the COMMITTED run_suite.sh (no drift) -----------
TESTS_FILE="$RES/tests.txt"
awk '/^TESTS=\(/{f=1} f{print} f&&/\)$/{exit}' "$WT/tools/run_suite.sh" \
  | sed 's/^TESTS=(//; s/)$//' | tr -s ' \n' '  ' | tr ' ' '\n' | grep -v '^$' > "$TESTS_FILE"
log "tests: $(wc -l < "$TESTS_FILE") (from committed run_suite.sh)"

# --- run tests in parallel, isolated config per test ----------------------
export GODOT WT RES
run_one() {
  local t="$1" xdg rc verdict
  xdg="$(mktemp -d /tmp/gate_xdg.XXXXXX)"
  XDG_DATA_HOME="$xdg" timeout 120 "$GODOT" --headless --path "$WT/game" "res://tests/$t.tscn" \
    > "$RES/$t.log" 2>&1
  rc=$?
  rm -rf "$xdg"
  if [ $rc -eq 124 ]; then verdict="TIMEOUT(120s)"
  else verdict="$(grep -E 'TEST (PASS|FAIL)' "$RES/$t.log" | tail -1)"; [ -n "$verdict" ] || verdict="no-verdict-line"; fi
  printf 'rc=%s | %s' "$rc" "$verdict" > "$RES/$t.result"
}
export -f run_one

START_NS="$(date +%s%N)"
xargs -a "$TESTS_FILE" -P "$JOBS" -I{} bash -c 'run_one "$@"' _ {}
ELAPSED=$(( ($(date +%s%N) - START_NS) / 100000000 ))

OKN=0 FAILN=0; FAILED=""
if [ "$BOOT_OK" = "1" ]; then OKN=$((OKN+1)); else FAILN=$((FAILN+1)); FAILED="$FAILED boot-smoke"; fi
log "== suite results =="
while read -r t; do
  r="$(cat "$RES/$t.result" 2>/dev/null || echo 'rc=1 | missing-result')"
  rc="${r%% |*}"; rc="${rc#rc=}"; verdict="${r#* | }"
  printf '%-24s %s\n' "$t" "$r" >> "$LOG"
  if [ "$rc" = "0" ]; then OKN=$((OKN+1)); else FAILN=$((FAILN+1)); FAILED="$FAILED $t"; fi
done < "$TESTS_FILE"

# --- optional LAN pairs (serial, fixed ports) ------------------------------
if [ "$LAN" = "1" ]; then
  log "== ENet smoke pair =="
  timeout 60 "$GODOT" --headless --path "$WT/game" res://tests/lan_host.tscn > "$RES/lan_smoke_host.log" 2>&1 &
  SMOKE_HOST=$!
  sleep 2   # TRAP: client must join early (game/README.md)
  timeout 60 "$GODOT" --headless --path "$WT/game" res://tests/lan_client.tscn > "$RES/lan_smoke_client.log" 2>&1
  SMOKE_CLIENT=$?
  wait $SMOKE_HOST; SMOKE_RC=$?
  cat "$RES/lan_smoke_host.log" "$RES/lan_smoke_client.log" >> "$LOG"
  log "smoke pair: host rc=$SMOKE_RC client rc=$SMOKE_CLIENT"
  [ $SMOKE_RC -ne 0 ] || [ $SMOKE_CLIENT -ne 0 ] && { FAILN=$((FAILN+1)); FAILED="$FAILED lan-smoke"; }
  # RPC-set/SCRIPT ERROR scan: Godot checksums @rpc names per build — a renamed
  # RPC or path mismatch surfaces here as SCRIPT ERROR while rc stays 0.
  LAN_ERRS="$(grep -hE 'SCRIPT ERROR|Failed to get path from RPC' "$RES/lan_smoke_host.log" "$RES/lan_smoke_client.log" | wc -l)"
  log "smoke pair error-lines=$LAN_ERRS"
  [ "$LAN_ERRS" -eq 0 ] || { FAILN=$((FAILN+1)); FAILED="$FAILED lan-smoke-err"; }

  log "== LAN arena pair =="
  timeout 90 "$GODOT" --headless --path "$WT/game" res://tests/lan_host_game.tscn -- --clients 1 > "$RES/lan_arena_host.log" 2>&1 &
  HOST_PID=$!
  sleep 2
  timeout 90 "$GODOT" --headless --path "$WT/game" res://tests/lan_client_game.tscn -- --side 1 > "$RES/lan_arena_client.log" 2>&1
  CLIENT_RC=$?
  wait $HOST_PID; HOST_RC=$?
  cat "$RES/lan_arena_host.log" "$RES/lan_arena_client.log" >> "$LOG"
  log "arena pair: host rc=$HOST_RC client rc=$CLIENT_RC"
  [ $HOST_RC -ne 0 ] || [ $CLIENT_RC -ne 0 ] && { FAILN=$((FAILN+1)); FAILED="$FAILED lan-arena"; }
  LAN_ERRS="$(grep -hE 'SCRIPT ERROR|Failed to get path from RPC' "$RES/lan_arena_host.log" "$RES/lan_arena_client.log" | wc -l)"
  log "arena pair error-lines=$LAN_ERRS"
  [ "$LAN_ERRS" -eq 0 ] || { FAILN=$((FAILN+1)); FAILED="$FAILED lan-arena-err"; }
fi

# --- verdict ----------------------------------------------------------------
TOTAL=$((OKN+FAILN))
if [ "$FAILN" -eq 0 ]; then VERDICT_STR="PASS $OKN/$TOTAL"; else VERDICT_STR="FAIL $OKN/$TOTAL failed:$FAILED"; fi
echo "$VERDICT_STR" > "$VERDICT"
log "== VERDICT: $VERDICT_STR (${ELAPSED} ms suite) =="
echo "$VERDICT_STR"
echo "report: $LOG"

# --- optional delivery to a pi-web chat ------------------------------------
if [ -n "$DELIVER_CWD" ]; then
  # shellcheck disable=SC1090
  . $HOME/pi-web/token.env
  BRIDGE="http://127.0.0.1:8771"
  CHAT_JSON="$(curl -sS -H "Authorization: Bearer $PI_WEB_TOKEN" "$BRIDGE/api/chats")"
  CID="$(printf '%s' "$CHAT_JSON" | python3 -c '
import json,sys
for c in json.load(sys.stdin).get("chats",[]):
    if c.get("cwd")==sys.argv[1]:
        print(c.get("chat_id","")); break' "$DELIVER_CWD")"
  BUSY="$(printf '%s' "$CHAT_JSON" | python3 -c '
import json,sys
for c in json.load(sys.stdin).get("chats",[]):
    if c.get("cwd")==sys.argv[1]:
        print("1" if c.get("busy") else "0"); break' "$DELIVER_CWD")"
  if [ -z "$CID" ]; then
    log "deliver: no live chat with cwd $DELIVER_CWD — verdict only in $VERDICT"
  else
    MSG="GATE MECHANICAL VERDICT for $SHA: $VERDICT_STR. Chunk: $CHUNK. Full log: .testloop/gate-$SHA.log. On FAIL: fix only the listed defects, re-commit, re-run tools/gate.sh. Judgment-layer chunk verification still owed (test-gate prompt)."
    if [ "$BUSY" = "1" ]; then
      curl -sS -H "Authorization: Bearer $PI_WEB_TOKEN" -H 'Content-Type: application/json' \
        -X POST "$BRIDGE/api/chats/$CID/followup" \
        --data-binary "$(python3 -c 'import json,sys; print(json.dumps({"message": sys.argv[1]}))' "$MSG")" \
        >> "$LOG" 2>&1
      log "deliver: steered busy chat $CID"
    else
      curl -sS -o /dev/null --max-time 8 -H "Authorization: Bearer $PI_WEB_TOKEN" -H 'Content-Type: application/json' \
        -X POST "$BRIDGE/api/chats/$CID/prompt" \
        --data-binary "$(python3 -c 'import json,sys; print(json.dumps({"message": sys.argv[1]}))' "$MSG")" \
        >> "$LOG" 2>&1
      log "deliver: prompted idle chat $CID"
    fi
  fi
fi

# --- keep per-test logs, drop result scratch -------------------------------
rm -f "$RES"/*.result "$RES"/tests.txt
log "== gate done $(date -u +%FT%TZ) =="