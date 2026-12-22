# The trim service: the problem, the backend seam, the in-house
# Levenberg–Marquardt and the report. The scratch models come from model.jl's
# `_scratch`, `_establish_frozen!` and `_hosted`, which linearize.jl shares,
# and the compiled reader from readers.jl. The simulation's method is sim.jl's.
# Design: §9.2, §14.4, §14.7, §14.8, D-066, D-213, D-319.

# --- the problem (§14.7) --------------------------------------------------------

# Design: §9.5, §14.4, §14.7, §14.8, §14.9, D-262.
"""
    TrimProblem(; guess, lower, upper, condition, reads, residuals, tolerances,
                checks, check_tolerances = (;)) -> TrimProblem

The value a trim solves, holding the decisions to vary, the
[condition](@ref g-condition) they set and the equations to satisfy.

A trim problem is a condition given implicitly, as a function of decisions.
[`trim!`](@ref) searches the decisions for the point where every residual sits
within its tolerance, and commits the condition at that point. The first seven
keywords are required, and the two check keywords default to no checks.

Setup reorders the bounds to `guess`'s order, so their spelling order does not
matter. The `condition` function takes the decisions as its one argument, and it
closes over everything fixed for the problem. It may return another condition at
other decisions, as one that branches on them does.

The checks take their reads from `reads`. A check outside its tolerance warns
`TrimCommitChecks`.

Constructing a problem validates nothing, since most of what it needs is only
checkable against a build. `trim!` refuses a malformed field as
`TrimProblemInvalid`. A condition that does not resolve is refused as
`ConditionResolution`, `PathResolution`, `DuplicateConditionLeaf` or
`ConditionNodeMisuse`, and a `condition` or `residuals` that is not callable
raises a `MethodError`. A check that throws at the guess fails at setup. One
that throws or loses a name only at the solved point fails at the commit after
the state has moved, as a residual can, and a name added later is ignored.

# Keywords

- `guess`, `lower`, `upper`: the decisions' starting point and bounds, as
  `NamedTuple`s of `Float64` with one set of names.
- `condition`: a function of the decisions `d` that returns a condition.
- `reads`: the [read set](@ref g-read-set) that [`reads`](@ref) builds, gathered
  after each evaluation.
- `residuals`: `residuals(reads::NamedTuple, d::NamedTuple) -> NamedTuple`, the
  residual system as named equations, never a scalar cost.
- `tolerances`: a `NamedTuple` of `Float64` with the residuals' names, each
  finite and positive.
- `checks`: `checks(reads::NamedTuple, d::NamedTuple) -> NamedTuple`, equations
  reported once at the committed state and never solved.
- `check_tolerances`: a `NamedTuple` of `Float64` with the checks' names, each
  finite and positive.
"""
struct TrimProblem{G,L,U,C,R,F,T,K,V}
    guess::G
    lower::L
    upper::U
    condition::C
    reads::R
    residuals::F
    tolerances::T
    checks::K
    check_tolerances::V
end

# Named rather than a lambda, so the default problem's type prints as a name.
_no_checks(_, _) = (;)

TrimProblem(; guess, lower, upper, condition, reads, residuals, tolerances,
            checks = _no_checks, check_tolerances = (;)) =
    TrimProblem(guess, lower, upper, condition, reads, residuals, tolerances, checks,
                check_tolerances)

# Design: §14.9, D-277, D-278.
"""
    at(prefix::AbstractString, problem::TrimProblem) -> TrimProblem

Scope a trim problem under `prefix`, so that its paths resolve below that path.

`at` scopes the [`TrimProblem`](@ref) field by field. It wraps the `condition`
function, so that each [condition](@ref g-condition) it returns is scoped under
`prefix`. The `reads` field is a [read set](@ref g-read-set). It takes `prefix`
at the front of its [mount chain](@ref g-mounting). Every other field holds no
path and passes through, the two check fields included.

A `reads` field that is not a read set passes through untouched, so that
`trim!`'s setup names it. When `reads` is a read set, `at` refuses only an
empty prefix, as `ReadSetMisuse` from `at` on the read set.
"""
at(prefix::AbstractString, problem::TrimProblem) = TrimProblem(
    guess = problem.guess, lower = problem.lower, upper = problem.upper,
    condition = d -> at(prefix, problem.condition(d)),
    reads = problem.reads isa Reads ? at(prefix, problem.reads) : problem.reads,
    residuals = problem.residuals, tolerances = problem.tolerances,
    checks = problem.checks, check_tolerances = problem.check_tolerances)

