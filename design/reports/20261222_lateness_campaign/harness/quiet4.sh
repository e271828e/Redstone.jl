#!/bin/sh
# quiet.sh <out-dir>: display off, a wait for the session's drawing to stop, the campaign, display on.
H="$(cd "$(dirname "$0")" && pwd)"
date > "$H/../results/times4.txt"
pmset displaysleepnow; sleep 90
caffeinate -i sh "$H/campaign4.sh" "$1"
date >> "$H/../results/times4.txt"
caffeinate -u -t 2
grep -c '^RESULT' "$1"/*.txt; grep -h '^FAILED' "$1"/*.txt; true
