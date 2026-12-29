# The implicit backend (§10.2), the Rosenbrock stepper that `Rodas5P` binds to, and its
# linear algebra. The seam, the error test, the control and the starting estimate are
# `stepper.jl`'s, and the Jacobian `jacobian.jl`'s.

# Design: §10.2, §14.10, D-594, D-595.
"""
The stepper of the Rosenbrock method `A`, with the flow `ẋ₀` at the attempt's start, its
derivatives there, and the `system` that the stages solve, factored with `pivots`.
"""
struct RosenbrockStepper{A,T,S,J<:FlowJacobian{T}} <: RungeKuttaStepper{A,T,S}
    x₀::Vector{T}
    ẋ₀::Vector{T}
    k::NTuple{S,Vector{T}}
    xnext::Vector{T}
    control::StepController
    jacobian::J
    system::Matrix{T}
    pivots::Vector{Int}
end
function bind_stepper(algorithm::Rodas5P, deployment::Deployment, executor::Executor{T}) where {T}
    buffer() = zero(executor.xbuf)
    n_x = length(executor.xbuf)
    jacobian = FlowJacobian(deployment, executor)
    RosenbrockStepper{Rodas5P,T,8,typeof(jacobian)}(buffer(), buffer(), ntuple(_ -> buffer(), Val(8)),
        buffer(), StepController(algorithm.reltol, algorithm.abstol, Inf, 0.0), jacobian,
        zeros(T, n_x, n_x), zeros(Int, n_x))
end

start_point(stepper::RosenbrockStepper) = (stepper.x₀, stepper.ẋ₀)

# A pass walks no event, no projection and no tick.
function _compile_chunks!(stepper::RosenbrockStepper)
    (; sweep_1, sweep_2, rhs) = stepper.jacobian.scratch.bodies
    _compile_walks!((sweep_1.interior, sweep_2.interior, rhs.interior))
end

# Design: §10.2, §13.4, §14.10, D-594, D-595, D-596, D-598, D-600.
# The first stage's evaluation comes before the Jacobian, so a throw on the values alone is
# framed as the stage's. `T` ties the model's scalar to the stepper's, or a model of unknown
# type would infer the linear algebra over unknown numbers, whose operators any package extends.
@generated function attempt!(stepper::RosenbrockStepper{A,T,S}, model::Model{T}, h) where {A,T,S}
    (; γ, c, a, g, c_t, b) = _tableau(A)
    stages = Expr[]
    for s in 1:S::Int
        s == 1 || push!(stages, _combined(:x, a[s], 1), :(clock.t = t + $(c[s]) * h), :(evaluate!(model)))
        flow = s == 1 ? :ẋ₀ : :ẋ
        coupled = s == 1 ? :($flow[i]) : :($flow[i] + h⁻¹ * $(_stage_sum(g[s])))
        c_t[s] == 0 || (coupled = :($coupled + $(c_t[s]) * h * by_time[i]))
        push!(stages, quote
            @inbounds for i in eachindex(x)
                k[$s][i] = $coupled
            end
            _solve!(k[$s], system, pivots)
            all(isfinite, k[$s]) || return _reject_nonfinite!(stepper, x, k[$s], h, cursor.attempt)
        end)
    end
    quote
        (; x₀, ẋ₀, k, xnext, jacobian, system, pivots) = stepper
        (; by_state, by_time) = jacobian
        (; clock, cursor) = model.executor
        x, ẋ = model.executor.xbuf, model.executor.ẋbuf
        t, h⁻¹ = clock.t, inv(h)
        copyto!(x₀, x)
        evaluate!(model); copyto!(ẋ₀, ẋ)
        all(isfinite, ẋ₀) || return _reject_nonfinite!(stepper, x₀, ẋ₀, h, cursor.attempt)
        # A retry starts where the attempt before did, and keeps its Jacobian.
        if cursor.attempt ≤ 1
            # not `_phase!`, which would clear the attempt
            cursor.phase, cursor.index = :jacobian, 0
            flow_jacobian!(jacobian, model.executor)
            _zero_nonfinite!(model, by_state)
            _zero_nonfinite!(model, by_time)
            cursor.phase, cursor.index = :integrate, 1
        end
        _factorize!(_system!(system, by_state, inv(h * $γ)), pivots)
        $(stages...)
        $(_combined(:xnext, b, 1))
        _decide!(stepper, _seconds(h), _scaled_error(stepper, 1.0), cursor.attempt)
    end
end

# Design: §10.2, §13.4, D-594.
# No stage then evaluates the model at a state that is not finite. A singular system comes
# here too, by its first stage.
"""
Reject the attempt, whose `stage` from the state `x` is not finite, at the strongest shrink.
Its end takes what is not finite, for the floor's acceptance to refuse.
"""
function _reject_nonfinite!(stepper::RosenbrockStepper, x::Vector, stage::Vector, h, attempt::Int)
    stepper.xnext .= x .+ stage
    _decide!(stepper, _seconds(h), Inf, attempt)
