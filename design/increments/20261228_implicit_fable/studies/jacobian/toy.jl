# A toy fixed-step backend on the seam, linearly implicit Euler with source A or B, to exercise the notice and the cursor
# inside the run loop. `held` is the refresh policy: :always, or :notice, the held copy only after a raised flag.
import Redstone: AbstractStepper, AbstractAlgorithm, bind_stepper, propose, proposes, attempt!, discontinuity!, start_point,
    end_point, checkpoint_stepper, restore_stepper!, reset_stepper!, StepError, NoHooks, StepHooks, step_start!, settled!
@kwdef struct Toy <: AbstractAlgorithm
    source::Symbol = :A
    held::Symbol = :always
    hooks::Tuple = (:notice, :restore, :reset)      # what raises the flag
    audit::Bool = false
end
mutable struct ToyStepper <: AbstractStepper
    const alg::Toy
    const x₀::Vector{Float64}; const k::Vector{Float64}; const xnext::Vector{Float64}; const f₀::Vector{Float64}
    const J::Matrix{Float64}; const W::Matrix{Float64}
    plan::Union{Nothing,LiftPlan}
    dirty::Bool
    stale::Vector{Tuple{Float64,String}}
    refreshes::Int; attempts::Int
end
# the seam hands a backend the scalar and the count alone, so the plan is attached once the model exists
bind_stepper(alg::Toy, ::Type{Float64}, n::Int) =
    ToyStepper(alg, zeros(n), zeros(n), zeros(n), zeros(n), zeros(n, n), zeros(n, n), nothing, true, Tuple{Float64,String}[], 0, 0)
attach!(model) = (model.stepper.plan = LiftPlan(model); model)
proposes(::Toy) = false
propose(::ToyStepper) = nothing
start_point(s::ToyStepper) = (s.x₀, s.k)
end_point(s::ToyStepper) = s.xnext
checkpoint_stepper(::ToyStepper) = nothing
raise!(s, what) = (what in s.alg.hooks && (s.dirty = true); nothing)
discontinuity!(s::ToyStepper) = raise!(s, :notice)
restore_stepper!(s::ToyStepper, ::Any) = raise!(s, :restore)
reset_stepper!(s::ToyStepper) = raise!(s, :reset)
"""The held things at which the scratch and the nominal differ, by name."""
function stale_names(p, structure, outputs)
    out = String[]; dropped(v) = map(Redstone._drop_partials, Redstone._leaf_values(v))
    cell(ex, key) = dropped(Redstone.gather_cell(ex.table, ex.act.layout.addr[key]))
    for face in structure.root_inputs; cell(p.dual, ("", face)) == cell(p.nominal, ("", face)) || push!(out, "root input $face"); end
    for (ci, e) in enumerate(structure.components)
        Redstone._frozen(e.tier, D8) && for n in _ports(outputs.components[ci])
            cell(p.dual, (e.path, n)) == cell(p.nominal, (e.path, n)) || push!(out, "cell $(e.path)/$n")
        end
        p.dual.mstores[ci] === nothing || p.dual.mstores[ci][] == p.nominal.mstores[ci][] || push!(out, "modes of $(e.path)")
    end
    out
end
function attempt!(s::ToyStepper, model::Model, h)
    ex = model.executor; (; x₀, k, xnext, f₀, J, W, alg) = s; n = length(x₀)
    copyto!(x₀, ex.xbuf); s.attempts += 1
    evaluate!(model); copyto!(f₀, ex.ẋbuf)
    if alg.source === :A
        _source_a!(J, s, s.plan, model)
    else
        jacobian_fwd!(J, model, k, xnext)
    end
    copyto!(k, f₀)
    @inbounds for j in 1:n, i in 1:n; W[i, j] = (i == j) - h * J[i, j]; end
    plain_lu_solve!(W, k)
    @inbounds for i in 1:n; xnext[i] = x₀[i] + h * k[i]; end
    true
end
function _source_a!(J, s, p::LiftPlan, model)
    if s.alg.held === :always || s.dirty
        refresh_held!(p); s.dirty = false; s.refreshes += 1
    end
    refresh_state!(p)
    if s.alg.audit
        b = model.deployment.build
        for name in stale_names(p, b.structure, b.outputs); push!(s.stale, (model.executor.clock.t, name)); end
    end
    seeded_passes!(J, p)
    nothing
end
"""Partial-pivot elimination in place with the right-hand side, for the toy only."""
function plain_lu_solve!(A, b)
    n = length(b)
    @inbounds for k in 1:n
        q = k; for i in k+1:n; abs(A[i, k]) > abs(A[q, k]) && (q = i); end
        if q != k; for j in k:n; A[k, j], A[q, j] = A[q, j], A[k, j]; end; b[k], b[q] = b[q], b[k]; end
        for i in k+1:n
            l = A[i, k] / A[k, k]; for j in k+1:n; A[i, j] -= l * A[k, j]; end; b[i] -= l * b[k]
        end
    end
    @inbounds for k in n:-1:1; for j in k+1:n; b[k] -= A[k, j] * b[j]; end; b[k] /= A[k, k]; end
    b
end
