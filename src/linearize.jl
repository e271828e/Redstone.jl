# The linearization service: the tap set, the seeded passes over it and the
# value they return. A resolved tap is a compiled read entry from readers.jl.
# The two-half scratch world is trim.jl's, on model.jl's `_scratch`,
# `_establish_frozen!` and `_hosted`. The simulation's method is sim.jl's.
# Design: §14.10, D-213, D-272, D-319.

# --- the tap set (§14.10) ------------------------------------------------------

# Design: §14.4, §14.10, Appendix B, D-272.
"""
    Taps

The [tap set](@ref g-taps) of three [read sets](@ref g-read-set) that
linearization seeds and reads.

[`taps`](@ref) returns it, [`linearize`](@ref) takes it, and [`at`](@ref)
mounts it below a prefix. A tap set holds these fields, each a [`Reads`](@ref).

- `x`: the continuous state leaves to seed.
- `u`: the [root inputs](@ref g-root-input) to seed.
- `y`: the outputs to read.

Their labels become the axes of the matrices `linearize` returns.
"""
struct Taps{X<:Reads,U<:Reads,Y<:Reads}
    x::X
    u::U
    y::Y
end

# Design: §14.10, D-272.
"""
    taps(; x = (;), u = (;), y = (;)) -> Taps

Return the [tap set](@ref g-taps) a linearization seeds and reads, built from
three labeled [selector](@ref g-selector) lists.

A tap set is what [`linearize`](@ref) takes. Each list is a `NamedTuple` of
selectors, and its labels become the axes of the returned matrices. Each list
takes only what its bullet names. Every tap names one scalar leaf.

`taps` checks only that each list is a `NamedTuple` of selectors, and refuses
anything else as `ReadSetMisuse`. `linearize` checks membership and the rest
when it resolves the taps against its build, and refuses them as
`TapResolution`, beside the selectors' own `ReadResolution` and `PathResolution`
failures.

# Keywords

- `x`: the continuous state leaves to seed, as [`get_state`](@ref) selectors.
- `u`: the [root inputs](@ref g-root-input) to seed, as [`get_input`](@ref)
  selectors.
- `y`: the outputs to read, as [`get_output`](@ref) selectors.
"""
taps(; x = (;), u = (;), y = (;)) = Taps(_tap_list(:x, x), _tap_list(:u, u), _tap_list(:y, y))

# Design: §14.10, D-277, D-278.
"""
    at(prefix::AbstractString, tap_set::Taps) -> Taps

Scope a [tap set](@ref g-taps) under `prefix`, so that its paths resolve below
that path.

[`taps`](@ref) builds a tap set. Each of its lists takes
`prefix` at the front of its [mount chain](@ref g-mounting), and the labels are
unchanged. An empty prefix is refused as `ReadSetMisuse`, from `at` on the
lists.
"""
at(prefix::AbstractString, tap_set::Taps) =
    Taps(at(prefix, tap_set.x), at(prefix, tap_set.u), at(prefix, tap_set.y))

# Design: §14.4, D-488.
gather(model::Model, tap_set::Taps) =
    (x = gather(model, tap_set.x), u = gather(model, tap_set.u), y = gather(model, tap_set.y))
gather(snapshot::Snapshot, tap_set::Taps) =
    (x = gather(snapshot, tap_set.x), u = gather(snapshot, tap_set.u), y = gather(snapshot, tap_set.y))

# Design: §11.2, D-488.
_not_a_read_set(::Taps) = throw(DiagnosticError(ReadSetMisuse(observed = Taps, reason = :tap_set)))

_tap_list(::Symbol, selectors::NamedTuple) = _reads(selectors)
_tap_list(list::Symbol, other) = throw(DiagnosticError(
    ReadSetMisuse(observed = typeof(other), reason = :not_a_tap_list, label = list)))

# --- the scalar, the width, the return (§14.10, D-272) --------------------------