# Design: §9.4.
"""The tag of the `Dual{TrimTag,Float64,N}` scalar trim seeds its decisions through."""
struct TrimTag end

# --- the report (§14.8) ---------------------------------------------------------

# Design: §14.5, §14.8, D-070, D-158, D-262.
"""
    TrimReport

The outcome of a trim, holding the verdict, the solution and the numbers the
verdict was read off.

[`trim!`](@ref) returns a report, a value to read and never an exception to
catch. A solve that does not converge returns one too. A malformed problem is a
different case, and `trim!` refuses it at setup.

The `converged` verdict alone decides the commit. A converged solve commits
unless [boundary zero](@ref g-boundary-zero) throws. A throw of model code
arrives as a `StepError` with no report, from the search, from the commit or
from the evaluation of the committed state, and the third leaves the commit in
place. A report that is returned tells by its `committed_residuals` whether the
commit happened.

A non-empty `fired_events` means the committed [stores](@ref g-store) sit past
the [events](@ref g-state-event)' handlers rather than at the reported solution.
A `TrimCommitEvents` warning comes with it.

A report holds these fields.

- `converged`: whether every residual sits within its tolerance at the returned
  point, tested by `trim!` in the residuals' own units.
- `solution`: the decisions at the returned point, shaped as `guess`, so the
  next problem can start from it through `merge`.
- `residuals`, `tolerances`: the residuals at the returned point, beside the
  tolerances they were tested against.
- `committed_residuals`: the residuals read again at the committed state, or
  `nothing` when nothing was committed.
- `committed_checks`: the checks at the committed state, read from the same
  [sweep](@ref g-sweep), `(;)` when the problem declares no checks and `nothing`
  when nothing was committed.
- `status`: the backend's own, recorded verbatim and deciding nothing, or
  `:bypassed` for a problem with no decisions, which makes no backend call.
- `n_evaluations`, `n_iterations`: the backend's own, recorded verbatim and
  deciding nothing, `1` and `0` for a problem with no decisions.
- `saturated`: the decisions sitting at a bound at the returned point, as
  `(name, :lower)` or `(name, :upper)`.
- `fired_events`: the events boundary zero fired at the commit, as
  `(path, name)`.
"""
struct TrimReport
    converged::Bool
    solution::NamedTuple
    residuals::NamedTuple
    tolerances::NamedTuple
    committed_residuals::Union{Nothing,NamedTuple}
    committed_checks::Union{Nothing,NamedTuple}
    status::Symbol
    n_evaluations::Int
    n_iterations::Int
    saturated::Vector{Tuple{Symbol,Symbol}}
    fired_events::Vector{Tuple{String,Symbol}}
end

# --- the backend seam (§14.8) ---------------------------------------------------

