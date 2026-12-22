#!/bin/sh
# quiet.sh <out-dir>: display off, a wait for the session's drawing to stop, the campaign, display on.
H="$(cd "$(dirname "$0")" && pwd)"
date > "$H/../results/times.txt"
pmset displaysleepnow; sleep 150
caffeinate -i sh "$H/campaign.sh" "$1"
date >> "$H/../results/times.txt"
caffeinate -u -t 2
grep -c '^RESULT' "$1"/*.txt; grep -h '^FAILED' "$1"/*.txt