# Design: §9.4.
"""The tag that keeps a linearization activation apart from any other's."""
struct LinearizeTag end

# Design: §14.10, D-272.
"The default number of seeded directions per pass."
const LINEARIZE_WIDTH = 8

# Design: §14.10, D-272.
"""The default width's scalar, which a build can list in `activations`."""
const LinearizeDual = ForwardDiff.Dual{LinearizeTag,Float64,LINEARIZE_WIDTH}

# Design: §14.10, D-272, D-475.
# The fields are abstract, so a plain and a labeled value are one type and a
# method taking either compiles once.
"""
    Linearization

The result of a linearization, holding the operating point and the four
Jacobians, labeled by the [taps](@ref g-taps).

[`linearize`](@ref) returns it, its arrays plain `Vector{Float64}`s and
`Matrix{Float64}`s ordered by the tap labels. [`labeled`](@ref) returns it
with the same arrays as component arrays under those labels. A
`Linearization` holds these fields.

- `x₀`, `u₀`: the seeded states and [root inputs](@ref g-root-input) at the
  operating point, in the order of the `x` and `u` labels.
- `ẋ₀`: the state derivative at the operating point, in the order of the `x`
  labels.
- `y₀`: the outputs read at the operating point, in the order of the `y`
  labels, each converted to `Float64`.
- `A`, `B`, `C`, `D`: the Jacobians of `ẋ` and `y` with respect to `x` and
  `u`, their rows and columns ordered by the labels.
- `x_labels`, `u_labels`, `y_labels`: the three label tuples.

Every entry is exact to round-off, and none is a finite difference.
"""
struct Linearization
    ẋ₀::AbstractVector{Float64}
    x₀::AbstractVector{Float64}
    u₀::AbstractVector{Float64}
    y₀::AbstractVector{Float64}
    A::AbstractMatrix{Float64}
    B::AbstractMatrix{Float64}
    C::AbstractMatrix{Float64}
    D::AbstractMatrix{Float64}
    x_labels::Tuple{Vararg{Symbol}}
    u_labels::Tuple{Vararg{Symbol}}
    y_labels::Tuple{Vararg{Symbol}}
end

# Design: §14.10, D-475.
# The one method is ext/RedstoneComponentArraysExt.jl's. The docstring and the
# hint load the package with `import`, since `using` brings in its `Axis`, which
# clashes with Makie's.
"""
    labeled(linearization::Linearization) -> Linearization

Return the linearization with its arrays labeled by the [taps](@ref g-taps).

The method comes from the ComponentArrays package, loaded beside Redstone with
`import ComponentArrays`. The vectors become `ComponentVector`s and the matrices
`ComponentMatrix`es, so `A[:h, :γ]` reads an entry by its labels and
`A[(:V, :γ), (:V, :γ)]` a block. An empty tap list is the exception. Its vector
stays a plain `Vector{Float64}`, and a matrix both of whose lists are empty
stays a plain `Matrix{Float64}`. A matrix with one empty list is a
`ComponentMatrix` with no rows or no columns. The label tuples are unchanged,
and a value labeled already is labeled again the same way.

The arithmetic of component arrays goes by position. A product or a sum of two
of them never checks that their labels agree. `==` between a component vector
and a plain one is `false`, so compare them with `collect` or `≈`.
"""
function labeled end

# Design: §11.2, D-475.
# The image holds whatever counts and flag the precompile workload left.
function __init__()
    LOG_MAPPED[] = LOG_KEPT[] = 0
    LOG_EXITING[] = false
    atexit(_keep_logs_mapped)
    Base.Experimental.register_error_hint(MethodError) do io, err, argument_types, kwargs
        err.f === labeled || return
        Base.get_extension(@__MODULE__, :RedstoneComponentArraysExt) === nothing || return
        print(io, "\n`labeled` comes from the ComponentArrays package — load it with " *
                  "`import ComponentArrays` beside Redstone")
    end
