#!/usr/bin/env bash
# Simulated traffic spike: ramps up concurrency with `hey` while
# availability_check.sh measures what a normal user would experience.
#
#   go install github.com/rakyll/hey@latest     (or: sudo apt install hey)
#   ./scripts/load_test.sh https://web.example.com
set -euo pipefail

URL="${1:?usage: $0 <url>}"
STEP_SECONDS="${STEP_SECONDS:-60}"
STEPS=(10 50 100 200 100 10)   # concurrent workers per step

command -v hey >/dev/null || { echo "install hey first: go install github.com/rakyll/hey@latest"; exit 1; }

DIR="$(cd "$(dirname "$0")" && pwd)"
RESULTS="loadtest-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$RESULTS"

total_time=$(( STEP_SECONDS * ${#STEPS[@]} + 10 ))
"$DIR/availability_check.sh" "$URL" "$total_time" 0.5 > "$RESULTS/availability.txt" 2>&1 &
CHECK_PID=$!

for c in "${STEPS[@]}"; do
  echo "--- ${c} concurrent workers for ${STEP_SECONDS}s"
  hey -z "${STEP_SECONDS}s" -c "$c" "$URL/" > "$RESULTS/hey-c${c}.txt"
  grep -E 'Requests/sec|Average|99%|Status code' -A0 "$RESULTS/hey-c${c}.txt" | sed 's/^/    /'
  grep -A5 'Status code distribution' "$RESULTS/hey-c${c}.txt" | tail -n +2 | sed 's/^/    /'
done

wait "$CHECK_PID"
echo
echo "=== availability during the test ==="
tail -n 15 "$RESULTS/availability.txt"
echo
echo "full results in $RESULTS/"
