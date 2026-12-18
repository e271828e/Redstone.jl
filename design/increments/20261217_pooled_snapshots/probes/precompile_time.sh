#!/bin/zsh
# The package's precompile time, three forced compiles a tree, alternating.
#   probes/precompile_time.sh <table_type dir> > probes/precompile_time.out
dir=$1
for i in {1..${2:-3}}; do
    for tree in base wt; do
        perl -e 'alarm 600; exec @ARGV' julia --startup-file=no --project=$dir/$tree -e \
            't = @elapsed Base.compilecache(Base.identify_package("Redstone")); println(ARGS[1], " ", round(t; digits = 1))' $tree 2>&1 | tail -1
    done
done