end

# --- the service (§14.10) -------------------------------------------------------

# Design: §9.7, §13.1, §13.4, §14.6, §14.10, Appendix B, D-168, D-197, D-213,
# D-263, D-272, D-274, D-319, D-406, D-507.
"""
    linearize(model::Model{Float64}, tap_set::Taps; about = nothing, t0 = nothing,
              width::Int = 8) -> Linearization

Return the linearization of the model at an operating point.

`linearize` returns the Jacobians `A`, `B`, `C` and `D` of the model about an
operating point, as a [`Linearization`](@ref). It is a pure query. It works on
[scratch](@ref g-scratch) [stores](@ref g-store) and commits nothing. It runs no
[boundary zero](@ref g-boundary-zero) and never writes the model. A model a
[`Simulation`](@ref) has claimed still answers, since the query only reads it.
It is not safe to query while that simulation runs. Call the simulation's method
then, which refuses.

By default the operating point is `checkpoint(model)`, the model's state at the
[frame top](@ref g-frame) its clock rests on, at that clock's time. `about`, a
[condition](@ref g-condition), places the operating point anywhere else, at time
`t0`. The condition is applied over the declared defaults, and one
[sweep](@ref g-sweep) with every discrete output stage run then sets the
discrete outputs.

The [tap set](@ref g-taps), built by [`taps`](@ref), names the axes. `linearize`
seeds one direction per `x` tap and per `u` tap, and evaluates the model with
dual numbers. States and [root inputs](@ref g-root-input) that no tap names sit
constant at the operating point. The discrete [tier](@ref g-tier) is held.

The `width` changes the grouping, never the answer. The default width's scalar
is `LinearizeDual`, so a build that lists it in `activations` makes no
[activation](@ref g-activation) at the call, for any tap set. Julia still
compiles each new tap set's shape once.

The default form is legal only while the model is consistent, and is refused as
`ServiceLifecycle` otherwise. It is refused as `CheckpointMidFrame`
with the clock off a frame top, as [`checkpoint`](@ref) is.

The `about` form is legal whether or not the model is consistent. Under it, a condition that does not
resolve is refused as `ConditionResolution`, `PathResolution`,
`DuplicateConditionLeaf` or `ConditionNodeMisuse`, the diagnostics resolution
raises. A root input it leaves without a value is refused as
`UninitializedInputs`.

`linearize` resolves the taps in one
[collecting](@ref g-collect-the-checks-fail-the-evaluations-fast) pass, and
refuses their faults together as `TapResolution`, beside the
[selectors](@ref g-selector)' own `ReadResolution` and `PathResolution`
failures. The faults are a member in the wrong list, a discrete state in `x`, a
tap that is not one scalar, a root input that cannot be seeded, and a second tap
on one seeded site.

A `t0` without `about`, a `t0` that is not an exact time as [`init!`](@ref)
takes one, a `width` below 1, a second argument that is not a tap set, and a
model at a scalar type other than `Float64` are refused as `ArgumentInvalid`.

A throw of model code inside an evaluation, an `InterruptException` included,
arrives as a `StepError` with host `:linearize`, naming the
[component](@ref g-component), the function and the round or evaluation where it
stood. Its `boundary` is the one the operating point stands at, the
checkpoint's frame or 0 under `about`. It leaves the model as it was.

# Keywords

- `about`: a condition placing the operating point, or `nothing` for
  `checkpoint(model)`.
- `t0`: the time of the `about` operating point, held exact as `init!`'s, `0`
  when `nothing`, allowed only beside `about`.
- `width`: how many directions one evaluation seeds, at least 1, by default 8.
"""
function linearize(model::Model{Float64}, tap_set::Taps; about = nothing,
                   t0 = nothing, width::Int = LINEARIZE_WIDTH)
    _check_linearize_call(about, t0, width)
    # Gated here so the refusal names `linearize`, and `checkpoint` is left the
    # mid-frame one.
    if about === nothing
        _assert_consistent(model, :linearize)
        operating_point = checkpoint(model)
    else
        operating_point = nothing
    end
    _linearize(model, tap_set, operating_point, about, t0, width)
