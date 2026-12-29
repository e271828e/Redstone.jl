# The trim service: the problem, the backend seam, the in-house
# Levenberg–Marquardt and the report. The scratch models come from model.jl's
# `_established` and `_lifted`, which linearize.jl shares, and the reads from
# readers.jl. The simulation's method is sim.jl's.
# Design: §9.2, §14.4, §14.7, §14.8, D-213, D-319, D-550.

# --- the problem (§14.7) --------------------------------------------------------

# Design: §9.5, §14.4, §14.7, §14.8, §14.9, D-262.
# The fields are untyped, so the service compiles once for every problem.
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

Constructing a problem converts the integers among its numbers to `Float64` and
validates nothing, since most of what it needs is only checkable against a
build. `trim!` refuses a malformed field as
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
struct TrimProblem
    guess::Any
    lower::Any
    upper::Any
    condition::Any
    reads::Any
    residuals::Any
    tolerances::Any
    checks::Any
    check_tolerances::Any
end

# Design: §14.7.
# Field-wise, since the default `==` is egal and compares the read set's vectors by identity.
Base.:(==)(a::TrimProblem, b::TrimProblem) =
    all(name -> getfield(a, name) == getfield(b, name), fieldnames(TrimProblem))
Base.hash(problem::TrimProblem, seed::UInt) =
    foldl((h, name) -> hash(getfield(problem, name), h), fieldnames(TrimProblem); init = seed)

# Named rather than a lambda, so the default problem's type prints as a name.
_no_checks(_, _) = (;)

TrimProblem(; guess, lower, upper, condition, reads, residuals, tolerances,
            checks = _no_checks, check_tolerances = (;)) =
    TrimProblem(_integers_to_floats(guess), _integers_to_floats(lower), _integers_to_floats(upper),
                condition, reads, residuals, _integers_to_floats(tolerances), checks,
                _integers_to_floats(check_tolerances))

# Design: §14.7.
# Converted here and not where it is read, so the user's functions and the solver
# compile for `Float64` alone.
"""`field_value` with its integers as `Float64`s, a `Bool` being none, for `trim!` to check."""
function _integers_to_floats(@nospecialize(field_value))
    field_value isa NamedTuple || return field_value
    written = Keyed(field_value)
    is_integer(value) = value isa Integer && !(value isa Bool)
    any(is_integer, written.values) || return field_value
    _named_tuple(written.names, Any[is_integer(value) ? Float64(value) : value for value in written.values])
end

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
- `status`: the solver's own, recorded verbatim and deciding nothing, or
  `:bypassed` for a problem with no decisions, which calls no solver.
- `n_evaluations`, `n_iterations`: the solver's own, recorded verbatim and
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
                       λ₀::Real = 1e-16) -> LevenbergMarquardt

The default trim backend, a dense Levenberg–Marquardt solver that stops on the
problem's own tolerances.

The solver divides each residual and its row of the Jacobian by the residual's
tolerance. Each iteration solves `(JᵀJ + λ·D) δ = −Jᵀr` for a step on those,
where `D` is `diag(JᵀJ)`, and projects the step onto the bounds. A decision that
moves no residual takes no step. The solver accepts a step when it lowers the
norm `‖r‖`, and `λ` then shrinks tenfold. After a rejected step `λ` grows by
tens until some decision's step changes by a tenth, and the solver tries that
one. The step, the descent test and the stopping rule all measure the residuals
in their tolerances' units, the test [`trim!`](@ref) applies to the result.

The default `λ₀` leaves the first step undamped. A larger one damps the
residuals of wide tolerance out of the step first, and the solver then crawls
along the solutions of the others.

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

function LevenbergMarquardt(; maxiter::Integer = 100, λ₀::Real = 1e-16)
    λ₀ > 0 || throw(ArgumentError("`λ₀` must be positive, not $λ₀"))
    LevenbergMarquardt(Int(maxiter), Float64(λ₀))
end

# The damping bracket. At `LM_λMIN` a step is undamped but where the Jacobian is
# singular to rounding, and above `LM_λMAX` the step is noise, so a rejection
# there is a stall.
const LM_λMIN = 1e-16
const LM_λMAX = 1e12
# The least change of a rejected step, relative to it, worth an evaluation.
const LM_LEAST_CHANGE = 0.1

