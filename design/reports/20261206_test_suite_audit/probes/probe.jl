# Per-testset probe of the Redstone suite. Run from the repository root under
# the gate's flags:
#
#     julia <flags> --project=test probe.jl <outdir> [file names...]
#
# It records wall, compile and GC time for every testset. Under code coverage
# it also records which `src/` and `ext/` lines each testset is the one to run.
# It edits nothing in the repository.

using Test

const REPO   = pwd()
const OUTDIR = ARGS[1]
const COVER  = Base.JLOptions().code_coverage != 0
const FILES  = ["leaves", "declare", "assembly", "store", "build", "library",
                "executor", "continuous", "discrete", "stepper", "events",
                "localization", "lattices", "adaptive", "dataplane", "roster",
                "bindings", "devices", "log", "trace", "readers", "conditions",
                "trim", "linearize", "diagnostics", "failures", "lifecycle",
                "show", "descriptor", "precompile"]

mkpath(OUTDIR)
include(joinpath(REPO, "test", "RedstoneTests.jl"))

const TIMING = open(joinpath(OUTDIR, "timing.tsv"), "w")
println(TIMING, "id\tdepth\twall_s\tcompile_s\trecompile_s\tgc_s\ttests\tpath")

# ---- coverage snapshots ------------------------------------------------------
# Julia's counters are cumulative. A snapshot is diffed against the last one and
# the lines whose count rose go to the testset that owned the interval.

const SNAP      = joinpath(OUTDIR, "snap.info")
const COUNTS    = Dict{Tuple{Int, Int}, Int}()        # (file id, line) => count
const FILE_IDS  = Dict{String, Int}()
const OWNER_IDS = Dict{String, Int}()
const COVLINES  = COVER ? open(joinpath(OUTDIR, "cov_lines.tsv"), "w") : devnull

tracked(file) = startswith(file, joinpath(REPO, "src")) || startswith(file, joinpath(REPO, "ext"))

function snapshot!(owner::String)
    COVER || return
    ccall(:jl_write_coverage_data, Cvoid, (Cstring,), SNAP)
    owner_id = get!(OWNER_IDS, owner, length(OWNER_IDS) + 1)
    file_id = 0
    for line in eachline(SNAP)
        if startswith(line, "SF:")
            file = line[4:end]
            file_id = tracked(file) ? get!(FILE_IDS, relpath(file, REPO), length(FILE_IDS) + 1) : 0
        elseif file_id != 0 && startswith(line, "DA:")
            a, b = split(SubString(line, 4), ',')
            key = (file_id, parse(Int, a))
            n = parse(Int, b)
            old = get(COUNTS, key, -1)
            old == -1 && (COUNTS[key] = 0; old = 0)
            if n > old
                println(COVLINES, owner_id, '\t', file_id, '\t', key[2])
                COUNTS[key] = n
            end
        end
    end
end

# ---- the testset -------------------------------------------------------------

mutable struct ProbeSet <: Test.AbstractTestSet
    inner::Test.DefaultTestSet
    path::String
    depth::Int
    wall0::UInt64
    compile0::Tuple{UInt64, UInt64}
    gc0::UInt64
end

const NEXT_ID = Ref(0)

function ProbeSet(desc::AbstractString; kwargs...)
    parent = Test.get_testset()
    parent_path = parent isa ProbeSet ? parent.path : "(outside)"
    path = parent isa ProbeSet ? string(parent.path, " / ", desc) : String(desc)
    snapshot!(parent_path)                 # what ran since the last snapshot is the parent's
    ProbeSet(Test.DefaultTestSet(desc; kwargs...), path, Test.get_testset_depth(),
             time_ns(), Base.cumulative_compile_time_ns(), Base.gc_time_ns())
end

Test.record(ts::ProbeSet, result) = Test.record(ts.inner, result)
Test.results(ts::ProbeSet) = Test.results(ts.inner)
Test.get_rng(ts::ProbeSet) = Test.get_rng(ts.inner)
Test.set_rng!(ts::ProbeSet, rng::Test.AbstractRNG) = Test.set_rng!(ts.inner, rng)

function Test.finish(ts::ProbeSet)
    wall = (time_ns() - ts.wall0) / 1e9
    compile, recompile = (Base.cumulative_compile_time_ns() .- ts.compile0) ./ 1e9
    gc = (Base.gc_time_ns() - ts.gc0) / 1e9
    snapshot!(ts.path)
    tc = Test.get_test_counts(ts.inner)
    tests = tc.passes + tc.fails + tc.errors + tc.broken +
            tc.cumulative_passes + tc.cumulative_fails + tc.cumulative_errors + tc.cumulative_broken
    println(TIMING, NEXT_ID[] += 1, '\t', ts.depth, '\t', wall, '\t', compile, '\t', recompile, '\t', gc, '\t', tests, '\t', ts.path)
    ts.depth == 1 && (flush(TIMING); println(stderr, rpad(ts.inner.description, 14), lpad(tests, 6), "  ", round(wall; digits = 1), " s"))
    Test.finish(ts.inner)
end

# ---- the run -----------------------------------------------------------------

Base.cumulative_compile_timing(true)
names = length(ARGS) > 1 ? ARGS[2:end] : FILES

try
    @testset ProbeSet "Redstone" begin
        for name in names
            @testset "$name" begin
                getfield(RedstoneTests, Symbol("test_", name))()
            end
        end
    end
finally
    close(TIMING)
    if COVER
        close(COVLINES)
        write_ids(file, ids) = open(file, "w") do io
            foreach(p -> println(io, p.second, '\t', p.first), sort(collect(ids); by = last))
        end
        write_ids(joinpath(OUTDIR, "cov_owners.tsv"), OWNER_IDS)
        write_ids(joinpath(OUTDIR, "cov_files.tsv"), FILE_IDS)
        open(joinpath(OUTDIR, "cov_instrumented.tsv"), "w") do io      # every line Julia tracks, run or not
            foreach(k -> println(io, k[1], '\t', k[2], '\t', COUNTS[k]), sort(collect(keys(COUNTS))))
        end
        rm(SNAP; force = true)
    end
end
