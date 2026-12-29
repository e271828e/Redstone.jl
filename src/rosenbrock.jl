# The implicit backend (§10.2), the Rosenbrock stepper that `Rodas5P` binds to, and its
# linear algebra. The seam, the error test, the control and the starting estimate are
# `stepper.jl`'s, and the Jacobian `jacobian.jl`'s.

# Design: §10.2, §14.10, D-594, D-595.
"""
The stepper of the Rosenbrock method `A`, with the flow `ẋ₀` at the attempt's start, its
derivative `ẋₜ` in time, and the `system` that the stages solve, factored with `pivots`.
"""
struct RosenbrockStepper{A,T,S,J<:StateJacobian{T}} <: RungeKuttaStepper{A,T,S}
    x₀::Vector{T}
    ẋ₀::Vector{T}
    ẋₜ::Vector{T}
    k::NTuple{S,Vector{T}}
    xnext::Vector{T}
    control::StepController
    jacobian::J
    system::Matrix{Float64}
    pivots::Vector{Int}
end
function bind_stepper(algorithm::Rodas5P, deployment::Deployment, executor::Executor{T}) where {T}
    buffer() = zero(executor.xbuf)
    n_x = length(executor.xbuf)
    jacobian = StateJacobian(deployment, executor)
    RosenbrockStepper{Rodas5P,T,8,typeof(jacobian)}(buffer(), buffer(), buffer(), ntuple(_ -> buffer(), Val(8)),
        buffer(), StepController(algorithm.reltol, algorithm.abstol, Inf, 0.0), jacobian,
        zeros(n_x, n_x), zeros(Int, n_x))
end

start_point(stepper::RosenbrockStepper) = (stepper.x₀, stepper.ẋ₀)

# Design: §10.2, §13.4, §14.10, D-594, D-596, D-598.
# The first stage's evaluation comes before the Jacobian, so a throw on the values alone is
# framed as the stage's. A start with no finite derivative, or a system with no solution,
# is rejected before a stage could evaluate the model at a state that is not finite.
@generated function attempt!(stepper::RosenbrockStepper{A,T,S}, model::Model, h) where {A,T,S}
    (; γ, c, a, g, c_t, b) = _tableau(A)
    stages = Expr[]
    for s in 1:S::Int
        s == 1 || push!(stages, _combined(:x, a[s], 1), :(clock.t = t + $(c[s]) * h), :(evaluate!(model)))
        flow = s == 1 ? :ẋ₀ : :ẋ
        coupled = s == 1 ? :($flow[i]) : :($flow[i] + h⁻¹ * $(_stage_sum(g[s])))
        c_t[s] == 0 || (coupled = :($coupled + $(c_t[s]) * h * ẋₜ[i]))
        push!(stages, quote
            @inbounds for i in eachindex(x)
                k[$s][i] = $coupled
            end
            _solve!(k[$s], system, pivots)
        end)
    end
    quote
        (; x₀, ẋ₀, ẋₜ, k, xnext, jacobian, system, pivots) = stepper
        (; clock, cursor) = model.executor
        x, ẋ = model.executor.xbuf, model.executor.ẋbuf
        t, h⁻¹ = clock.t, inv(_seconds(h))
        copyto!(x₀, x)
        evaluate!(model); copyto!(ẋ₀, ẋ)
        if !all(isfinite, ẋ₀)
            xnext .= x₀ .+ h .* ẋ₀
            return _decide!(stepper, _seconds(h), Inf, cursor.attempt)
        end
        # not `_phase!`, which would clear the attempt
        cursor.phase, cursor.index = :jacobian, 0
        _zero_nonfinite!(model, state_jacobian!(jacobian, model.executor))
        _time_derivative!(stepper, model, t, _seconds(h))
        cursor.phase, cursor.index = :integrate, 1
        singular = _factorize!(_system!(system, jacobian.matrix, inv(_seconds(h) * $γ)), pivots)
        if singular > 0
            copyto!(xnext, x₀)
            xnext[singular] = NaN
            return _decide!(stepper, _seconds(h), Inf, cursor.attempt)
        end
        $(stages...)
        $(_combined(:xnext, b, 1))
        _decide!(stepper, _seconds(h), _scaled_error(stepper, 1.0), cursor.attempt)
    end
end

# Design: §10.2, D-594.
# Every bundle holds `t`, so nothing says whether a stage reads it, and the difference is
# exactly zero where none does. Its length balances the flow's curvature in time against
# the rounding of the clock, and never passes the attempt's end.
"""
Write the flow's derivative in time at the attempt's start into `stepper.ẋₜ`, by one
difference, or zero where the clock resolves none.
"""
function _time_derivative!((; ẋ₀, ẋₜ)::RosenbrockStepper, model::Model, t, h::Float64)
    executor = model.executor
    t_start = _seconds(t)
    δ = t_start + min(h, sqrt(h * eps(max(abs(t_start), h)))) - t_start
    if δ > 0
        executor.clock.t = t + δ
        evaluate!(model)
        ẋₜ .= (executor.ẋbuf .- ẋ₀) ./ δ
    else
        fill!(ẋₜ, 0)
    end
    nothing
end

# Design: §10.2, D-597.
# `norm(v)·v` at rest gives `0·Inf`, though its slope is zero.
"""Put zero for each partial of `matrix` that is not finite, and report its row's state."""
function _zero_nonfinite!(model::Model, matrix::Matrix{Float64})
    @inbounds for index in eachindex(matrix)
        isfinite(matrix[index]) && continue
        _report_partial!(model, mod1(index, size(matrix, 1)), matrix[index])
        matrix[index] = 0.0
    end
    nothing
end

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
function _system!(system::Matrix{Float64}, J::Matrix{Float64}, diagonal::Float64)
    @inbounds @simd for i in eachindex(system)
        system[i] = -J[i]
    end
    @inbounds for i in axes(system, 1)
        system[i, i] += diagonal
    end
    system
end

"""
Factor `system` in place by partial pivoting, the row swaps in `pivots`, and return 0, or
the first column with no usable pivot.
"""
function _factorize!(system::Matrix{Float64}, pivots::Vector{Int})
    n = size(system, 1)
    @inbounds for j in 1:n
        pivot, largest = j, abs(system[j, j])
        for i in j+1:n
            size_i = abs(system[i, j])
            size_i > largest && ((pivot, largest) = (i, size_i))
        end
        pivots[j] = pivot
        # zero, subnormal, infinite and `NaN` pivots alike
        reciprocal = inv(system[pivot, j])
        isfinite(reciprocal) && isfinite(largest) || return j
        if pivot != j
            for col in 1:n
                system[j, col], system[pivot, col] = system[pivot, col], system[j, col]
            end
        end
        @simd for i in j+1:n
            system[i, j] *= reciprocal
        end
        for col in j+1:n
            factor = system[j, col]
            @simd for i in j+1:n
                system[i, col] = muladd(-factor, system[i, j], system[i, col])
            end
        end
    end
    0
end

"""Solve the factored `system` for `rhs`, of any scalar, in place."""
function _solve!(rhs::Vector, system::Matrix{Float64}, pivots::Vector{Int})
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