# Design: §14.8.
"""
    solve(backend, eval!, d0, lower, upper, tol) -> NamedTuple

Run the backend's search over packed decision vectors, and return the point it
reaches.

`solve` is the one method a trim solver implements. A new backend type adds one
method, `solve(backend::MyBackend, eval!, d0, lower, upper, tol)`, and
[`trim!`](@ref) calls it with vectors, never names. The decisions are packed in
`guess`'s order and the residuals in `tolerances`' order, and the returned point
unpacks by that order.

`eval!(r, J, d)` evaluates the problem at the decisions `d`, in place. It always
fills the residual vector `r`, and fills the Jacobian `J` only when
`J !== nothing`. A backend that needs no Jacobian always passes `nothing`.

`d0`, `lower` and `upper` are `Vector{Float64}`s in `guess`'s order, with `±Inf`
for an unbounded side. A `d0` that is not `NaN` already lies within the bounds.
A backend that ignores bounds ignores the two vectors. `tol` holds the
tolerances in `tolerances`' order. A backend may stop on it, but it decides
nothing. `trim!` tests convergence itself at the returned point.

The method returns `(; d, status, n_evaluations, n_iterations)`, the point
reached, a status symbol and the two counts. The status set is open, and the
[`TrimReport`](@ref) records it verbatim.
"""
function solve end

# Design: §10.2, §14.8.
"""
    LevenbergMarquardt(; maxiter::Integer = 100,
                       λ₀::Real = 1e-3) -> LevenbergMarquardt

The default trim backend, a dense Levenberg–Marquardt solver that stops on the
problem's own tolerances.

Each iteration solves `(JᵀJ + λ·D) δ = −Jᵀr` for a step, where `D` is
`diag(JᵀJ)` floored at `1e-12`, and projects the step onto the bounds. The
solver accepts a step when it lowers the normalized residual norm `‖r ./ tol‖`.
`λ` then shrinks tenfold, and a rejected step grows it by 10. The descent test
and the stopping rule both measure the residuals in their tolerances' units, the
test [`trim!`](@ref) applies to the result.

The solver stops with status `:converged` when every residual is within its
tolerance, `all(abs.(r) .≤ tol)`. It stops with `:maxiter` after `maxiter`
iterations. It stops with `:stalled` when no step lowers the residual norm. That
happens when the step is not finite, when it falls below the rounding scale of
the decisions it would move, or when every trial is rejected until the damping
passes its ceiling.

A `λ₀` that is not positive is refused as `ArgumentError`.

# Keywords

- `maxiter`: the most iterations the solver runs.
- `λ₀`: the starting damping factor.

See also [`solve`](@ref).
"""
struct LevenbergMarquardt
    maxiter::Int
    λ₀::Float64
end

function LevenbergMarquardt(; maxiter::Integer = 100, λ₀::Real = 1e-3)
    λ₀ > 0 || throw(ArgumentError("`λ₀` must be positive, not $λ₀"))
    LevenbergMarquardt(Int(maxiter), Float64(λ₀))
end

# The damping bracket. Below `LM_λMIN` damping is lost to rounding, and above
# `LM_λMAX` the step is noise, so a rejection there is a stall.
const LM_λMIN = 1e-12
const LM_λMAX = 1e12

_within(r, tol) = all(i -> abs(r[i]) ≤ tol[i], eachindex(r))

# Design: §14.8.
# A raw `norm(r)` sums residuals of unlike units and can reject every step short
# of a point the box test accepts. A fold, since `norm(r ./ tol)` allocates.
_scaled_norm(r, tol) = sqrt(sum(i -> (r[i] / tol[i])^2, eachindex(r)))

