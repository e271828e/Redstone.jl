#!/bin/sh
# matrix.sh <repo> <label> <seconds> : the shared matrix at 10240 cells, one RESULT line per run
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$1"; LABEL="$2"; SECONDS_="$3"; shift 3
while read -r cfg; do
  [ -z "$cfg" ] && continue
  "$HERE/rt.sh" "$REPO" cells=10240 seconds="$SECONDS_" label="$LABEL" $cfg "$@"
done <<'CFG'
hz=1000 log=off device=none
hz=1000 log=off device=gui
hz=1000 log=off device=gui+churn
hz=1000 log=on device=gui
hz=1000 log=small device=gui
hz=250 log=off device=gui+churn
hz=250 log=on device=gui
hz=250 log=small device=gui
CFG
