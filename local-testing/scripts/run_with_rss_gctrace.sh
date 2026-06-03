#!/usr/bin/env bash
# Normal GC, with GODEBUG=gctrace=1 to capture GC frequency.
# Writes <label>.csv (RSS samples), <label>.log (k6 stdout), <label>.gc (gctrace).
set -euo pipefail

bin=$1
script=$2
label=$3

csv="${label}.csv"
log="${label}.log"
gc="${label}.gc"
: > "$csv"; : > "$log"; : > "$gc"
echo "elapsed_s,rss_mb" > "$csv"

GODEBUG=gctrace=1 "$bin" run --summary-mode=disabled "$script" >"$log" 2>"$gc" &
pid=$!

start=$(date +%s.%N)
while kill -0 "$pid" 2>/dev/null; do
  rss_kb=$(ps -o rss= -p "$pid" 2>/dev/null | tr -d ' ' || true)
  if [ -n "$rss_kb" ]; then
    now=$(date +%s.%N)
    elapsed=$(awk "BEGIN{printf \"%.3f\", $now - $start}")
    rss_mb=$(awk "BEGIN{printf \"%.2f\", $rss_kb/1024}")
    printf "%s,%s\n" "$elapsed" "$rss_mb" >> "$csv"
  fi
  sleep 0.1
done

wait "$pid" || true
gcs=$(grep -c '^gc ' "$gc" || echo 0)
echo "[$label] done — peak RSS: $(awk -F, 'NR>1 && $2>m{m=$2} END{printf "%.1f MiB", m}' "$csv"), GC cycles: $gcs"