end

linearize(::Model, other; kw...) = throw(DiagnosticError(
    ArgumentInvalid(call = :linearize, argument = :taps, reason = :not_a_tap_set,
                    value = string(typeof(other)))))

# Design: D-319.
linearize(::Model{T}, ::Taps; kw...) where {T} = throw(DiagnosticError(
    ArgumentInvalid(call = :linearize, reason = :non_nominal, value = "Model{$T}")))

# Design: Appendix B, D-272.
"""Throw the two keyword refusals both `linearize` methods make first."""
function _check_linearize_call(about, t0, width::Int)
    width ≥ 1 || throw(DiagnosticError(ArgumentInvalid(
        call = :linearize, argument = :width, reason = :nonpositive_width, value = width)))
    about === nothing && t0 !== nothing && throw(DiagnosticError(ArgumentInvalid(
        call = :linearize, argument = :t0, reason = :t0_without_about)))
    nothing
end

# Design: §7.1, §14.10, D-319, D-507, D-509.
"""The query at `operating_point`, the default form's state or `nothing` under `about`."""
function _linearize(model::Model{Float64}, tap_set::Taps, operating_point, about, t0,
                    width::Int)
    build = model.deployment.build
    T = ForwardDiff.Dual{LinearizeTag,Float64,width}
    (x_entries, u_entries, y_entries) = _resolve_taps(tap_set, build, T)

    # --- the nominal half (D-213) ------------------------------------------------
    nominal = _scratch(model, Float64)
    nominal_exec = nominal.exec
    if about === nothing
        _restore_state!(nominal_exec, operating_point)   # the held cells are the frozen tier's (D-274)
        # the boundary the operating point stands at, which the passes' throws name (§13.4)
        entry_boundary = _frames_to(operating_point.deployment, operating_point.t, operating_point.t₀)
    else
        origin = _origin(:linearize, something(t0, 0), model.deployment)
        _set_origin!(nominal_exec.clock, origin, model.deployment.lattice.unit)
        plan = resolve_condition(about, build, Float64)
        assert_total(plan, build.structure, :linearize)   # (§14.6): before any evaluation
        apply!(nominal_exec, plan)
        entry_boundary = 0
        # the establishing round, a stretch hosted on the nominal scratch (§13.4)
        _hosted(nominal, entry_boundary, :linearize) do nominal
            _establishment_round!(nominal)
        end
    end

    # --- the seeded half ---------------------------------------------------------
    act = activation(build, T)
    seeded = _scratch(model, T)
    seeded_exec = seeded.exec
    if about === nothing
        copyto!(seeded_exec.xbuf, operating_point.x)   # zero partials throughout
        _restore_stores!(seeded_exec, operating_point)
        # The seeded cell's write lifts the declared value leaf by leaf, so no
        # constructor runs and nothing can refuse.
        for face in build.structure.root_inputs
            value = gather_cell(nominal_exec.table, nominal_exec.act.layout.addr[("", face)])
            scatter_cell!(seeded_exec.table, act.layout.addr[("", face)], value)
        end
        _set_clock!(seeded_exec, operating_point.t, operating_point.t₀, model.deployment)
    else
        _set_origin!(seeded_exec.clock, origin, model.deployment.lattice.unit)
        apply!(seeded_exec, resolve_condition(about, build, T))
    end
    _establish_frozen!(seeded_exec, act, nominal_exec, build)

    # --- the passes --------------------------------------------------------------
    n_x, n_u, n_y = length(x_entries), length(u_entries), length(y_entries)
    N = n_x + n_u
    sites = Any[first.(x_entries); u_entries]
    site_values = Float64[_site_value(seeded_exec, site) for site in sites]
    ẋ₀, y₀ = Vector{Float64}(undef, n_x), Vector{Float64}(undef, n_y)
    A, B = zeros(n_x, n_x), zeros(n_x, n_u)
    C, D = zeros(n_y, n_x), zeros(n_y, n_u)
    _phase!(seeded_exec.cursor, :evaluation)   # `evaluate!` counts the passes from 1
    for group in (N == 0 ? (1:0,) : Iterators.partition(1:N, width))
        for (k, site) in enumerate(sites)
            pos = k in group ? k - first(group) + 1 : 0
            _seed_site!(seeded_exec, site, _seed(T, site_values[k], pos))
        end
        _hosted(evaluate!, seeded, entry_boundary, :linearize)
        for (i, (_, entry)) in enumerate(x_entries)
            ẋ₀[i] = _readback!(A, B, i, _read(entry, seeded_exec), group, n_x)
        end
        for (i, entry) in enumerate(y_entries)
            # A `y` tap may read a `Bool` or an `Int` leaf (D-475).
            y₀[i] = Float64(_readback!(C, D, i, _read(entry, seeded_exec), group, n_x))
        end
    end

    x_labels, u_labels, y_labels =
        keys(tap_set.x.selectors), keys(tap_set.u.selectors), keys(tap_set.y.selectors)
    Linearization(ẋ₀, site_values[1:n_x], site_values[n_x+1:N], y₀,
                  A, B, C, D, x_labels, u_labels, y_labels)
