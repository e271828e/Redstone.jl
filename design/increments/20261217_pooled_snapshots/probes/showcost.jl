# What `show(sim)` pays after a new boundary, compact and text/plain.
#
#   julia --startup-file=no --project=<tree>/test probes/showcost.jl <tree>
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
using Test, StaticArrays
include(joinpath(tree, "test", "utils.jl"))
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
println("tree: ", pathof(Redstone))

struct Wide{N} <: AbstractComponent end
Redstone.x_init(::Wide) = (q = 0.0,)
Redstone.y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
Redstone.y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
Redstone.x_deriv(::Wide, (; x)) = (q = 1.0,)
wide(cells) = (n = cells ÷ 64; Group(NamedTuple{ntuple(i -> Symbol(:w, i), n)}(ntuple(_ -> Wide{64}(), n))))

compact(sim) = sprint(show, sim)
plain(sim) = sprint(show, MIME"text/plain"(), sim)

function measure(label, sim, f; n = 200)
    f(sim); step!(sim); f(sim)
    new_b = Int[]; new_t = Float64[]; old_b = Int[]; old_t = Float64[]
    for _ in 1:n
        step!(sim)                                  # a new boundary
        t0 = time_ns(); f(sim); push!(new_t, (time_ns() - t0) / 1e3)
        step!(sim)
        push!(new_b, @allocated f(sim))
        t0 = time_ns(); f(sim); push!(old_t, (time_ns() - t0) / 1e3)   # same boundary
        push!(old_b, @allocated f(sim))
    end
    med(v) = sort(v)[cld(length(v), 2)]
    println(rpad(label, 34), "new boundary: ", med(new_b), " B, ", round(med(new_t); digits = 2),
            " µs median (min ", round(minimum(new_t); digits = 2), ");  old boundary: ",
            med(old_b), " B, ", round(med(old_t); digits = 2), " µs median")
end

for (name, mk, cond) in (("workload_loop", () -> Redstone.workload_loop(), set(u = (disturbance = 0.0,))),
                         ("wide 2048", () -> wide(2048), nothing), ("wide 10240", () -> wide(10240), nothing))
    sim = Simulation(mk(); Δt_frame = 1//1000)
    attach!(sim, Pad("r"), NoClaim())
    cond === nothing ? init!(sim; log_signals = false, log_status = false) : init!(sim, cond; log_signals = false, log_status = false)
    measure("$name compact show", sim, compact)
    measure("$name text/plain show", sim, plain)
    latest(sim); step!(sim)
    println(rpad("$name latest(sim) new", 34), @allocated(latest(sim)), " B (after a step, first take)")
end
