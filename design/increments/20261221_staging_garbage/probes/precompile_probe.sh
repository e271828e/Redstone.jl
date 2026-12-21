# precompile_probe.sh <out>: the package's precompile time and the first `stage!`
# at 4 and 300 faces, harness and device routes, without and with the workload's
# staging lines, two cycles. Fresh processes, --startup-file=no, default flags.
P=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/probes
WT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/wt
OUT="$1"; : > "$OUT"
cd "$WT"
for cycle in 1 2; do for state in without with; do
  cp "$P/precompile_variants/$state.jl" src/precompile.jl
  echo "LOAD $(sysctl -n vm.loadavg) cycle=$cycle state=$state" >> "$OUT"
  JULIA_LOAD_PATH="@" julia --project=test --startup-file=no -e 't = @elapsed (using Redstone); println("precompile and load: ", round(t; digits = 1), " s")' 2>&1 | tail -1 >> "$OUT"
  JULIA_LOAD_PATH="@" julia --project=test --startup-file=no -e 't = @elapsed (using Redstone); println("load alone: ", round(t; digits = 2), " s")' 2>&1 | tail -1 >> "$OUT"
  for faces in 4 300; do for route in harness device; do
    JULIA_LOAD_PATH="@" julia --project=test --startup-file=no "$P/first_stage.jl" $faces $route false false 2>&1 | tail -1 >> "$OUT"
  done; done
done; done
cp "$P/precompile_variants/without.jl" src/precompile.jl
