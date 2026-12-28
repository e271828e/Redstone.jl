#!/bin/sh
# one.sh <out-file> <where> <root> <lead> <load> <rep>
C="$(cd "$(dirname "$0")" && pwd)"; O="$1"; shift
T=auto; [ "$1" = int2 ] && T=auto,2
j0=$(pgrep -x julia | wc -l | tr -d ' ')
res=$(DUMP="$C/out/$1-$2-$3-$4-$5.f32" perl -e 'alarm 120; exec @ARGV' julia -t $T --startup-file=no --project="$C/wt" "$C/place3.jl" "$@" 2>&1 | tail -3)
j1=$(pgrep -x julia | wc -l | tr -d ' ')
echo "$res others=$j0/$j1 at=$(date +%H:%M:%S)" >> "$O"
