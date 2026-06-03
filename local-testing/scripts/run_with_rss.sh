#!/usr/bin/env bash
# Usage: run_with_rss.sh <k6-binary> <script> <label>
# Writes <label>.csv (elapsed_s,rss_mb) and <label>.log (k6 stdout/stderr).

set -euo pipefail

bin=$1
script=$2
label=$3

csv="${label}.csv"
log="${label}.log"
: > "$csv"
: > "$log"
echo "elapsed_s,rss_mb" > "$csv"

"$bin" run --summary-mode=disabled "$script" >"$log" 2>&1 &
pid=$!

start=$(date +%s.%N)
# poll every 100 ms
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