_within(r, tol) = all(i -> abs(r[i]) ≤ tol[i], eachindex(r))

# Design: §14.8.
# A raw `norm(r)` sums residuals of unlike units and can reject every step short
# of a point the box test accepts. A fold, since `norm(r ./ tol)` allocates.
_scaled_norm(r, tol) = sqrt(sum(i -> (r[i] / tol[i])^2, eachindex(r)))

Base.@nospecializeinfer function solve(backend::LevenbergMarquardt, @nospecialize(eval!),
                                       d0::Vector{Float64}, lower::Vector{Float64},
                                       upper::Vector{Float64}, tol::Vector{Float64})
    n_decisions, n_residuals = length(d0), length(tol)
    d, r, J = copy(d0), zeros(n_residuals), zeros(n_residuals, n_decisions)
    d_trial, r_trial, J_trial = similar(d), similar(r), similar(J)
    d_rejected = similar(d)
    # The stacked system and its right side, filled by index: a `vcat` is a call
    # that a package extending it invalidates, the solver with it.
    system = zeros(n_residuals + n_decisions, n_decisions)
    rhs = zeros(n_residuals + n_decisions)
    eval!(r, J, d)
    n_evaluations, λ = 1, backend.λ₀

    for iteration in 1:backend.maxiter
        _within(r, tol) &&
            return (; d, status = :converged, n_evaluations, n_iterations = iteration - 1)
        # In the units the descent test measures, or a residual of large raw scale
        # and tolerance steers the step where that test rejects it.
        r_scaled, J_scaled = r ./ tol, J ./ tol
        # Unit columns make `D` the identity. A zero one, a saturated actuator's,
        # stays zero and takes no step (§14.7).
        column_norms = Float64[norm(column) for column in eachcol(J_scaled)]
        replace!(column_norms, 0.0 => 1.0)
        J_scaled ./= column_norms'
        current_norm = _scaled_norm(r, tol)
        accepted = false
        d_rejected .= d
        while true
            # The least-squares form, since forming `JᵀJ` would lose the residuals
            # of wide tolerance to rounding.
            fill!(system, 0.0)
            for j in 1:n_decisions
                for i in 1:n_residuals
                    system[i, j] = J_scaled[i, j]
                end
                system[n_residuals + j, j] = sqrt(λ)
            end
            # LAPACK throws on a non-finite matrix, a stall like a non-finite step.
            all(isfinite, system) || break
            fill!(rhs, 0.0)
            for i in 1:n_residuals
                rhs[i] = -r_scaled[i]
            end
            δ = (qr(system) \ rhs) ./ column_norms
            all(isfinite, δ) || break
            @. d_trial = clamp(d + δ, lower, upper)
            maximum(abs, d_trial .- d) ≤ eps(maximum(abs, d) + 1.0) && break
            if any(i -> abs(d_trial[i] - d_rejected[i]) > LM_LEAST_CHANGE * abs(d_rejected[i] - d[i]),
                   eachindex(d))
                eval!(r_trial, J_trial, d_trial)
                n_evaluations += 1
                if _scaled_norm(r_trial, tol) < current_norm
                    d .= d_trial; r .= r_trial; J .= J_trial
                    λ = max(λ / 10, LM_λMIN)
                    accepted = true
                    break
                end
                d_rejected .= d_trial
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
        issetequal(_field_names(typeof(field_value)), _field_names(typeof(problem.guess))) ||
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
function _check_tolerances!(diags::Vector{Diagnostic}, name::Symbol, @nospecialize(tolerances))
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

function _check_floats!(diags::Vector{Diagnostic}, name::Symbol,
                        @nospecialize(field_value::NamedTuple))
    bad = Pair{Symbol,Any}[k => typeof(v) for (k, v) in pairs(Keyed(field_value)) if !(v isa Float64)]
    isempty(bad) || push!(diags, _trim_violation(name, :field_types; bad = bad))
    nothing
end

