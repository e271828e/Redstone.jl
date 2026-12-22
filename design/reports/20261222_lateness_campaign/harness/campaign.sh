#!/bin/sh
# campaign.sh <out-dir>: the four blocks in turn, one run at a time. quiet.sh calls it.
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
for i in 1 2 3; do                                                   # 1. lateness on the tip
  one tip none log=off device=none $B5 seconds=20
  one tip gui_log log=on device=gui $B5 seconds=20
  one tip gui_small log=small device=gui $B8 seconds=20
  one tip hil log=off device=hil $B8 seconds=60
done
for i in 1 2 3 4 5 6 7 8 9 10; do                                    # 3. the hot stager's stall
  one hot hot log=off device=hot $B8 seconds=60
  one hot alone log=off device=none sink=on $B8 seconds=60
  one hot spin log=off device=spin sink=on $B8 seconds=60
done
for i in 1 2 3; do                                                   # 4. a scheduled collection
  one sched b50_today log=off device=gui+churn $B5 seconds=20
  one sched b50_4MB log=off device=gui+churn $B5 seconds=20 sched=4000000
  one sched b50_1MB log=off device=gui+churn $B5 seconds=20 sched=1000000
  one sched b65_today log=off device=gui+churn $B65 seconds=20
  one sched b65_4MB log=off device=gui+churn $B65 seconds=20 sched=4000000
  one sched b65_1MB log=off device=gui+churn $B65 seconds=20 sched=1000000
  one sched b80_today log=off device=gui+churn $B8 seconds=20
  one sched b80_4MB log=off device=gui+churn $B8 seconds=20 sched=4000000
  one sched b80_1MB log=off device=gui+churn $B8 seconds=20 sched=1000000
  one sched b80_1MB_nofit log=off device=gui+churn $B8 seconds=20 sched=1000000 sched_fit=off
done
for n in 0 6 20; do for i in 1 2 3; do                               # 2. waking the devices
  for way in today try poll none; do one wake l${n}_$way log=off device=wake wake=$way load=$n $B5 seconds=10; done
  if [ $n = 6 ]; then for way in today none; do
    one wake l6_${way}_spawn log=off device=wake wake=$way load=6 $B5 seconds=10 spawn=on
    ( export RT_JULIA_FLAGS="-t 4"; one wake l6_${way}_t4 log=off device=wake wake=$way load=6 $B5 seconds=10 )
  done; fi
done; done
