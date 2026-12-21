#!/bin/zsh
# run.sh <tree> <probe> [args]: a probe in a fresh process against one tree copy.
P=${0:A:h}    # the folder that holds the probes and the tree copies
tree=$1; probe=$2; shift 2
cd $P/tree_$tree && exec julia --project=test --startup-file=no $P/$probe "$@"
