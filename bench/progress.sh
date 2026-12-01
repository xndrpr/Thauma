#!/bin/bash
# Live benchmark progress. Refreshes every 10 s; Ctrl-C to quit.
#   bench/progress.sh
cd "$(dirname "$0")"
while true; do
  clear
  echo "Thauma benchmark progress · $(date '+%H:%M:%S')"
  for dir in results results-v2 results-mine results-research50; do
    [ -d "$dir/answers" ] || continue
    case "$dir" in
      results-mine) total=$(python3 -c 'import json;print(len(json.load(open("questions-mine.json"))))' 2>/dev/null) ; name="Benchmark 2 (your 50 questions)";;
      results-research50) total=50; name="Public 50-question benchmark";;
      results-v2) total=12; name="Bake-off (12 questions, improved search)";;
      *) total=12; name="Benchmark 1 (12 questions)";;
    esac
    echo; echo "■ $name"
    for m in "$dir"/answers/*/; do
      n=$(ls "$m"*.json 2>/dev/null | wc -l | tr -d ' ')
      bar=$(printf '%*s' $((n * 30 / total)) '' | tr ' ' '#')
      printf "  %-40s %3s/%-3s %-30s\n" "$(basename "$m")" "$n" "$total" "$bar"
    done
    g=$(ls "$dir"/grades/*.json 2>/dev/null | wc -l | tr -d ' ')
    [ "$g" -gt 0 ] && printf "  %-40s %3s/%-3s\n" "graded" "$g" "$total"
  done
  echo
  echo "■ Running now"
  ps -axo command | grep -E "[Pp]ython[^ ]* .*bench/(run|grade)\.py" | grep -v grep \
    | sed -E 's|.*bench/(run\|grade)\.py|\1|; s|--questions [^ ]*||; s|--results bench/||; s|--models ||' | cut -c1-90 | sed 's/^/  job: /'
  ollama ps 2>/dev/null | tail -n +2 | awk '{print "  loaded in Ollama: " $1 " (" $3 " " $4 ")"}'
  echo
  echo "■ Latest answers"
  for log in results-v2-local.log results-mine-local.log; do
    [ -f "$log" ] && tail -2 "$log" | sed "s/^/  /"
  done
  sleep 10
done
