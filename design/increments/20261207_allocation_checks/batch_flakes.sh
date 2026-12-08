#!/bin/zsh
# Six runs of `library` alone under each one-sample form, then three runs under
# each with `library` last in one worker, after files that start device tasks.
p=/Users/miguel/.julia/dev/Redstone.jl-worktrees/allocation_trial_probes
for i in 1 2 3 4 5 6; do
  for form in one base; do $p/run_named.sh alone$i $form - library; done
done
for i in 1 2 3; do
  for form in one base; do $p/run_named.sh after$i $form 1 devices lifecycle trace library; done
done