function solve(backend::LevenbergMarquardt, eval!, d0::Vector{Float64},
               lower::Vector{Float64}, upper::Vector{Float64}, tol::Vector{Float64})
    n_decisions, n_residuals = length(d0), length(tol)
    d, r, J = copy(d0), zeros(n_residuals), zeros(n_residuals, n_decisions)
    d_trial, r_trial, J_trial = similar(d), similar(r), similar(J)
    eval!(r, J, d)
    n_evaluations, λ = 1, backend.λ₀

    for iteration in 1:backend.maxiter
        _within(r, tol) &&
            return (; d, status = :converged, n_evaluations, n_iterations = iteration - 1)
        # A zero column, a saturated actuator's, takes the floor and keeps the
        # system definite (§14.7).
        JᵀJ, Jᵀr = J' * J, J' * r
        damping = Diagonal(max.(diag(JᵀJ), LM_λMIN))
        current_norm = _scaled_norm(r, tol)
        accepted = false
        while true
            # Past one decision `\` throws on a non-finite matrix, a stall like
            # a non-finite step.
            system = JᵀJ + λ * damping
            all(isfinite, system) || break
            δ = system \ (-Jᵀr)
            all(isfinite, δ) || break
            @. d_trial = clamp(d + δ, lower, upper)
            maximum(abs, d_trial .- d) ≤ eps(maximum(abs, d) + 1.0) && break
            eval!(r_trial, J_trial, d_trial)
            n_evaluations += 1
            if _scaled_norm(r_trial, tol) < current_norm
                d .= d_trial; r .= r_trial; J .= J_trial
                λ = max(λ / 10, LM_λMIN)
                accepted = true
                break
            end
            λ *= 10
            λ > LM_λMAX && break
        end
        accepted || return (; d, status = :stalled, n_evaluations,
                             n_iterations = iteration)
    end
    (; d, status = _within(r, tol) ? :converged : :maxiter, n_evaluations,
       n_iterations = backend.maxiter)
end

# --- setup validation (§14.7, §13.1) --------------------------------------------

function _report_trim!(diags::Vector{Diagnostic})
    isempty(diags) && return nothing
    throw(DiagnosticError(diags))
end

_trim_violation(field::Symbol, reason::Symbol; kw...) =
    TrimProblemInvalid(; field = field, reason = reason, kw...)

function _check_decisions!(diags::Vector{Diagnostic}, problem::TrimProblem)
    named = true
    for (name, field_value) in
            ((:guess, problem.guess), (:lower, problem.lower), (:upper, problem.upper))
        field_value isa NamedTuple && continue
        push!(diags, _trim_violation(name, :not_a_namedtuple; observed = typeof(field_value)))
        named = false
    end
    named || return nothing
    # Compared as sets, since the canonicalization below pairs a permuted
    # spelling by name.
    for (name, field_value) in ((:lower, problem.lower), (:upper, problem.upper))
        Set(keys(field_value)) == Set(keys(problem.guess)) ||
            push!(diags, _trim_violation(name, :key_set; names = collect(keys(field_value)),
                                         expected = collect(keys(problem.guess))))
    end
    for (name, field_value) in
            ((:guess, problem.guess), (:lower, problem.lower), (:upper, problem.upper))
        _check_floats!(diags, name, field_value)
    end
    for key in keys(problem.guess)
        (haskey(problem.lower, key) && haskey(problem.upper, key) &&
         problem.lower[key] isa Float64 && problem.upper[key] isa Float64) || continue
        problem.lower[key] ≤ problem.upper[key] ||
            push!(diags, _trim_violation(:lower, :inverted_box; key = key,
                                         value = problem.lower[key], bound = problem.upper[key]))
    end
    nothing
end

# Design: §14.8.
# A zero residual tolerance sends `_scaled_norm` to `Inf` or `NaN`, rejecting
# every step, and a negative one fails `_within` at every point.
"""Check that `tolerances`, the field `name`, holds finite positive `Float64`s."""
function _check_tolerances!(diags::Vector{Diagnostic}, name::Symbol, tolerances)
    if !(tolerances isa NamedTuple)
        push!(diags, _trim_violation(name, :not_a_namedtuple; observed = typeof(tolerances)))
        return nothing
    end
    _check_floats!(diags, name, tolerances)
    for key in keys(tolerances)
        tolerance = tolerances[key]
        tolerance isa Float64 || continue
        (isfinite(tolerance) && tolerance > 0) ||
            push!(diags, _trim_violation(name, :nonpositive_tolerance; key = key,
                                         value = tolerance))
    end
    nothing
end

function _check_floats!(diags::Vector{Diagnostic}, name::Symbol, field_value::NamedTuple)
    bad = Pair{Symbol,Any}[k => typeof(field_value[k]) for k in keys(field_value)
                           if !(field_value[k] isa Float64)]
    isempty(bad) || push!(diags, _trim_violation(name, :field_types; bad = bad))
    nothing