# Design: §14.4, §14.8.
"""Collect the read set's violations, and return its reader."""
function _check_reads!(diags::Vector{Diagnostic}, problem::TrimProblem, build::Build)
    if !(problem.reads isa Reads)
        push!(diags, _trim_violation(:reads, :not_a_read_set; observed = typeof(problem.reads)))
        return Reader{Float64}(Symbol[], Any[])
    end
    reader, refusals = _resolve_reads(problem.reads, build, Float64)
    append!(diags, refusals)
    reader
end

# Design: §14.7.
"""Return the violations of `returned`, the return of the problem's field `name`."""
function _check_equations(name::Symbol, @nospecialize(returned), @nospecialize(tolerances::NamedTuple))
    diags = Diagnostic[]
    if !(returned isa NamedTuple)
        push!(diags, _trim_violation(name, :not_a_namedtuple; observed = typeof(returned)))
    else
        equations, expected = Keyed(returned), _field_names(typeof(tolerances))
        issetequal(keys(equations), expected) ||
            push!(diags, _trim_violation(name, :key_set; names = keys(equations), expected))
        bad = Pair{Symbol,Any}[k => typeof(v) for (k, v) in pairs(equations) if !(v isa Real)]
        isempty(bad) || push!(diags, _trim_violation(name, :field_types; bad = bad))
    end
    diags
end

# --- the service (§14.8) ---------------------------------------------------------

# Design: §9.4, §13.4, §14.3, §14.5, §14.6, §14.7, §14.8, D-205, D-213, D-318,
# D-319, D-482, D-509.
"""
    trim!(model::Model{Float64}, problem::TrimProblem; baseline = set(), t0 = 0,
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
value is refused as `UninitializedInputs`. The default baseline sets nothing, for
a problem that gives them all. A model a [`Simulation`](@ref) has claimed is
refused as `ArgumentInvalid`, before any check. So is a second argument that is
not a `TrimProblem`, and a model at a scalar type other than `Float64`.

`t0` is refused as `ArgumentInvalid` before the search if not finite, if
`Rational{Int}` cannot hold it exactly, as for `1e-4`, or if the clock's exact
integers cannot count to the first [due instant](@ref g-due-instant) from it.

A throw of model code inside an evaluation of the search, an
`InterruptException` included, arrives as a `StepError` with host `:trim` and
`t_entry` at `t0`, naming the [component](@ref g-component), the function and
the round or evaluation where it stood. It leaves the model as it was. A throw
inside the commit arrives as `init!`'s `StepError`, with host `:boundary_zero`,
and leaves the model not consistent. One inside the evaluation of the committed
state arrives as a `StepError` with host `:trim`, and leaves the commit in place
and the model consistent. No report is returned for any of the three. A throw
from the problem's own functions propagates as it is, and at the committed state
it leaves the commit in place. A conversion that a condition's
[entry](@ref g-entry) runs is not model code either. Where a later iterate's
condition is refused, by such a conversion or by the resolution, the refusal
propagates as it is. It names no evaluation and leaves the model as it was.

# Keywords

- `baseline`: the condition the problem's own is layered over, at every
  evaluation and at the commit.
- `t0`: the start time of the committing boundary zero, a `Rational{Int}`, an
  integer or a float at its exact value.
- `backend`: the solver, any value with a [`solve`](@ref) method, by default
  [`LevenbergMarquardt`](@ref).
"""
Base.@nospecializeinfer function trim!(model::Model{Float64}, problem::TrimProblem;
                                       @nospecialize(baseline = set()), t0 = 0,
                                       @nospecialize(backend = LevenbergMarquardt()))
    _claimed_gate(model, NoHooks(), :trim!)   # the claim is said first: the call commits (D-318)
    origin = _origin(:trim!, t0, model.deployment)
    _trim!(model, problem, baseline, origin, backend,
           condition -> init!(model, condition; t0 = origin))
end

trim!(::Model, other; kw...) =
    refuse(ArgumentInvalid(call = :trim!, argument = :problem, reason = :not_a_problem,
        value = string(typeof(other)), text =
        "`trim!` takes a `TrimProblem` and was given $(typeof(other)) — the problem is " *
        "one value with a closed field set: TrimProblem(; guess, lower, upper, " *
        "condition, reads, residuals, tolerances, checks = …, " *
        "check_tolerances = …) (§14.7)"))

