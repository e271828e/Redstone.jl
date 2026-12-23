#!/bin/sh
# quiet.sh <out-dir> [block ...]: display off, a wait for the session's drawing to stop, the campaign, display on.
H="$(cd "$(dirname "$0")" && pwd)"; O="$1"; mkdir -p "$O"
sh "$H/campaign.sh" plan "$@"
date >> "$O/times.txt"
pmset displaysleepnow; sleep 150
caffeinate -i sh "$H/campaign.sh" run "$@"
date >> "$O/times.txt"
caffeinate -u -t 2
grep -c '^RESULT' "$O"/?.txt; grep -h '^FAILED' "$O"/?.txt; true
