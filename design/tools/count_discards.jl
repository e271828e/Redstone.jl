# count_discards.jl: how many compiled functions of Redstone each of a list of packages discards.
#
#   julia --startup-file=no design/tools/count_discards.jl [package...]
#
# A package that adds a method to a Base function discards the compiled code that could call it, and a
# session compiles that code again. `test_precompile.jl` guards the kinds of method already seen. This
# counts beside the packages themselves, at their newest versions, before each release.
#
# The Julia that runs the script is the one it counts under, so `julia +1.14` or a path to a binary
# counts under another. Counts of two versions do not compare. The tool reads the working tree and never
# writes to it. What it downloads and compiles goes to `~/.cache/redstone-discards`, which can be deleted.
# The first run of the whole list took 6 min and 2 GB on an Apple M4. It prints nothing until it ends.
#
# Under each package stand the functions its losses start from, with how many each takes along. Those are
# the calls to look at. A `*` marks a package that discards `LIMIT` functions or more. Smaller losses are
# accepted (`design/rules/code_rules.md`). The tool exits with 1 on a mark or a package it cannot count.

const PACKAGES = ["CSV", "CairoMakie", "ComponentArrays", "ControlSystemsBase", "DataFrames", "Measurements",
    "ModelingToolkit", "NLopt", "OrdinaryDiffEq", "Plots", "Symbolics", "Unitful"]
const LIMIT = 100
const REPO = dirname(dirname(@__DIR__))
const DEPOT = joinpath(get(ENV, "XDG_CACHE_HOME", joinpath(homedir(), ".cache")), "redstone-discards")
const JOBS = 3   # packages at a time, each precompiling on several cores

const INSTALL = """
using Pkg
Pkg.develop(path = ARGS[1])
Pkg.add(ARGS[2])
"""

# Runs in a fresh process. Its last line is the package's version and count, those above it the starts.
const COUNT = raw"""
using Redstone
pkgdir(Redstone) == ARGS[1] || error("counting $(pkgdir(Redstone)), not $(ARGS[1])")
const LOG = ccall(:jl_debug_method_invalidation, Any, (Cint,), 1)
@eval using $(Symbol(ARGS[2]))
ccall(:jl_debug_method_invalidation, Any, (Cint,), 0)

instance(entry) = entry isa Core.CodeInstance ? entry.def : entry
of_redstone(mi) = mi.def isa Method && Base.moduleroot(mi.def.module) === Redstone
spelled(mi) = string("src/", basename(string(mi.def.file)), ":", mi.def.line, " ", mi.def.name)

# The log holds trees of callers, each instance followed by its depth. Any other entry ends a tree.
function losses(log)
    lost, starts = Set{Core.MethodInstance}(), Dict{String, Set{Core.MethodInstance}}()
    start, start_depth = nothing, 0
    i = 1
    while i < length(log)
        mi, depth = instance(log[i]), log[i+1]
        if !(mi isa Core.MethodInstance && depth isa Integer)
            start = nothing
            i += 1
            continue
        end
        depth <= start_depth && (start = nothing)
        if of_redstone(mi)
            start === nothing && ((start, start_depth) = (spelled(mi), depth))
            push!(lost, mi)
            push!(get!(Set{Core.MethodInstance}, starts, start), mi)
        end
        i += 2
    end
    lost, starts
end

lost, starts = losses(LOG)
for (start, taken) in sort!(collect(starts); by = pair -> (-length(pair.second), pair.first))
    println(lpad(length(taken), 8), "  ", start)
end
println(pkgversion(getfield(Main, Symbol(ARGS[2]))), " ", length(lost))
"""

# Without `@v#.#`, an environment that failed to resolve cannot fall back on the user's own.
const SETTINGS = ("JULIA_DEPOT_PATH" => join([DEPOT; DEPOT_PATH], ':'), "JULIA_LOAD_PATH" => "@:@stdlib",
    "JULIA_PKG_PRECOMPILE_AUTO" => "0")

"""Runs `script` in a fresh process, and returns whether it succeeded and what it printed."""
function run_julia(environment, script, arguments...)
    julia = joinpath(Sys.BINDIR, "julia")
    command = addenv(`$julia --startup-file=no --project=$environment -e $script $arguments`, SETTINGS...)
    output, errors = IOBuffer(), IOBuffer()
    process = run(pipeline(ignorestatus(command); stdout = output, stderr = errors))
    success(process), String(take!(output)), String(take!(errors))
end

"""Prints a package's count and returns it, or `nothing` where it has none."""
function count_discards(package, environment, installed, printing)
    succeeded, output, errors = installed
    if succeeded
        succeeded, _, errors = run_julia(environment, "using Pkg; Pkg.precompile(ARGS[1])", package)
    end
    if succeeded
        succeeded, output, errors = run_julia(environment, COUNT, REPO, package)
    end
    @lock printing begin
        if !succeeded
            println(rpad(package, 20), "not counted\n", last(strip(errors), 1500))
            return nothing
        end
        lines = split(chomp(output), '\n')
        version, count = split(lines[end])
        discarded = parse(Int, count)
        println(rpad(package, 20), rpad(version, 10), lpad(count, 5), " discarded", discarded >= LIMIT ? " *" : "")
        foreach(println, lines[1:end-1])
        discarded
    end
end

function main(packages)
    println("Julia ", VERSION, ", ", REPO)
    counts = mktempdir() do folder
        environments = [mkpath(joinpath(folder, package)) for package in packages]
        # One at a time, since they download into one depot.
        installs = [run_julia(environment, INSTALL, REPO, package) for (environment, package) in zip(environments, packages)]
        printing = ReentrantLock()
        asyncmap(job -> count_discards(job..., printing), zip(packages, environments, installs); ntasks = JOBS)
    end
    # Some package always discards something, so this means that the log no longer reads as `losses` expects.
    packages == PACKAGES && all(==(0), counts) && error("no package discards anything, so check the log's layout")
    exit(any(count -> count === nothing || count >= LIMIT, counts))
end

main(isempty(ARGS) ? PACKAGES : ARGS)
