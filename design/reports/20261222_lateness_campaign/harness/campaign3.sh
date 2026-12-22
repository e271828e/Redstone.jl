#!/bin/sh
# campaign3.sh <out-dir>: the third pass, one run at a time. quiet.sh calls it.
H="$(cd "$(dirname "$0")" && pwd)"; W="$(dirname "$H")/wt"; D="$1"; mkdir -p "$D/frames"
WS=$(pgrep -x WindowServer | head -1); GH=$(pgrep -x ghostty | head -1)
one() { # block label key=value...
  block=$1; label=$2; shift 2; O="$D/$block.txt"
  others=$(ps -Ao pcpu=,comm= -r | head -4 | awk '{n=split($2,p,"/"); printf "%s:%s ", p[n], $1}')
  echo "ENV $(date +%H:%M:%S) load=$(sysctl -n vm.loadavg | awk '{print $2}') windowserver=$(ps -o pcpu= -p $WS | tr -d ' ') ghostty=$(ps -o pcpu= -p $GH | tr -d ' ') idle_s=$(ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {printf "%d", $NF/1000000000; exit}') julias=$(pgrep -x julia | wc -l | tr -d ' ') top=$others $label rep=$i" >> "$O"
  res=$("$H/rt3.sh" "$W" cells=10240 hz=1000 label="$label" dump="$D/frames/$block-$label-$i.csv" "$@" 2>&1)
  echo "$res" >> "$O"; echo "$res" | grep -q '^RESULT' || echo "FAILED $label rep=$i" >> "$O"
}
B5="busy=0.5 iters=12300"; B65="busy=0.65 iters=15990"; B8="busy=0.8 iters=19680"
for i in 1 2 3 4 5; do                                               # the loop's thread and the wake, 6 busy processes
  for way in today poll none; do for sp in off on; do
    one place ${way}_$sp log=off device=wake wake=$way load=6 $B5 seconds=10 prio=on spawn=$sp
  done; done
  one place today_pin log=off device=wake load=6 $B5 seconds=10 prio=on spawn=pin
done
