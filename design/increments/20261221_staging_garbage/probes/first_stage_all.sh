# Every row of first_stage.jl at 4 and 300 faces, one fresh process each, from the tree $1.
cd "$1"
for faces in 4 300; do for route in harness device; do
  for args in "false false" "true false" "false true"; do
    JULIA_LOAD_PATH="@" julia --project=test --startup-file=no /Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/probes/first_stage.jl $faces $route $args 2>&1 | tail -1
  done; done; done