end

# Design: §10.2, D-597.
# `norm(v)·v` at rest gives `0·Inf`, though its slope is zero. The test of the value alone
# makes a run at a `Dual` report what its `Float64` twin does.
"""Put zero for what is not finite in `partials`, a row to a state, and report the row's state."""
function _zero_nonfinite!(model::Model, partials::VecOrMat)
    @inbounds for index in eachindex(partials)
        value = _seconds(partials[index])
        isfinite(value) || _report_partial!(model, mod1(index, size(partials, 1)), value)
        partials[index] = _finite_part(partials[index])
    end
    nothing
end

# At a `Dual` the value can be finite and a partial of it not.
"""`partial` with zero in place of what is not finite in it."""
_finite_part(partial::Float64) = isfinite(partial) ? partial : 0.0
_finite_part(partial::ForwardDiff.Dual{Tag}) where {Tag} =
    isfinite(partial) ?
    ForwardDiff.Dual{Tag}(_finite_part(ForwardDiff.value(partial)),
                          ForwardDiff.Partials(map(_finite_part, ForwardDiff.partials(partial).values))) :
    zero(partial)

# Design: §10.2, §11.8, D-583, D-597.
# One such partial makes `NaN` of others in its row, so a column can blame a state that has
# no part in it, and only the row is named. The attempts of a step are one fault.
@noinline function _report_partial!(model::Model, row::Int, value::Float64)
    _opens_episode!(model.partial_steps, row, model.steps) || return nothing
    (path, leaf) = _state_leaf(model, row)
    report_cell!(model.step_diag, NonfinitePartial(path, leaf, value, _seconds(model.executor.clock.t)))
end

# Design: §10.4, D-594.
# The method's own, of fourth order. The cubic Hermite swings far past a fast state that a
# tick has just moved.
@generated function dense!(stepper::RosenbrockStepper{A}, x̂, ẋ₁, θ::Float64, h′) where {A}
    (d₁, d₂, d₃) = _tableau(A).d
    weights = [:(θ * (1 - θ) * ($(d₁[j]) + θ * ($(d₂[j]) + θ * $(d₃[j])))) for j in eachindex(d₁)]
    terms = [:(w[$j] * k[$j][i]) for j in eachindex(d₁)]
    quote
        (; x₀, k, xnext) = stepper
        w = ($(weights...),)
        @inbounds for i in eachindex(x̂)
            x̂[i] = (1 - θ) * x₀[i] + θ * xnext[i] + $(Expr(:call, :+, terms...))
        end
        nothing
    end
end

# --- the linear algebra -------------------------------------------------------------
# In Julia, since LAPACK's own loses below a hundred states and takes no `Dual`.

"""Write `diagonal·I − J` into `system`, and return it."""
function _system!(system::Matrix{T}, J::Matrix{T}, diagonal) where {T}
    @inbounds @simd for i in eachindex(system)
        system[i] = -J[i]
    end
    @inbounds for i in axes(system, 1)
        system[i, i] += diagonal
    end
    system
end

# Design: §10.2, §14.10, D-598.
# The values alone pick the pivots, so a run at a `Dual` takes its `Float64` twin's. A zero
# pivot leaves solutions that are not finite.
"""Factor `system` in place by partial pivoting, the row swaps in `pivots`."""
function _factorize!(system::Matrix, pivots::Vector{Int})
    n = size(system, 1)
    @inbounds for j in 1:n
        pivot, largest = j, abs(_seconds(system[j, j]))
        for i in j+1:n
            size_i = abs(_seconds(system[i, j]))
            size_i > largest && ((pivot, largest) = (i, size_i))
        end
        pivots[j] = pivot
        if pivot != j
            for col in 1:n
                system[j, col], system[pivot, col] = system[pivot, col], system[j, col]
            end
        end
        reciprocal = inv(system[j, j])
        @simd for i in j+1:n
            system[i, j] *= reciprocal
        end
        for col in j+1:n
            factor = system[j, col]
            iszero(factor) && continue      # most of a model's couplings are absent
            @simd for i in j+1:n
                system[i, col] = muladd(-factor, system[i, j], system[i, col])
            end
        end
    end
    nothing
end

"""Solve the factored `system` for `rhs` in place."""
function _solve!(rhs::Vector{T}, system::Matrix{T}, pivots::Vector{Int}) where {T}
    n = length(rhs)
    @inbounds for j in 1:n
        rhs[j], rhs[pivots[j]] = rhs[pivots[j]], rhs[j]
    end
    @inbounds for j in 1:n
        solved = rhs[j]
        @simd for i in j+1:n
            rhs[i] -= system[i, j] * solved
        end
    end
    @inbounds for j in n:-1:1
        solved = (rhs[j] /= system[j, j])
        @simd for i in 1:j-1
            rhs[i] -= system[i, j] * solved
        end
    end
    nothing
end
