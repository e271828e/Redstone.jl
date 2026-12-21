# Applies each mutant alone to the worktree, runs the two pins in a fresh process, restores the file.
# julia --startup-file=no mutants.jl [M1 M2 ...]
const T = normpath(joinpath(@__DIR__, "..", "wt"))
const PINS = joinpath(@__DIR__, "run_pins.jl")
const DEVICE_DISCARD = "        precompile(_discard_staged!, (typeof(_handle(entry).writer), DiagCell, Int))\n"
const HARNESS_DISCARD = "    precompile(_discard_staged!, (typeof(plane.harness), DiagCell, Int))\n"
const FEED_THUNK = "        precompile(record.thunk, (typeof(trc),))\n"
const THUNK = "        precompile(thunk, ())\n"
ms = [
 ("M0 baseline", "src/trace.jl", "", ""),
 ("M1 no discard compile at all", "src/trace.jl", "    for entry in plane.roster\n" * DEVICE_DISCARD * "    end\n" * HARNESS_DISCARD, ""),
 ("M2 no device writer's discard", "src/trace.jl", DEVICE_DISCARD, ""),
 ("M3 no harness writer's discard", "src/trace.jl", HARNESS_DISCARD, ""),
 ("M4 the first device's discard alone", "src/trace.jl", DEVICE_DISCARD, DEVICE_DISCARD * "        break\n"),
 ("M5 the first device's drain alone", "src/roster.jl", THUNK, "        i == 1 && precompile(thunk, ())\n"),
 ("M6 the first recorded writer's thunk alone", "src/trace.jl", FEED_THUNK, FEED_THUNK * "        break\n"),
 ("M7 no device drains at a replay door", "src/roster.jl", THUNK, "        inherited_count == 0 && precompile(thunk, ())\n"),
 ("M8 no precompile of a device writer's drain", "src/roster.jl", THUNK, ""),
 ("M9 no precompile of the harness writer's drain", "src/roster.jl", "    precompile(plane.harness_drain, ())\n", ""),
 ("M10 no call of _precompile_feed", "src/sim.jl", "    feed === nothing || _precompile_feed(feed, sim.data_plane, run_trace)\n", ""),
]
sel = isempty(ARGS) ? ms : filter(m -> first(split(m[1])) in ARGS, ms)
for (name, file, old, new) in sel
    f = joinpath(T, file); src = read(f, String)
    old == "" || count(old, src) == 1 || error("$name: $(count(old, src)) matches")
    old == "" || write(f, replace(src, old => new))
    out = IOBuffer()
    try
        run(pipeline(ignorestatus(setenv(`julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test $PINS`, merge(ENV, Dict("JULIA_LOAD_PATH"=>"@")); dir = T)); stdout = out, stderr = out))
    finally
        write(f, src)
    end
    println("== ", name)
    for l in split(String(take!(out)), '\n')
        occursin(r"Test Failed|Evaluated|Error During|^pins|ERROR: LoadError", l) && println("   ", l)
    end
    flush(stdout)
end
