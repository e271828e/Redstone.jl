# Bytes a paced, deviceless, whole-table-logged run allocates per frame, and who.
#   julia -t auto --startup-file=no --project=<tree>/test alloc.jl <tree> [cells] [hz] [seconds] [log_max]
# Prints the run's allocated bytes and collections over the measured run!, then, if
# anything allocated, a Profile.Allocs sample of the sites (sample_rate 1).
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, JSON, Statistics, Profile
const TREE = ARGS[1]
include(joinpath(TREE, "test", "imports.jl")); include(joinpath(TREE, "test", "fixtures.jl"))
cells = length(ARGS) ≥ 2 ? parse(Int, ARGS[2]) : 10240
hz = length(ARGS) ≥ 3 ? parse(Int, ARGS[3]) : 1000
seconds = length(ARGS) ≥ 4 ? parse(Float64, ARGS[4]) : 2.0
log_max = length(ARGS) ≥ 5 ? parse(Int, ARGS[5]) : 4096

struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)
model(cells) = (n = cells ÷ 64; Group(NamedTuple{ntuple(i -> Symbol(:w, i), n)}(ntuple(_ -> Wide{64}(), n))))

sim = Simulation(model(cells); Δt_frame = 1 // hz)
for log in (true, false)
    init!(sim; log, log_max); run!(sim; t_end = 0.2); init!(sim; log, log_max); run!(sim; pace = 1, t_end = 0.2)
end
for (label, log) in (("log=off", false), ("log=table", true))
    init!(sim; log, log_max)
    GC.gc(); g0 = Base.gc_num()
    bytes = @allocated run!(sim; pace = 1, t_end = seconds)
    d = Base.GC_Diff(Base.gc_num(), g0)
    frames = sim.run.frame
    println("ALLOC ", label, " log_max=", log_max, " cells=", cells, " hz=", hz, " frames=", frames,
            " bytes=", bytes, " B_per_frame=", round(bytes / frames, digits = 2), " gcs=", d.pause,
            " full=", d.full_sweep, " policy=", get(ENV, "REDSTONE_GC_PACING", "unset"))
    if bytes > 0
        init!(sim; log, log_max)
        Profile.Allocs.clear()
        Profile.Allocs.@profile sample_rate = 1 run!(sim; pace = 1, t_end = seconds)
        allocs = Profile.Allocs.fetch().allocs
        sites = Dict{String,Tuple{Int,Int}}()
        for a in allocs
            frame = findfirst(f -> !(f.file in (Symbol("gcutils.jl"), Symbol("boot.jl"))) &&
                                   occursin("Redstone", string(f.file)), a.stacktrace)
            key = string(a.type, " @ ", frame === nothing ? "?" : string(a.stacktrace[frame].func, " ",
                         basename(string(a.stacktrace[frame].file)), ":", a.stacktrace[frame].line))
            n, b = get(sites, key, (0, 0)); sites[key] = (n + 1, b + a.size)
        end
        for (k, (n, b)) in sort(collect(sites); by = x -> -x[2][2])[1:min(end, 15)]
            println("  ", n, " allocs ", b, " B  ", k)
        end
    end
end