end

# Design: §14.4, §14.8.
"""Collect the read set's violations, and return its reader or `nothing`."""
function _check_reads!(diags::Vector{Diagnostic}, problem::TrimProblem, build::Build)
    if !(problem.reads isa Reads)
        push!(diags, _trim_violation(:reads, :not_a_read_set; observed = typeof(problem.reads)))
        return nothing
    end
    (reader, read_violations) = _resolve_reads(problem.reads, build, Float64)
    append!(diags, read_violations)
    reader
end

# Design: §14.7.
"""Return the violations of `returned`, the return of the problem's field `name`."""
function _check_equations(name::Symbol, returned, tolerances::NamedTuple)
    diags = Diagnostic[]
    if !(returned isa NamedTuple)
        push!(diags, _trim_violation(name, :not_a_namedtuple; observed = typeof(returned)))
    else
        Set(keys(returned)) == Set(keys(tolerances)) ||
            push!(diags, _trim_violation(name, :key_set; names = collect(keys(returned)),
                                         expected = collect(keys(tolerances))))
        bad = Pair{Symbol,Any}[k => typeof(returned[k]) for k in keys(returned)
                               if !(returned[k] isa Real)]
        isempty(bad) || push!(diags, _trim_violation(name, :field_types; bad = bad))
    end
    diags
end

# --- the service (§14.8) ---------------------------------------------------------