end

# --- the pieces the service is built out of --------------------------------------

# Design: §12.6, D-457.
function _set_clock!(exec::Executor{T}, t::Float64, t₀::Rational{Int},
                     deployment::Deployment) where {T}
    _set_origin!(exec.clock, t₀, deployment.lattice.unit)
    exec.clock.t = T(t)
    nothing
end

# Design: §14.10, D-272.
_tap_kind(::Val{:x}) = GetState
_tap_kind(::Val{:u}) = GetInput
_tap_kind(::Val{:y}) = GetOutput

# Design: §14.10, D-490.
_tap(::Union{GetState,GetDeriv}) = :x  # COV_EXCL_LINE
_tap(::GetOutput) = :y  # COV_EXCL_LINE
_tap(::GetInput) = :u  # COV_EXCL_LINE
_tap(::GetMode) = nothing  # COV_EXCL_LINE

"""The `TapResolution` of the tap set's own refusal of `read`."""
_tap_violation(read::MountedRead, reason::Symbol; kw...) =
    _tap_violation(read.label, read.authored, read.mount, reason;
                   field = read.face === nothing ? read.head : read.face, kw...)

"""The form the kind check calls, before the selector is rebased."""
_tap_violation(label::Symbol, authored, mount::String, reason::Symbol; kw...) =
    TapResolution(; label = label, selector = _spell(authored), reason = reason,
                  mount = mount, tap = _tap(authored),
                  path = _mounted_path(mount, authored.path),
                  leaf = _leaf_string(authored), kw...)

