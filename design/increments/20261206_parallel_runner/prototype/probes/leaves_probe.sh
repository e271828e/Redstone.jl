#!/bin/bash
cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/parallel_runner_probes
G="-t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test"
{ uptime; ps -axo command | grep '[b]in/julia' | wc -l
  echo "== driver leaves"; /usr/bin/time -p env JULIA_LOAD_PATH="@" julia $G test/runtests.jl leaves 2>&1 | tail -7
  echo "== runonly leaves (today's path)"; /usr/bin/time -p env JULIA_LOAD_PATH="@" julia $G -e 'include("test/RedstoneTests.jl"); RedstoneTests.runonly("leaves")' 2>&1 | tail -6
} > $P/leaves_probe.txt 2>&1
