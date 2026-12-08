#!/bin/zsh
# The worker count's runs. The gate at four and six workers twice, at five and
# eight once; the routing table's first row at four and eight; then the audit's
# timing probe in one process, in the audit's file order.
p=/Users/miguel/.julia/dev/Redstone.jl-worktrees/worker_count_probes
export JULIA_LOAD_PATH="@"
J=(julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test)
row=(build descriptor show assembly diagnostics leaves declare)
for run in a4:4 a6:6 a5:5 a8:8 b4:4 b6:6; do
  REDSTONE_TEST_WORKERS=${run#*:} $p/sampled.sh gate_${run%:*} $J test/runtests.jl
done
for n in 4 8; do REDSTONE_TEST_WORKERS=$n $p/sampled.sh row_$n $J test/runtests.jl $row; done
$p/sampled.sh timing $J $p/probe.jl $p/timing leaves declare assembly store build \
  library library_junctions library_sources library_continuous library_linear \
  library_discontinuities library_discrete library_controllers \
  executor continuous discrete stepper events localization lattices adaptive dataplane \
  roster bindings devices log trace readers conditions trim linearize diagnostics \
  failures lifecycle show descriptor precompile
