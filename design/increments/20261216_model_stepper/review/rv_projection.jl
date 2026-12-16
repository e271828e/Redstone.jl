# Q4: does a projection at a t* boundary make a just-fired event localize again?
# Records every settled boundary of a bare Model, with and without projection.
#   julia --startup-file=no --project=<tree>/test rv_projection.jl <tree>
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
println("tree ", pathof(Redstone))
struct FreeRotor <: AbstractComponent end      # Rotor's flow, no projection
Redstone.x_init(::FreeRotor) = (r = SVector(-1.0, 0.0),)
Redstone.y_types(::FreeRotor) = (c = Float64,)
Redstone.y_state(::FreeRotor, (; x)) = (c = x.r[1],)
Redstone.x_deriv(::FreeRotor, (; x)) = (r = SVector(-x.r[2], x.r[1]),)
mutable struct Rec{M} <: FrameHooks
    model::M
    t::Vector{Float64}
    n::Vector{Int}
    σ::Vector{Float64}
end
Redstone.frame_top!(::Rec) = false
Redstone.settled!(h::Rec) = (push!(h.t, h.model.exec.clock.t); push!(h.n, modes(h.model, "a").count); push!(h.σ, state(h.model, "src").r[1] + 0.5); false)
for (label, src) in (("Rotor (projected)", Rotor(; ω = 1.0, r₀ = SVector(-1.0, 0.0))),
                     ("FreeRotor (none)", FreeRotor()))
    for (name, algorithm) in (("RK4", RK4()), ("BS3", BS3()))
        rig = Group((; src, a = Stamper(-0.5), b = Stamper(0.3));
                    local_wires = ("src/c" => "a/sig", "src/c" => "b/sig"))
        model = Model(rig; Δt_frame = 1//10, h_min = 1//2^20, algorithm)
        init!(model)
        hooks = Rec(model, Float64[], Int[], Float64[])
        for k in 1:20
            frame!(model, k, hooks)
        end
        off = [t for t in hooks.t if !(t ≈ round(10t) / 10)]
        println(rpad("$label $name", 26), " a: ", modes(model, "a"), " b: ", modes(model, "b"))
        println("   off-grid boundaries: ", off)
        println("   gaps after each: ", [off[i+1] - off[i] for i in 1:length(off)-1])
        for i in eachindex(hooks.t)
            1.0 < hooks.t[i] < 1.1 && println("   boundary t=", hooks.t[i], " a.count=", hooks.n[i], " σ_a after boundary=", hooks.σ[i])
        end
    end
end
