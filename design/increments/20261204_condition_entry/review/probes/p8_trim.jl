# A framed iterate inside trim!: does it leave the simulation and the report as a
# failed trim leaves them? Compare with a stage throw at a later iterate (StepError).
module P8
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/common.jl")
struct TGuard{T} <: FieldVector{2,T}
    a::T
    b::T
    function TGuard{T}(a, b) where {T}
        a < 0 && throw(DomainError(a, "no negative a"))
        new{T}(a, b)
    end
end
probe_value(::Type{TGuard{Float64}}) = TGuard{Float64}(1.0, 0.0)
struct TDrift{P} <: AbstractComponent end
x_init(::TDrift) = (x = 1.0,)
u_types(::TDrift{P}) where {P} = (k = P,)
y_types(::TDrift) = (y = Float64,)
y_state(::TDrift, (; x)) = (y = x.x,)
x_deriv(::TDrift, (; x, u)) = (x = u.k[2] - u.k[1] * x.x,)
# the same model, the stage throwing where the conversion would
struct TDriftThrow <: AbstractComponent end
x_init(::TDriftThrow) = (x = 1.0,)
u_types(::TDriftThrow) = (k = SVector{2,Float64},)
y_types(::TDriftThrow) = (y = Float64,)
y_state(::TDriftThrow, (; x)) = (y = x.x,)
x_deriv(::TDriftThrow, (; x, u)) = (u.k[1] < 0 && throw(DomainError(u.k[1], "stage refuses")); (x = u.k[2] - u.k[1] * x.x,))

problem(P) = TrimProblem(; guess = (a = 0.5,), lower = (a = -Inf,), upper = (a = Inf,),
                         condition = d -> set(u = (in = SVector(d.a, 1.0),)),
                         reads = reads(ẋ = get_deriv("c", :x)), residuals = (r, d) -> (rate = r.ẋ - 2.0,),
                         tolerances = (rate = 1e-9,))
for (label, comp) in (("conversion frame", TDrift{TGuard{Float64}}()), ("stage throw", TDriftThrow()))
    for initialized in (false, true)
        sim = Simulation(fed(comp, :k); Δt_frame = 1//10)
        initialized && (init!(sim, set(u = (in = SVector(0.5, 0.0),))); step!(sim; frames = 2))
        before_life = lifecycle(sim)
        before = initialized ? checkpoint(sim) : nothing
        err = failure(() -> trim!(sim, problem(nothing); baseline = set(u = (in = SVector(0.5, 0.0),))))
        after = initialized ? checkpoint(sim) : nothing
        same_cp = initialized ? (repr(before) == repr(after) &&
                                 signal(sim, "", :in) == SVector(0.5, 0.0)) : missing
        println(rpad("$label init=$initialized", 32), " err=", err === nothing ? "none" : describe(err),
                " | lifecycle ", before_life, "→", lifecycle(sim), " | state same: ", same_cp)
    end
end
end
