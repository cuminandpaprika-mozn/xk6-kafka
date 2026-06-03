#!/usr/bin/env bash
# Same as run_with_rss.sh but with GOGC=off to make the allocation
# churn directly visible as RSS growth (otherwise Go's GC keeps RSS flat
# and the only observable signal would be GC frequency / CPU).
set -euo pipefail

bin=$1
script=$2
label=$3

csv="${label}.csv"
log="${label}.log"
: > "$csv"
: > "$log"
echo "elapsed_s,rss_mb" > "$csv"

GOGC=off "$bin" run --summary-mode=disabled "$script" >"$log" 2>&1 &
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
echo "[$label] done — peak RSS: $(awk -F, 'NR>1 && $2>m{m=$2} END{printf "%.1f MiB", m}' "$csv")"