# Design: D-319.
trim!(::Model{T}, ::TrimProblem; kw...) where {T} =
    refuse(ArgumentInvalid(call = :trim!, reason = :non_nominal, value = "Model{$T}", text =
        "`trim!` needs a nominal `Model{Float64}` and this one is Model{$T} — trim commits " *
        "through the nominal world, and the seeded activation it iterates on is the " *
        "service's own scratch, instantiated per invocation (§14.8, §9.4)"))

# Design: §13.4, §14.4, §14.7, §14.8, D-213, D-319.
"""
Solve `problem` on scratch models at the exact origin `t0`, and commit a
converged solve through `commit!`, the caller's `init!`.
"""
Base.@nospecializeinfer function _trim!(@nospecialize(model::Model{Float64}), problem::TrimProblem,
                                        @nospecialize(baseline), t0::Rational{Int},
                                        @nospecialize(backend), @nospecialize(commit!))
    diags = Diagnostic[]
    _check_decisions!(diags, problem)
    _check_tolerances!(diags, :tolerances, problem.tolerances)
    _check_tolerances!(diags, :check_tolerances, problem.check_tolerances)
    reader = _check_reads!(diags, problem, model.deployment.build)
    refuse_any(diags)

    # The guess evaluation, the nominal scratch's first (§13.4). The search's time
    # is the commit's (§14.8).
    nominal = _established(model, override(baseline, problem.condition(problem.guess)), t0,
                           :trim!, :trim)
    _hosted(nominal, :trim) do nominal
        _phase!(nominal.executor.cursor, :evaluation, 1)
        nominal.executor.bodies.rhs()
    end
    gathered = gather_reads(reader, nominal.executor)
    residuals = problem.residuals(gathered, problem.guess)
    append!(diags, _check_equations(:residuals, residuals, problem.tolerances))
    append!(diags, _check_equations(:checks, problem.checks(gathered, problem.guess),
                                    problem.check_tolerances))
    refuse_any(diags)

    solved = isempty(problem.guess) ?
        (d = Float64[], r = _packed(residuals, problem.tolerances), status = :bypassed,
         n_evaluations = 1, n_iterations = 0, saturated = Tuple{Symbol,Symbol}[]) :
        _search(nominal, problem, baseline, backend)
    _verdict!(model, nominal, problem, baseline, reader, solved, commit!)
end

# Design: §9.4, §14.7, §14.8, D-070, D-213.
"""
Run the backend over seeded evaluations from the guess, and return the point it
reaches, the residuals there and the backend's own counts.
"""
Base.@nospecializeinfer function _search(@nospecialize(nominal::Model{Float64}), problem::TrimProblem,
                                         @nospecialize(baseline), @nospecialize(backend))
    build = nominal.deployment.build
    seeded = _lifted(nominal)
    executor = seeded.executor
    reader = _compile_reads(problem.reads, build, ServiceDual)
    decision_names = Symbol[keys(problem.guess)...]
    tolerance_names = Symbol[keys(problem.tolerances)...]
    _phase!(executor.cursor, :evaluation)   # `evaluate!` counts the seeded evaluations from 1

    # The return is checked again at the first seeded evaluation: a residual
    # function may answer another key set at `Dual`.
    checked = Ref(false)
    function eval!(r::Vector{Float64}, J, d::Vector{Float64})
        for group in _seed_groups(length(d), J !== nothing)
            decisions = _labeled_values(decision_names,
                                        ServiceDual[_seed(d[k], k, group) for k in eachindex(d)])
            # Over the defaults each time, so a leaf a branch leaves out keeps no
            # earlier iterate's value, as at the commit.
            _establish_condition!(executor, override(baseline, problem.condition(decisions)), build,
                                  :trim!)
            _hosted(evaluate!, seeded, :trim)
            residuals = problem.residuals(gather_reads(reader, executor), decisions)
            if !checked[]
                checked[] = true
                refuse_any(_check_equations(:residuals, residuals, problem.tolerances))
            end
            for (i, name) in enumerate(tolerance_names)
                r[i] = _readback!(J, i, getfield(residuals, name), group)
            end
        end
        nothing
    end

    lower, upper = _packed(problem.lower, problem.guess), _packed(problem.upper, problem.guess)
    tol = _packed(problem.tolerances, problem.tolerances)
    # Clamp the guess once: a backend return that never steps would hand back an
    # out-of-box guess, committed as converged with `saturated` empty.
    d0 = clamp.(_packed(problem.guess, problem.guess), lower, upper)
    (; d, status, n_evaluations, n_iterations) = solve(backend, eval!, d0, lower, upper, tol)
    r = zeros(length(tol))
    eval!(r, nothing, d)
    (; d, r, status, n_evaluations, n_iterations, saturated = _saturated(decision_names, d, lower, upper))
