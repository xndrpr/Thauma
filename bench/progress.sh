#!/bin/bash
# Live, plain-language view of the tuning loop. Refreshes every 10 s; Ctrl-C to quit.
#   bench/progress.sh
cd "$(dirname "$0")"
while true; do
  out=$(python3 -I progress.py 2>&1)
  clear
  echo "$out"
  sleep 10
done
