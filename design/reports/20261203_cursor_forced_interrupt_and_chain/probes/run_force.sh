#!/bin/zsh
# run_force.sh <variant> <pattern> : one forced interrupt, one RESULT block.
cd "$(dirname "$0")"
pidfile=$(mktemp ./pid.XXXXXX); rm -f $pidfile
julia --startup-file=no -t 1 --project=$REDSTONE force_sigint.jl $1 $2 $pidfile 2>&1 | grep -v -E "world age|^WARNING: (Detected|both|using)|^$" &
while [ ! -s $pidfile ]; do /bin/sleep 0.2; done
/bin/sleep 1.5
pid=$(cat $pidfile)
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do kill -INT $pid 2>/dev/null; /bin/sleep 0.03; done
wait
rm -f $pidfile