# Design: §9.4, §13.4, §14.3, §14.5, §14.6, §14.7, §14.8, D-205, D-213, D-318,
# D-319, D-482, D-509.
"""
    trim!(model::Model{Float64}, problem::TrimProblem; baseline, t0 = 0,
          backend = LevenbergMarquardt()) -> TrimReport

Solve a trim problem on the model, and commit the solution through `init!`.

`trim!` searches the [`TrimProblem`](@ref)'s decisions for a point where every
residual sits within its tolerance. Every evaluation runs on
[scratch](@ref g-scratch) [stores](@ref g-store), so the search never writes the
model. The search runs with the clock at `t0`. It starts from the guess clamped
into the problem's bounds. The Jacobian is exact, carried by
dual numbers through the same evaluation.

Setup layers the problem's [condition](@ref g-condition) at the guess over the
[baseline](@ref g-baseline), as `override(baseline, problem.condition(guess))`.
It then runs the [sweep](@ref g-sweep) of [boundary zero](@ref g-boundary-zero)
once, with every discrete output stage run and no
[projection](@ref g-projection), [events](@ref g-state-event) or discrete
update. Each iteration then sweeps only the continuous chain, with no
[boundaries](@ref g-boundary) and no events. The discrete [tier](@ref g-tier)
does not run during the search, so its outputs hold the values that first sweep
gave them.

The verdict is `trim!`'s own. After the backend returns, `trim!` evaluates once
more at the returned point and tests each residual against its tolerance, in the
residuals' own units. That test sets the report's `converged`, whatever status
the backend gave. A solve that does not converge commits nothing and leaves the
model as it was, so a model that was not consistent stays so.
Non-convergence is reported in the [`TrimReport`](@ref), never thrown.

A converged solve commits through the model's own [`init!`](@ref), as
`init!(model, override(baseline, problem.condition(solution)); t0)`. Boundary
zero can then move the committed stores off the solved point, through
`x_projection` or an event whose [guard](@ref g-guard) already holds. `trim!`
surfaces both. It lists the events fired in the report's `fired_events`, with a
`TrimCommitEvents` warning. It reads the residuals again at the committed state,
with a `TrimCommitResiduals` warning when they leave their tolerances. It reads
the checks from the same boundary-zero sweep. `TrimCommitChecks` warns of those
outside their tolerances.

A problem with no decisions, `guess = (;)`, is legal. It skips the backend. The
first sweep is its one evaluation, and the ordinary tolerance test decides. It
answers whether the operating point is already an equilibrium, and commits as
usual when it is.

`trim!` checks the problem in two
[collecting](@ref g-collect-the-checks-fail-the-evaluations-fast) passes, and
each refuses it as `TrimProblemInvalid`. The first runs before any evaluation,
with the [read set](@ref g-read-set)'s own `ReadResolution` and `PathResolution`
failures beside the problem's faults. The second checks the residual and check
returns at the guess evaluation, and the residual return again at the first
seeded one.

The baseline and the problem's condition must give every
[root input](@ref g-root-input) a value at each decision, and one left without a
value is refused as `UninitializedInputs`. A model a [`Simulation`](@ref) has claimed is refused
as `ArgumentInvalid`, before any check. So is a second argument that is not a
`TrimProblem`, and a model at a scalar type other than `Float64`.

A throw of model code inside an evaluation of the search, an
`InterruptException` included, arrives as a `StepError` with host `:trim` and
`boundary` 0, naming the [component](@ref g-component), the function and the
round or evaluation where it stood. It leaves the model as it was. A throw
inside the commit arrives as `init!`'s `StepError`, with host `:boundary_zero`,
and leaves the model not consistent. One inside the evaluation of the committed
state arrives as a `StepError` with host `:trim`, and leaves the commit in place
and the model consistent. No report is returned for any of the
three. A throw from the problem's own functions propagates as it is, and at the
committed state it leaves the commit in place. A conversion that a condition's
entry runs is not model code either. Where a later iterate's condition is
refused, by such a conversion or by the resolution, the refusal propagates as it
is. It names no evaluation and leaves the model as it was.

# Keywords

- `baseline`: the required baseline the problem's condition is layered over, at
  setup and at the commit.
- `t0`: the start time of the committing boundary zero, held exact: a
  `Rational{Int}` or an integer, or a float at its exact value.
  Refused as `ArgumentInvalid` before the search if not finite, if
  `Rational{Int}` cannot hold it exactly, as for `1e-4`, or if the run from it
  could take no frame.
- `backend`: the solver, any value with a [`solve`](@ref) method, by default
  [`LevenbergMarquardt`](@ref).
"""
function trim!(model::Model{Float64}, problem::TrimProblem; baseline,
               t0 = 0, backend = LevenbergMarquardt())
    _claimed_gate(model, NoHooks(), :trim!)   # the claim is said first: the call commits (D-318)
    origin = _check_origin(model, :trim!, t0)
    solved = _solve_problem(model, problem; baseline, t0 = origin, backend)
    _verdict!(model, problem, baseline, solved,
              condition -> init!(model, condition; t0 = origin))
end

trim!(::Model, other; kw...) = throw(DiagnosticError(
    ArgumentInvalid(call = :trim!, argument = :problem, reason = :not_a_problem,
                    value = string(typeof(other)))))

# Design: D-319.
trim!(::Model{T}, ::TrimProblem; kw...) where {T} = throw(DiagnosticError(
    ArgumentInvalid(call = :trim!, reason = :non_nominal, value = "Model{$T}")))

