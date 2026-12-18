#!/bin/zsh
# Ten fresh processes a tree, alternating base and prototype.
#   probes/firstuse.sh <table_type dir> [trees...] > probes/firstuse.out
dir=$1
trees=(${@[2,-1]}); (( $#trees )) || trees=(base wt)
for i in {1..10}; do
    for tree in $trees; do
        perl -e 'alarm 600; exec @ARGV' julia --startup-file=no --project=$dir/$tree $dir/probes/firstuse.jl $dir/$tree 2>&1 | tail -1
    done
done
