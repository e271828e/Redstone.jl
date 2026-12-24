#!/bin/sh
# campaign.sh plan|run|smoke <out-dir> [block ...]   the quiet campaign, one run at a time. quiet.sh calls `run`.
#   plan   prints each block's runs and length, and runs nothing.
#   run    runs the named blocks, or all of them in order. A run whose RESULT line is in <out-dir> is skipped, so a
#          stopped campaign resumes with the same command. `touch <out-dir>/STOP` ends it after the run in progress.
#   smoke  one short run a row, repeat 1 alone, into <out-dir>.
# Rows labelled `<row>@<tree>` of one block and one repeat run back to back, so only they compare.
#   base is 4d330e95 and new is 8a91641b, streamline with both fixes of the paced run, the two accepted API commits and the ports of section 9 of its report. Block A ran before them,
#   on 141cd280 and a `fix` tree that this copy does not hold, so run blocks B to F here.
H="$(cd "$(dirname "$0")" && pwd)"; T="$(dirname "$H")"; MODE="$1"; D="$2"; shift 2
[ $# -gt 0 ] || set -- A B C D E F
OVER=${OVER:-7}                       # seconds a run costs beside its measured length
mkdir -p "$D/frames"; rm -f "$D/STOP"
WS=$(pgrep -x WindowServer | head -1)
one() { # tree label key=value...   block and i from the caller
  tree=$1; label=$2@$1; shift 2
  secs=20; for a in "$@"; do case $a in seconds=*) secs=${a#seconds=};; esac; done
  runs=$((runs + 1)); total=$((total + secs + OVER))
  [ "$MODE" = plan ] && return
  O="$D/$block.txt"; key="label=$label rep=$i"
  grep -q "^DONE $key\$" "$O" 2>/dev/null && return
  if [ -e "$D/STOP" ]; then echo "stopped before $block $key"; exit 0; fi
  short=; [ "$MODE" = smoke ] && short="seconds=${SMOKE_S:-2} event_at=1 late_s=1"
  others=$(ps -Ao pcpu=,comm= -r | head -4 | awk '{n=split($2,p,"/"); printf "%s:%s ", p[n], $1}')
  echo "ENV $(date +%H:%M:%S) load=$(sysctl -n vm.loadavg | awk '{print $2}') windowserver=$(ps -o pcpu= -p "$WS" | tr -d ' ') idle_s=$(ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {printf "%d", $NF/1000000000; exit}') julias=$(pgrep -x julia | wc -l | tr -d ' ') top=$others $key" >> "$O"
  # a key given twice takes its last value, so the smoke's length wins
  res=$("$H/rt4.sh" "$T/$tree" cells=10240 hz=1000 label="$label" dump="$D/frames/$block-$label-$i.csv" "$@" $short 2>&1)
  echo "$res" >> "$O"
  if echo "$res" | grep -q '^RESULT'; then echo "DONE $key" >> "$O"; else echo "FAILED $block $key" | tee -a "$O"; fi
}
both() { one base "$@"; one new "$@"; }                 # the row speaks about the tree
turns() { if [ $((i % 2)) = 1 ]; then both "$@"; else one new "$@"; one base "$@"; fi; }   # the trees take turns to go first
three() { one base "$@"; one new "$@"; one fix "$@"; }  # and about the remedy
reps() { [ "$MODE" = smoke ] && echo 1 || seq "$1"; }
B5="busy=0.5 iters=12300"; B65="busy=0.65 iters=15990"; B8="busy=0.8 iters=19680"
A() { for i in $(reps 3); do                             # the owner's question: the old rows and first uses, tree by tree
  both none log=off device=none $B5 seconds=20
  both gui_log log=on device=gui $B5 seconds=20
  both gui_small log=small device=gui $B8 seconds=20
  both hil log=off device=hil $B8 seconds=60
  three sig4 log=off device=sig4 $B8 seconds=60
  three event log=off device=none $B8 seconds=20 event=bool
  three event_loc log=off device=none $B8 seconds=20 event=localized
  three cold log=off device=none $B5 seconds=5 cold=on
done; }
B() { for i in $(reps 3); do                             # what the rewrite touched and the old campaign lacked
  both hil40 log=off device=hil40 $B8 seconds=60
  both bs3 log=off device=none alg=bs3 $B8 seconds=20
  both small_log log=small device=none $B8 seconds=20
  both small_model cells=64 small=300 log=small device=hil $B8 seconds=20
  both events40 log=off device=none events=40 event=bool event_at=0.05 $B8 seconds=20
done; }
C() { for i in $(reps 10); do                            # r1 and r2's schedule: the churn device
  both b80_today log=off device=gui+churn $B8 seconds=20
  one new b80_1MB log=off device=gui+churn $B8 seconds=20 sched=1000000
  [ "$i" -le 3 ] || continue
  both b50_today log=off device=gui+churn $B5 seconds=20
  one new b50_4MB log=off device=gui+churn $B5 seconds=20 sched=4000000
  one new b50_1MB log=off device=gui+churn $B5 seconds=20 sched=1000000
  both b65_today log=off device=gui+churn $B65 seconds=20
  one new b65_4MB log=off device=gui+churn $B65 seconds=20 sched=4000000
  one new b65_1MB log=off device=gui+churn $B65 seconds=20 sched=1000000
  one new b80_4MB log=off device=gui+churn $B8 seconds=20 sched=4000000
  one new b80_1MB_nofit log=off device=gui+churn $B8 seconds=20 sched=1000000 sched_fit=off
done; }
D() { for n in 6 0 20; do for i in $(reps 3); do         # r1's wake
  both l${n}_today log=off device=wake load=$n $B5 seconds=10
  for way in try poll none; do one new l${n}_$way log=off device=wake wake=$way load=$n $B5 seconds=10; done
  if [ $n = 6 ]; then for way in today none; do
    one new l6_${way}_spawn log=off device=wake wake=$way load=6 $B5 seconds=10 spawn=on
    RT_JULIA_FLAGS="-t 4"; export RT_JULIA_FLAGS
    one new l6_${way}_t4 log=off device=wake wake=$way load=6 $B5 seconds=10; unset RT_JULIA_FLAGS
  done; fi
done; done; }
E() { for i in $(reps 5); do                             # r2 to r4: where the loop's task runs
  both p6_today_off log=off device=wake load=6 $B5 seconds=10 prio=on
  both p6_today_on log=off device=wake load=6 $B5 seconds=10 prio=on spawn=on
  for way in poll none; do for sp in off on; do
    one new p6_${way}_$sp log=off device=wake wake=$way load=6 $B5 seconds=10 prio=on spawn=$sp
  done; done
  one new p6_today_pin log=off device=wake load=6 $B5 seconds=10 prio=on spawn=pin
  for sp in off on; do
    both calm50_$sp log=off device=wake $B5 seconds=10 prio=on spawn=$sp
    both calm80_$sp log=off device=wake $B8 seconds=10 prio=on spawn=$sp
  done
  [ "$i" -le 3 ] || continue
  one new p0_spawn log=off device=wake load=0 $B5 seconds=10 prio=on spawn=on
  one new p6_none_pin log=off device=wake wake=none load=6 $B5 seconds=10 prio=on spawn=pin
done; }
F() { for i in $(reps 10); do                            # r1's hot stager, the longest
  both hot log=off device=hot $B8 seconds=60
  both alone log=off device=none sink=on $B8 seconds=60
  one new spin log=off device=spin sink=on $B8 seconds=60
done; }
G() { for i in $(reps 10); do                            # more repeats of block B's bs3, one of whose runs on new was late
  turns bs3_more log=off device=none alg=bs3 $B8 seconds=20
done; }
H() { for i in $(reps 10); do                            # more repeats of block C's b80_today, whose late frames leaned against new
  turns b80_more log=off device=gui+churn $B8 seconds=20
done; }
I() { for i in $(reps 10); do                            # more repeats of block D's l6_today, whose late frames leaned against new
  turns l6_more log=off device=wake load=6 $B5 seconds=10
done; }
all=0
if [ "$MODE" = plan ]; then
  for block in "$@"; do runs=0; total=0; $block; all=$((all + total)); echo "block $block: $runs runs, $((total / 60)) min, ends at $((all / 60)) min"; done
  exit 0
fi
for block in "$@"; do runs=0; total=0; echo "$(date +%H:%M:%S) block $block"; $block; done
echo "$(date +%H:%M:%S) finished"
