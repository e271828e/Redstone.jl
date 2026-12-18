#!/bin/zsh
# Per-model first use, ten fresh processes a tree, alternating.
#   probes/firstuse_multi.sh <table_type dir> [trees...] > probes/firstuse_multi.out
dir=$1
trees=(${@[2,-1]}); (( $#trees )) || trees=(base wt)
for i in {1..10}; do
    for tree in $trees; do
        julia --startup-file=no --project=$dir/$tree $dir/probes/firstuse_multi.jl $dir/$tree 2>&1 | tail -1
    done
done