# Design: §13.1, §14.9, D-277, D-516.
# The checks run at the nominal activation, so every payload carries nominal
# types. The kind check reads the selector as authored, before the rebase.
"""
Return the seeded `x`, `u` and `y` entries, an `x` entry as its `xbuf` slot and
`DerivRead`, or throw every violation in one `DiagnosticError`.
"""
function _resolve_taps(tap_set::Taps, build::Build, ::Type{T}) where {T}
    nominal_act, act = activation(build, Float64), activation(build, T)
    diags = Diagnostic[]
    seeded_by = Dict{Any,Symbol}()       # seed site => the label that seeds it
    failed_prefixes = Set{Tuple{Vararg{String}}}()
    entries = map((:x, :u, :y)) do list
        resolved = Any[]
        read_set = getfield(tap_set, list)
        read_set.prefixes in failed_prefixes && return resolved
        mount_point = _mount(read_set.prefixes, build, diags)
        mount_point === nothing && (push!(failed_prefixes, read_set.prefixes); return resolved)
        for (label, authored) in pairs(read_set.selectors)
            if !(authored isa _tap_kind(Val(list)))
                push!(diags, _tap_violation(label, authored, first(mount_point), :tap_kind;
                                            list = list))
                continue
            end
            read = _rebase(authored, label, mount_point..., build, diags)
            read === nothing && continue
            nominal_entry = _resolve_selector(read.selector, read, build, nominal_act, diags)
            nominal_entry === nothing && continue
            entry = _seeded_tap(Val(list), nominal_entry, read.selector, read, build, act, diags)
            entry === nothing && continue
            site = _site_key(Val(list), entry)
            if site !== nothing && haskey(seeded_by, site)
                push!(diags, _tap_violation(read, :duplicate_site;
                                            duplicate_of = seeded_by[site]))
                continue
            end
            site === nothing || (seeded_by[site] = read.label)
            push!(resolved, entry)
        end
        resolved
    end
    isempty(diags) || throw(DiagnosticError(diags))
    entries
end

# Design: D-272.
"""The site an entry seeds, one per leaf whatever its spelling, or `nothing` for `y`."""
_site_key(::Val{:x}, entry::Tuple{Int,DerivRead}) = first(entry)
_site_key(::Val{:u}, entry::CellRead) = entry.addr
_site_key(::Val{:y}, ::CellRead) = nothing

# The `Real` check runs first, so an unindexed `SVector` reads as a vector tap.
"""Collect why `read` cannot take a `Float64` seed, and return whether it can."""
function _check_seedable(read::MountedRead, leaf_type::Type, diags::Vector{Diagnostic})
    leaf_type <: Real ||
        return (push!(diags, _tap_violation(read, :vector_tap; declared = leaf_type)); false)
    leaf_type === Float64 ||
        return (push!(diags, _tap_violation(read, :unseedable; declared = leaf_type)); false)
    true
end

# Design: D-197.
"""The tap's entry at the seeded activation, or `nothing` with its violation in `diags`."""
_seeded_tap(::Val{:x}, ::StoreRead, ::GetState, read::MountedRead, ::Build, ::Activation,
            diags::Vector{Diagnostic}) =
    (push!(diags, _tap_violation(read, :discrete_state)); nothing)

# Design: §9.2.
# The offset is `T`-independent, so the seeded entry is the nominal one retyped.
function _seeded_tap(::Val{:x}, entry::StateRead{P}, ::GetState, read::MountedRead,
                     ::Build, ::Activation{T}, diags::Vector{Diagnostic}) where {P,T}
    _check_seedable(read, P, diags) || return nothing
    (entry.offset + 1, DerivRead{retype(T, P)}(entry.offset))
end

# Design: §8.2, D-168, D-263, D-277, D-468.
function _seeded_tap(::Val{:u}, entry::CellRead, ::GetInput, read::MountedRead,
                     build::Build, act::Activation{T}, diags::Vector{Diagnostic}) where {T}
    structure = build.structure
    face = read.head
    _check_seedable(read, _port_type(entry.addr), diags) || return nothing
    k = findfirst(==(face), structure.root_inputs)
    root_type = structure.root_types[k]
    walked_type = _walked_type(T, root_type)
    pinning = Tuple{String,Symbol,Any}[
        (consumer.path, Symbol(tier_word(consumer.tier)),
         _unmarked(_keyed(invoke_declaration(u_types, structure.components[index_of(structure, consumer.path)].instance),
                          default_name(u_types))[consumer.port]))
        for consumer in pinning_consumers(structure, T)[k]]
    addr = act.layout.addr[("", face)]
    # The seeded cell's type is the meet's own witness.
    isempty(pinning) == (_port_type(addr) === walked_type) || throw(InternalInvariant(
        "root input `$face`: the meet names $(length(pinning)) pinning consumer(s) and the " *
        "seeded cell is $(_port_type(addr)), against the walked $walked_type"))
    # The refusal names the root input the pinning consumers read, not the
    # authored face.
    isempty(pinning) ||
        return (push!(diags, _tap_violation(read, :unseedable; field = read.head,
                                            declared = root_type, pinning = pinning));
                nothing)
    chain = Tuple(read.steps)
    site = _location(addr, chain)
    _port_type(site) === T && return CellRead(site)
    push!(diags, _tap_violation(read, :unseedable; field = read.head,
                                _fixed_part(root_type, _port_type(addr), chain)...))
    nothing
