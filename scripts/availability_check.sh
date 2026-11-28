#!/usr/bin/env bash
# Probe the site on an interval and report how many requests succeeded.
# Run it in one terminal while you do something disruptive in another
# (load test, stop an instance, run patch.yml) to see what users would see.
#
#   ./scripts/availability_check.sh https://web.example.com 300   # 5 minutes
set -uo pipefail

URL="${1:?usage: $0 <url> [duration_seconds] [interval_seconds]}"
DURATION="${2:-300}"
INTERVAL="${3:-0.5}"

LOG="availability-$(date +%Y%m%d-%H%M%S).log"
total=0; ok=0; failed=0
declare -A servers=()

end=$(( $(date +%s) + DURATION ))
echo "probing $URL for ${DURATION}s every ${INTERVAL}s (log: $LOG)"

while (( $(date +%s) < end )); do
  # -D - dumps headers so we can see which backend answered (X-Served-By)
  resp=$(curl -s -o /dev/null -D - -w 'CODE=%{http_code} TIME=%{time_total}\n' --max-time 5 "$URL/" 2>/dev/null)
  code=$(grep -o 'CODE=[0-9]*' <<<"$resp" | cut -d= -f2)
  t=$(grep -o 'TIME=[0-9.]*' <<<"$resp" | cut -d= -f2)
  server=$(grep -i '^x-served-by:' <<<"$resp" | awk '{print $2}' | tr -d '\r')

  total=$((total + 1))
  if [[ "$code" == "200" ]]; then
    ok=$((ok + 1))
    [[ -n "$server" ]] && servers[$server]=$(( ${servers[$server]:-0} + 1 ))
  else
    failed=$((failed + 1))
    echo "$(date +%T) FAIL code=${code:-timeout}" | tee -a "$LOG"
  fi
  echo "$(date +%T) code=${code:-000} time=${t:-0} server=${server:--}" >> "$LOG"
  sleep "$INTERVAL"
done

echo
echo "requests:  $total"
echo "ok:        $ok"
echo "failed:    $failed"
awk -v ok="$ok" -v total="$total" 'BEGIN { printf "availability: %.3f%%\n", (total ? ok / total * 100 : 0) }'
echo
echo "responses per backend:"
for s in "${!servers[@]}"; do
  printf '  %-12s %s\n' "$s" "${servers[$s]}"
done | sort