end

# --- the pieces the service is built out of --------------------------------------

# Design: §9.5, §14.8.
"""The fields of `named` as `Float64`s, in the order of `like`'s names."""
_packed(@nospecialize(named::NamedTuple), @nospecialize(like::NamedTuple)) =
    Float64[getfield(named, name) for name in keys(like)]

# Design: §14.8.
# Exact `==`, since the projection assigns the bound itself.
function _saturated(decision_names::Vector{Symbol}, d::Vector{Float64}, lower::Vector{Float64},
                    upper::Vector{Float64})
    out = Tuple{Symbol,Symbol}[]
    for i in eachindex(d)
        d[i] == lower[i] ? push!(out, (decision_names[i], :lower)) :
        d[i] == upper[i] && push!(out, (decision_names[i], :upper))
    end
    out
end

# Design: §13.4, §14.4, §14.8, D-262, D-319, D-482.
"""Return the `TrimReport` of `solved`, `_search`'s return, committing a converged solve."""
Base.@nospecializeinfer function _verdict!(@nospecialize(model::Model{Float64}),
                                           @nospecialize(nominal::Model{Float64}),
                                           problem::TrimProblem, @nospecialize(baseline),
                                           reader::Reader, solved::NamedTuple,
                                           @nospecialize(commit!))
    (; d, r, status, n_evaluations, n_iterations, saturated) = solved
    residual_names, check_names = keys(problem.tolerances), keys(problem.check_tolerances)
    solution = _labeled_values(keys(problem.guess), d)
    converged = _within(r, _packed(problem.tolerances, problem.tolerances))
    committed = committed_checks = nothing
    fired = Tuple{String,Symbol}[]
    if converged
        commit!(override(baseline, problem.condition(solution)))

        # Read right after the commit, since the counts reset at the next boundary
        # (§10.6, §14.5).
        events = model.executor.events
        append!(fired, events.names[events.count .> 0])
        isempty(fired) || @warn logline(TrimCommitEvents(events = fired))

        # On the nominal scratch, not the model, so `trim!` writes the model through
        # the commit alone. The restore overwrites every cell the setup wrote, and
        # `evaluate!` advances the ordinal, making this the second evaluation.
        _restore_state!(nominal.executor, checkpoint(model))
        _phase!(nominal.executor.cursor, :evaluation, 1)
        _hosted(evaluate!, nominal, :trim)
        gathered = gather_reads(reader, nominal.executor)
        committed = NamedTuple{residual_names}(problem.residuals(gathered, solution))
        outside = _out_of_tolerance(committed, problem.tolerances)
        isempty(outside) || @warn logline(TrimCommitResiduals(residuals = outside))

        committed_checks = NamedTuple{check_names}(problem.checks(gathered, solution))
        outside = _out_of_tolerance(committed_checks, problem.check_tolerances)
        isempty(outside) || @warn logline(TrimCommitChecks(checks = outside))
    end
    TrimReport(converged, solution, _labeled_values(residual_names, r),
               problem.tolerances::NamedTuple, committed,
               committed_checks, status, n_evaluations, n_iterations, saturated, fired)
end

_out_of_tolerance(@nospecialize(equations::NamedTuple), @nospecialize(tolerances::NamedTuple)) =
    Tuple{Symbol,Float64,Float64}[
        (name, Float64(getfield(equations, name)), tolerance)
        for (name, tolerance) in pairs(Keyed(tolerances)) if !(abs(getfield(equations, name)) ≤ tolerance)]