end

# Design: D-516.
# Reached from a `get_input` the kind check admitted: a fed input arrives
# rebased to its producer's `get_output`, and a seed goes into a root input
# alone.
_seeded_tap(::Val{:u}, ::CellRead, selector::GetOutput, read::MountedRead, ::Build,
            ::Activation, diags::Vector{Diagnostic}) =
    (push!(diags, _tap_violation(read, :internally_wired; producer = (selector.path, read.head)));
     nothing)

# Design: §14.10, D-510.
"""
The first part along `chain` that `S` keeps as `P` declares it, as its nearest
struct `declared` and the `step` to it, or `(declared = P,)` for the whole cell.
"""
function _fixed_part(::Type{P}, ::Type{S}, chain::Tuple) where {P,S}
    landed(cell_type, k) = first(_leaves_before(cell_type, chain[1:k]))
    k = findfirst(k -> landed(P, k) === landed(S, k), 0:length(chain)) - 1
    k == 0 && return (declared = P,)
    holder = k - 1
    while holder > 0 && landed(P, holder) <: Union{Tuple,NamedTuple,SArray}
        holder -= 1
    end
    (declared = landed(P, holder), step = join(_step_string(step) for step in chain[holder+1:k]))
end

function _seeded_tap(::Val{:y}, entry::CellRead, selector::GetOutput, read::MountedRead,
                     ::Build, act::Activation, diags::Vector{Diagnostic})
    leaf_type = _port_type(entry.addr)
    leaf_type <: Real ||
        return (push!(diags, _tap_violation(read, :vector_tap; declared = leaf_type));
                nothing)
    CellRead(_location(act.layout.addr[(selector.path, read.head)], Tuple(read.steps)))
end

_site_value(exec::Executor, site::Int) = ForwardDiff.value(exec.xbuf[site])
_site_value(exec::Executor, site::CellRead) = ForwardDiff.value(_read(site, exec))

"""The seed of `site_value`, its unit partial in slot `pos`, all zero when `pos` is 0."""
_seed(::Type{ForwardDiff.Dual{TG,Float64,W}}, site_value::Float64, pos::Int) where {TG,W} =
    ForwardDiff.Dual{TG}(site_value, ForwardDiff.Partials(ntuple(j -> Float64(j == pos), Val(W))))

_seed_site!(exec::Executor, site::Int, seed) = (exec.xbuf[site] = seed; nothing)
# Design: §14.10.
# One store into one slot, so no value of the cell's type is built.
_seed_site!(exec::Executor, site::CellRead, seed) = scatter_cell!(exec.table, site.addr, seed)

# A frozen `Float64` read carries no partials, and its row is zero.
"""Write the group's partials of `reading` into row `i`, and return its value."""
function _readback!(state_matrix::Matrix{Float64}, input_matrix::Matrix{Float64}, i::Int,
                    reading, group, n_x::Int)
    for (pos, k) in enumerate(group)
        partial = reading isa ForwardDiff.Dual ? ForwardDiff.partials(reading, pos) : 0.0
        k ≤ n_x ? (state_matrix[i, k] = partial) : (input_matrix[i, k - n_x] = partial)
    end
    ForwardDiff.value(reading)
end