# Design: §14.7, §14.8, D-319.
# Its two returns, the bypassed and the solved, build the same fields.
"""Run the solve on scratch models alone and return the named tuple `_verdict!` reads."""
function _solve_problem(model::Model{Float64}, problem::TrimProblem; baseline, t0::Rational{Int},
                        backend)
    build = model.deployment.build
    diags = Diagnostic[]
    _check_decisions!(diags, problem)
    _check_tolerances!(diags, :tolerances, problem.tolerances)
    _check_tolerances!(diags, :check_tolerances, problem.check_tolerances)
    reader = _check_reads!(diags, problem, build)
    _report_trim!(diags)

    guess, tolerances = problem.guess, problem.tolerances
    decision_names, residual_names = keys(guess), keys(tolerances)
    N = length(decision_names)
    tol = Float64[tolerances[k] for k in residual_names]

    # --- the nominal half (D-213) ------------------------------------------------
    nominal = _scratch(model, Float64)
    nominal_exec = nominal.exec
    _set_origin!(nominal_exec.clock, t0, model.deployment.lattice.unit)   # the search's time is the commit's (§14.8)
    _establish_condition!(nominal_exec, override(baseline, problem.condition(guess)), build, :trim!)
    # The guess evaluation, the nominal scratch's first (§13.4).
    _hosted(nominal, 0, :trim) do nominal
        _establishment_round!(nominal)
        _phase!(nominal.exec.cursor, :evaluation, 1)
        nominal.exec.bodies.rhs()
    end
    gathered = gather_reads(reader, nominal_exec)
    r0 = problem.residuals(gathered, guess)
    c0 = problem.checks(gathered, guess)
    append!(diags, _check_equations(:residuals, r0, tolerances))
    append!(diags, _check_equations(:checks, c0, problem.check_tolerances))
    _report_trim!(diags)

    if N == 0
        r = Float64[NamedTuple{residual_names}(r0)[k] for k in residual_names]
        return (; solution = guess, r, tol, status = :bypassed, n_evaluations = 1,
                n_iterations = 0, saturated = Tuple{Symbol,Symbol}[], reader, nominal)
    end

    # --- the seeded half ---------------------------------------------------------
    T = ForwardDiff.Dual{TrimTag,Float64,N}
    act = activation(build, T)                # the cached activation (§9.4)
    seeded = _scratch(model, T)
    seeded_exec = seeded.exec
    _set_origin!(seeded_exec.clock, t0, model.deployment.lattice.unit)
    _establish_frozen!(seeded_exec, act, nominal_exec, model.deployment.build)
    _phase!(seeded_exec.cursor, :evaluation)   # `evaluate!` counts the seeded evaluations from 1
    # The names enter the closure as types: captured as a `Tuple` of `Symbol`s,
    # they would leave every `NamedTuple` `eval!` builds to runtime dispatch.
    decision_keys, residual_keys = Val(decision_names), Val(residual_names)
    seeded_reader = _compile_reads(problem.reads, build, T)

    # The return is checked again at the first seeded evaluation: a residual
    # function may answer another key set at `Dual`, and the reorder would then
    # throw a bare `ErrorException`.
    checked = Ref(false)
    function eval!(r::Vector{Float64}, J, d::Vector{Float64})
        decisions = _seeded(decision_keys, d, T)
        # Over the defaults each time, so a leaf a branch leaves out keeps no
        # earlier iterate's value, as at the commit.
        _establish_condition!(seeded_exec, override(baseline, problem.condition(decisions)), build,
                              :trim!)
        _hosted(evaluate!, seeded, 0, :trim)
        raw = problem.residuals(gather_reads(seeded_reader, seeded_exec), decisions)
        if !checked[]
            checked[] = true
            _report_trim!(_check_equations(:residuals, raw, tolerances))
        end
        residuals = _reordered(residual_keys, raw)
        for i in eachindex(r)
            residual = residuals[i]
            r[i] = ForwardDiff.value(residual)
            J === nothing && continue
            for j in 1:N
                J[i, j] = ForwardDiff.partials(residual, j)
            end
        end
        nothing
    end

    lower = Float64[problem.lower[k] for k in decision_names]
    upper = Float64[problem.upper[k] for k in decision_names]
    # Clamp the guess once: a backend return that never steps would hand back an
    # out-of-box guess, committed as converged with `saturated` empty.
    d0 = clamp.(Float64[guess[k] for k in decision_names], lower, upper)
    out = solve(backend, eval!, d0, lower, upper, tol)

    r = zeros(Float64, length(tol))
    eval!(r, nothing, out.d)
    (; solution = NamedTuple{decision_names}(Tuple(out.d)), r, tol, status = out.status,
       n_evaluations = out.n_evaluations, n_iterations = out.n_iterations,
       saturated = _saturated(decision_names, out.d, lower, upper), reader, nominal)
