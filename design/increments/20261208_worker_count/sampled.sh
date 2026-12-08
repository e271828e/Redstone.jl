#!/bin/zsh
# Runs a command in the worktree `worker_count` and samples, every 5 s, each
# Julia process's resident memory and the system's. Usage: sampled.sh <tag> <command>...
p=/Users/miguel/.julia/dev/Redstone.jl-worktrees/worker_count_probes
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/worker_count
tag=$1; shift
start=$(date +%s)
"$@" > $p/$tag.log 2>&1 &
driver=$!
# One `sys` line a sample: load, free, inactive, speculative and compressor
# pages, swap in MB, and the CPU of every process that is not the run's. One
# line a Julia process: its role, pid, resident KB and CPU.
while kill -0 $driver 2>/dev/null; do
  t=$(( $(date +%s) - start ))
  procs=$(ps -axo pid=,ppid=,rss=,pcpu=,comm=)
  vm=$(vm_stat)
  page() { echo $vm | awk -v k="$1" -F: '$1 == k { gsub(/[ .]/, "", $2); print $2 }'; }
  swap=$(sysctl -n vm.swapusage | awk '{ print $6 }' | tr -d M)
  other=$(echo $procs | awk -v d=$driver '$1 != d && $2 != d { s += $4 } END { printf "%.0f", s }')
  echo "$t\tsys\t$(sysctl -n vm.loadavg | awk '{ print $2 }')\t$(page 'Pages free')\t$(page 'Pages inactive')\t$(page 'Pages speculative')\t$(page 'Pages occupied by compressor')\t$swap\t$other"
  echo $procs | awk -v t=$t -v d=$driver '$5 ~ /julia/ { role = $1 == d ? "driver" : $2 == d ? "worker" : "foreign"; print t "\t" role "\t" $1 "\t" $3 "\t" $4 }'
  sleep 5
done > $p/$tag.mem
wait $driver
echo "$tag exit=$? wall=$(( $(date +%s) - start ))s $(rg 'Redstone:' $p/$tag.log)" >> $p/runs.txt
