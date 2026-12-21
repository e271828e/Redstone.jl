# One mutant per run of its test file under the gate's flags; each source is
# restored from its content before the run.
import subprocess, pathlib, sys
root = pathlib.Path("/Users/miguel/.julia/dev/Redstone.jl")
out_dir = pathlib.Path("/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/fix")
mutants = [
    ("f1_no_assert", "src/dataplane.jl", "convert(declared, value)::declared", "convert(declared, value)", "dataplane"),
    ("empty_stage_merges", "src/dataplane.jl", "    isempty(writes) && return nothing\n", "", "dataplane"),
    ("pending_tries", "src/devices.jl", "        _wait_pending!(cell) || return false\n", "        _try_pending!(cell) || return false\n", "dataplane"),
    ("reader_no_take", "src/devices.jl",
     "        _wait_pending!(cell) || return false\n        address = _cell_address(cell)\n        staged = unsafe_load(address + bit_at) != 0x00\n        staged && destination != C_NULL && unsafe_copyto!(destination, address + value_at, value_size)\n        _leave!(cell, CELL_PENDING)\n",
     "        unsafe_load(_cell_address(cell)) == CELL_EMPTY && return false\n        address = _cell_address(cell)\n        staged = unsafe_load(address + bit_at) != 0x00\n        staged && destination != C_NULL && unsafe_copyto!(destination, address + value_at, value_size)\n",
     "dataplane"),
    ("door_tries", "src/sim.jl", "(_wait_pending!(cell) && _leave!(cell, CELL_EMPTY); nothing)", "(_try_pending!(cell) && _leave!(cell, CELL_EMPTY); nothing)", "dataplane"),
    ("no_workload_stage", "src/precompile.jl", '    stage!(sim, "disturbance" => 0.1)\n', "", "precompile"),
    ("no_precompile_stmt", "src/precompile.jl", "precompile(stage_writes!, (Writer, Tuple{Pair{String,Float64}}, ClaimIndex, DiagCell, String, Nothing))\n", "", "precompile"),
]
cmd = ["julia", "-t", "auto", "--startup-file=no", "--check-bounds=yes", "--warn-overwrite=yes",
       "--depwarn=yes", "--project=test", "test/runtests.jl"]
env = dict(__import__("os").environ, JULIA_LOAD_PATH="@")
summary = []
only = {"f1_no_assert", "no_workload_stage", "no_precompile_stmt"}
for name, rel, old, new, testfile in [m for m in mutants if m[0] in only]:
    path = root / rel
    original = path.read_text()
    assert original.count(old) == 1, (name, original.count(old))
    path.write_text(original.replace(old, new))
    try:
        log = out_dir / f"mut2_{name}.out"
        with open(log, "w") as fh:
            rc = subprocess.run(cmd + [testfile], cwd=root, env=env, stdout=fh, stderr=subprocess.STDOUT, timeout=1500).returncode
    finally:
        path.write_text(original)
    summary.append(f"{name}: exit {rc}")
    print(summary[-1], flush=True)
print(subprocess.run(["git", "status", "--short"], cwd=root, capture_output=True, text=True).stdout)