end

# --- the pieces the service is built out of --------------------------------------

# Design: §14.7.
"""Seed `decisions`, read by position, field `i` carrying the unit partial in slot `i`."""
_seeded(::Val{decision_names}, decisions,
        ::Type{ForwardDiff.Dual{TG,Float64,N}}) where {decision_names,TG,N} =
    NamedTuple{decision_names}(
        ntuple(i -> ForwardDiff.Dual{TG}(Float64(decisions[i]),
                                         ForwardDiff.Partials(ntuple(j -> Float64(i == j), Val(N)))),
               Val(N)))

_reordered(::Val{names}, values::NamedTuple) where {names} = NamedTuple{names}(values)

# Design: §14.8.
# Exact `==`, since the projection assigns the bound itself.
function _saturated(decision_names::Tuple, d::Vector{Float64}, lower::Vector{Float64},
                    upper::Vector{Float64})
    out = Tuple{Symbol,Symbol}[]
    for i in eachindex(d)
        d[i] == lower[i] ? push!(out, (decision_names[i], :lower)) :
        d[i] == upper[i] && push!(out, (decision_names[i], :upper))
    end
    out
end

# Design: §13.4, §14.4, §14.8, D-262, D-319, D-482.
"""
Return the `TrimReport`, committing a converged solve through `commit!`, which
takes the condition into the caller's `init!`, the model's or the simulation's.
"""
function _verdict!(model::Model, problem::TrimProblem, baseline, solved::NamedTuple, commit!)
    (; solution, r, tol, status, n_evaluations, n_iterations, saturated, reader, nominal) = solved
    residual_names = keys(problem.tolerances)
    residuals = NamedTuple{residual_names}(Tuple(r))
    converged = _within(r, tol)
    converged || return TrimReport(false, solution, residuals, problem.tolerances, nothing,
                                   nothing, status, n_evaluations, n_iterations, saturated,
                                   Tuple{String,Symbol}[])

    commit!(override(baseline, problem.condition(solution)))

    # Read right after the commit, since the counts reset at the next boundary
    # (§10.6, §14.5).
    events = model.exec.events
    fired = Tuple{String,Symbol}[events.names[i] for i in eachindex(events.count)
                                 if events.count[i] > 0]
    isempty(fired) || @warn logline(TrimCommitEvents(events = fired))

    # On the nominal scratch, not the model, so `trim!` writes the model through
    # the commit alone. The restore overwrites every cell the setup wrote, and
    # `evaluate!` advances the ordinal, making this the second evaluation.
    _restore_state!(nominal.exec, checkpoint(model))
    _phase!(nominal.exec.cursor, :evaluation, 1)
    _hosted(evaluate!, nominal, 0, :trim)
    gathered = gather_reads(reader, nominal.exec)
    committed = NamedTuple{residual_names}(problem.residuals(gathered, solution))
    out_of_tolerance = Tuple{Symbol,Float64,Float64}[
        (k, Float64(committed[k]), tol[i]) for (i, k) in enumerate(residual_names)
        if !(abs(committed[k]) ≤ tol[i])]
    isempty(out_of_tolerance) ||
        @warn logline(TrimCommitResiduals(residuals = out_of_tolerance))

    check_tolerances = problem.check_tolerances
    check_names = keys(check_tolerances)
    committed_checks = NamedTuple{check_names}(problem.checks(gathered, solution))
    checks_out_of_tolerance = Tuple{Symbol,Float64,Float64}[
        (k, Float64(committed_checks[k]), check_tolerances[k]) for k in check_names
        if !(abs(committed_checks[k]) ≤ check_tolerances[k])]
    isempty(checks_out_of_tolerance) ||
        @warn logline(TrimCommitChecks(checks = checks_out_of_tolerance))

    TrimReport(true, solution, residuals, problem.tolerances, committed, committed_checks,
               status, n_evaluations, n_iterations, saturated, fired)
end
