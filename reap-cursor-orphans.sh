#!/usr/bin/env bash
# Reap orphaned Cursor Private Worker processes (cursor-agent … worker start).
#
# Safe kill rules (all must hold):
#   1. cmdline contains cursor-agent + "worker start"
#   2. parent is systemd --user (or PID 1) — detached orphan
#   3. process is NOT in the process tree of a live Cursor / electron main
#
# Live workers parented by Cursor's electron utility process are left alone.
set -euo pipefail

DRY_RUN=0
VERBOSE=0
FORCE_KILL_AFTER_SEC=3

usage() {
  cat <<'EOF'
Usage: reap-cursor-orphans.sh [--dry-run] [--verbose] [--force-after N]

  --dry-run       Print what would be killed; do not signal
  --verbose       Log kept processes too
  --force-after N Seconds to wait after SIGTERM before SIGKILL (default: 3)
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY_RUN=1; shift ;;
    --verbose|-v) VERBOSE=1; shift ;;
    --force-after)
      FORCE_KILL_AFTER_SEC="${2:?}"
      shift 2
      ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown arg: $1" >&2; usage >&2; exit 2 ;;
  esac
done

log() { printf '%s %s\n' "$(date -Is)" "$*"; }

# Print all PIDs in trees rooted at live Cursor main processes.
collect_live_cursor_tree() {
  local roots=()
  local r
  while read -r r; do
    [[ -n "$r" ]] && roots+=("$r")
  done < <(pgrep -f '/usr/share/cursor/resources/app/cursor\.mjs' 2>/dev/null || true)

  if ((${#roots[@]} == 0)); then
    while read -r r; do
      [[ -n "$r" ]] && roots+=("$r")
    done < <(pgrep -x cursor 2>/dev/null || true)
  fi

  ((${#roots[@]} == 0)) && return 0

  local -A seen=()
  local queue=("${roots[@]}")
  local i=0 pid c
  while ((i < ${#queue[@]})); do
    pid="${queue[i++]}"
    [[ -n "${seen[$pid]+x}" ]] && continue
    seen[$pid]=1
    printf '%s\n' "$pid"
    while read -r c; do
      [[ -n "$c" ]] || continue
      queue+=("$c")
    done < <(ps --ppid "$pid" -o pid= 2>/dev/null | tr -d ' ')
  done
}

is_systemd_user_or_init() {
  local ppid="$1"
  [[ "$ppid" == "1" ]] && return 0
  local args
  args=$(ps -p "$ppid" -o args= 2>/dev/null || true)
  [[ "$args" == *"/systemd --user"* || "$args" == *"systemd --user"* ]]
}

worker_dir_of() {
  local pid="$1"
  tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null \
    | grep -oE -- '--worker-dir [^ ]+' \
    | head -1 \
    || true
}

mapfile -t LIVE_PIDS < <(collect_live_cursor_tree | sort -u)
declare -A LIVE=()
for pid in "${LIVE_PIDS[@]:-}"; do
  [[ -n "$pid" ]] && LIVE[$pid]=1
done

killed=0
kept=0

while read -r pid ppid; do
  [[ -n "${pid:-}" ]] || continue
  [[ -r "/proc/$pid/cmdline" ]] || continue

  cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
  [[ "$cmdline" == *cursor-agent* && "$cmdline" == *"worker start"* ]] || continue

  wdir=$(worker_dir_of "$pid")
  wdir=${wdir:-unknown}

  if [[ -n "${LIVE[$pid]+x}" ]]; then
    kept=$((kept + 1))
    [[ "$VERBOSE" -eq 1 ]] && log "KEEP live-tree pid=$pid ppid=$ppid $wdir"
    continue
  fi

  if ! is_systemd_user_or_init "$ppid"; then
    kept=$((kept + 1))
    [[ "$VERBOSE" -eq 1 ]] && log "KEEP non-orphan pid=$pid ppid=$ppid $wdir"
    continue
  fi

  rss_kb=$(ps -p "$pid" -o rss= 2>/dev/null | tr -d ' ' || echo 0)
  rss_mb=$(( ${rss_kb:-0} / 1024 ))

  if [[ "$DRY_RUN" -eq 1 ]]; then
    log "DRY-RUN would kill pid=$pid rss=${rss_mb}MB $wdir"
    killed=$((killed + 1))
    continue
  fi

  log "TERM orphan pid=$pid rss=${rss_mb}MB $wdir"
  kill -TERM "$pid" 2>/dev/null || true
  killed=$((killed + 1))

  (
    sleep "$FORCE_KILL_AFTER_SEC"
    if kill -0 "$pid" 2>/dev/null; then
      log "KILL stubborn pid=$pid"
      kill -KILL "$pid" 2>/dev/null || true
    fi
  ) &

done < <(ps -eo pid=,ppid= --no-headers)

wait || true

if [[ "$DRY_RUN" -eq 0 ]]; then
  live_socks=$(
    ps -eo args= \
      | grep -oE '/tmp/cursor-agent-worker-[a-f0-9]+\.sock' \
      | sort -u \
      || true
  )
  shopt -s nullglob
  for sock in /tmp/cursor-agent-worker-*.sock; do
    if ! printf '%s\n' "$live_socks" | grep -qx "$sock"; then
      rm -f "$sock"
      [[ "$VERBOSE" -eq 1 ]] && log "rm stale $sock"
    fi
  done
  shopt -u nullglob
fi

log "done killed_or_dry=$killed kept=$kept"
exit 0
