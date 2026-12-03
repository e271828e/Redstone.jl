#!/bin/zsh
# run_wires.sh <snapshot> <tag> <wires> <sizes...>: one traced process per size.
S=$(cd "$(dirname "$0")/.." && pwd); snap=$1; tag=$2; wires=$3; shift 3
for n in "$@"; do
  log=$S/probes/wires_${tag}_${wires}_$n.log
  FLEET=$n WIRES=$wires julia --startup-file=no -t 1 --trace-compile=stderr --trace-compile-timing --project=$S/$snap/examples $S/probes/first_build_wires.jl 2> $log | tail -1
  awk '/^MARK first/{f=1;next} /^MARK second/{f=0} f' $log | python3 -c '
import sys,re
tot=0; n=0; rt=0; rn=0; top=[]
for line in sys.stdin:
    m=re.match(r"#=\s+([0-9.]+) ms =# precompile\(Tuple\{(.{0,90})", line)
    if not m: continue
    t=float(m.group(1)); tot+=t; n+=1
    if ":a1, :a2" in line or ":a1,)" in line: rt+=t; rn+=1; top.append((t,m.group(2)))
print(f"    first build compiles {n} methods in {tot/1000:.2f} s; {rn} name the root, {rt/1000:.2f} s")
for t,s in sorted(top,reverse=True)[:5]: print(f"      {t:8.1f} ms  {s}")
'
done
