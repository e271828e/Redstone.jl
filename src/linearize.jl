# The linearization service (§14.10): the tap set the author declares, the
# seeded pass over it, and the value it comes back as.
#
# Everything the pass needs already exists. The addressing is the read side's:
# a resolved tap is a compiled read entry (readers.jl), and a `StateRead`'s
# `xbuf` offset or a `CellRead`'s cell address is a write site as much as a
# read site, so the seeds go where the reads come from (D-272). The world is
# trim's: D-213's two-half scratch set, a nominal half that holds the frozen
# discrete cells and a seeded half at the service's own `Dual` scalar
# (trim.jl). What this file adds is the tap resolution with its five refusals,
# the passes of `width` directions, and the split of values from partials.
# Nothing here writes the model: both halves are scratch models, locals that die
# with the call, which is what makes linearization a pure query. Each call that
# runs model code is a stretch hosted on the scratch that runs it (model.jl's
# `_hosted`), so a throw there is a `StepError` with host `:linearize`.
#
# The service takes the `Model{Float64}` that holds the operating point
# (D-319). The simulation's method is sim.jl's: it gates on the lifecycle and
# takes its default point from `checkpoint(sim)`.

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
# Membership is checked at resolution, in the collecting form; here each list
# is checked to be a NamedTuple of selectors, as `reads` checks its own.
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
- `u`: the [root inputs](@ref g-root-input) to seed, as [`get_input_face`](@ref)
  selectors.
- `y`: the outputs to read, as [`get_output`](@ref) or [`get_output_face`](@ref)
  selectors.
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

# `gather` on a tap set evaluates its three read sets in turn, each refused as
# `gather` on a read set refuses it, so a snapshot refuses the `x` list's store
# selectors (§14.4, D-488). The simulation's method is sim.jl's forwarder.
gather(model::Model, tap_set::Taps) =
    (x = gather(model, tap_set.x), u = gather(model, tap_set.u), y = gather(model, tap_set.y))
gather(snapshot::Snapshot, tap_set::Taps) =
    (x = gather(snapshot, tap_set.x), u = gather(snapshot, tap_set.u), y = gather(snapshot, tap_set.y))

# `series` on a whole tap set is refused with its lists named (§11.2, D-488).
_not_a_read_set(::Taps) = throw(DiagnosticError(ReadSetMisuse(observed = Taps, reason = :tap_set)))

_tap_list(::Symbol, selectors::NamedTuple) = _reads(selectors)
_tap_list(list::Symbol, other) = throw(DiagnosticError(
    ReadSetMisuse(observed = typeof(other), reason = :not_a_tap_list, label = list)))

# --- the scalar, the width, the return (§14.10, D-272) --------------------------

"""
The service's own seeding tag (§9.4): what keeps a linearization activation
distinguishable from trim's (`TrimTag`), the probe's (`ProbeTag`) and a user's
own.
"""
struct LinearizeTag end

"The default number of seeded directions per pass (§14.10, D-272)."
const LINEARIZE_WIDTH = 8

"""The default width's scalar, pre-materializable: `build(m; activations = (Float64, LinearizeDual))` (§14.10, D-272)."""
const LinearizeDual = ForwardDiff.Dual{LinearizeTag,Float64,LINEARIZE_WIDTH}

# Design: §14.10, D-272, D-475.
# The fields are abstract, so a plain and a labeled value are one type and a
# method taking either compiles once (D-475).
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
# Declared here with no method; the ComponentArrays extension adds the one
# method (ext/RedstoneComponentArraysExt.jl). Without it, the error hint below
# names the package. The docstring and the hint load it with `import`, since
# `using` brings in the package's `Axis`, which clashes with Makie's.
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

# The module's `__init__`: the hint on a call to `labeled` while the extension
# is not loaded (D-475).
function __init__()
    Base.Experimental.register_error_hint(MethodError) do io, err, argument_types, kwargs
        err.f === labeled || return
        Base.get_extension(@__MODULE__, :RedstoneComponentArraysExt) === nothing || return
        print(io, "\n`labeled` comes from the ComponentArrays package — load it with " *
                  "`import ComponentArrays` beside Redstone")
    end
end

# --- the service (§14.10) -------------------------------------------------------

# Design: §9.7, §13.1, §14.6, §14.10, Appendix B, D-168, D-197, D-213, D-263,
# D-272, D-274, D-319, D-406, D-507.
# A pure query on scratch buffers. On a simulation the default operating point
# is `checkpoint(sim)`, through sim.jl's method. The nominal half is a
# `Float64` scratch model: by default the checkpoint restored, whose held cells are the frozen
# tier's (D-274); under `about`, the condition applied and checked total over
# the root inputs (§14.6), then one establishment round (D-213). The seeded half,
# at `Dual{LinearizeTag,Float64,width}`, is a scratch model with the
# operating point written as zero-partial constants and the frozen discrete
# cells copied from the nominal half (D-213). The seeds are one direction per
# `x` tap and per `u` tap, `x` first, each written at its resolved site, the
# state's `xbuf` slot or the root input's cell (D-272). Both halves die with
# the call, with no commit and no boundary zero. The `about` form's round, at
# round 1 as boundary zero's, and each pass, at phase `:evaluation`, are
# stretches hosted on their scratch with host `:linearize` and the pointer the
# boundary the operating point stands at,
# the checkpoint's frame or 0 under `about` (§13.4). `t0` is admitted only beside
# `about`, never silently ignored (Appendix B). The query is a read, so a model
# a simulation has claimed still answers it (D-319). The tap set's refusals:
# no discrete store in `x` (D-197), no unseedable root input in `u` (D-168,
# D-263), no two seeds at one site (D-272), with the reads' own refusals beside
# them (D-406). The tap set is three lists of selectors, declaring what
# linearization seeds and reads. The value parts give `ẋ₀` and `y₀`. The
# partials give `A` and `B` read at the state derivative, and `C` and `D` read
# at the `y` taps.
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

The default form is legal only while the model's status is `:consistent`, and is
refused as `ServiceLifecycle` otherwise. It is refused as `CheckpointMidFrame`
with the clock off a frame top, as [`checkpoint`](@ref) is.

The `about` form is legal at any status. Under it, a condition that does not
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
    # The default form inherits `checkpoint`'s precondition, gated here so the
    # refusal names `linearize` and `checkpoint` is left the mid-frame one.
    if about === nothing
        model_status = @atomic :acquire model.status
        model_status === :consistent || throw(DiagnosticError(ServiceLifecycle(
            op = :linearize, status = model_status, legal = [:consistent])))
        operating_point = checkpoint(model)
    else
        operating_point = nothing
    end
    _linearize(model, tap_set, operating_point, about, t0, width)
end

linearize(::Model, other; kw...) = throw(DiagnosticError(
    ArgumentInvalid(call = :linearize, argument = :taps, reason = :not_a_tap_set,
                    value = string(typeof(other)))))

# A model at another scalar: the operating point is a nominal world's (D-319).
linearize(::Model{T}, ::Taps; kw...) where {T} = throw(DiagnosticError(
    ArgumentInvalid(call = :linearize, reason = :non_nominal, value = "Model{$T}")))

# The two keyword refusals both methods make first (Appendix B, D-272).
function _check_linearize_call(about, t0, width::Int)
    width ≥ 1 || throw(DiagnosticError(ArgumentInvalid(
        call = :linearize, argument = :width, reason = :nonpositive_width, value = width)))
    about === nothing && t0 !== nothing && throw(DiagnosticError(ArgumentInvalid(
        call = :linearize, argument = :t0, reason = :t0_without_about)))
    nothing
end

# The query once the operating point is chosen: steps 2 to 6 above, on scratch
# models of `model`'s deployment. `operating_point` is the default form's
# state, `nothing` under `about` (D-319).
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
        # each root input's value written as it stands: the nominal cell holds
        # the declared type, so the seeded cell's write lifts it leaf by leaf,
        # no constructor runs and nothing can refuse (§7.1, §14.10, D-507, D-509)
        for face in build.structure.root_inputs
            value = gather_cell(nominal_exec.store, nominal_exec.act.layout.addr[("", face)])
            scatter_cell!(seeded_exec.store, act.layout.addr[("", face)], value)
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
            # a `y` tap admits any `Real` leaf, a `Bool` or an `Int` among them,
            # and its value enters the affine model as a float (D-475)
            y₀[i] = Float64(_readback!(C, D, i, _read(entry, seeded_exec), group, n_x))
        end
    end

    x_labels, u_labels, y_labels =
        keys(tap_set.x.selectors), keys(tap_set.u.selectors), keys(tap_set.y.selectors)
    Linearization(ẋ₀, site_values[1:n_x], site_values[n_x+1:N], y₀,
                  A, B, C, D, x_labels, u_labels, y_labels)
end

# --- the pieces the service is built out of --------------------------------------

# The scratch clock at the operating point: `t` in the executor's scalar, the
# origin exact as everywhere, on the deployment's lattice (§12.6, D-457).
function _set_clock!(exec::Executor{T}, t::Float64, t₀::Rational{Int},
                     deployment::Deployment) where {T}
    _set_origin!(exec.clock, t₀, deployment.lattice.unit)
    exec.clock.t = T(t)
    nothing
end

# What each list admits (§14.10, D-272).
_tap_kind(::Val{:x}) = GetState
_tap_kind(::Val{:u}) = GetInputFace
_tap_kind(::Val{:y}) = Union{GetOutput,GetOutputFace}

# Which of `x`/`u`/`y` a selector addresses, by its kind (§14.10).
_tap(::Union{GetState,GetDeriv}) = :x  # COV_EXCL_LINE
_tap(::Union{GetOutput,GetOutputFace}) = :y  # COV_EXCL_LINE
_tap(::GetInputFace) = :u  # COV_EXCL_LINE
# A mode has no derivative, so no list takes `get_mode` and it addresses none (D-490).
_tap(::GetMode) = nothing  # COV_EXCL_LINE

# One `TapResolution` off a tap, for the tap set's own reasons: the read as
# authored, as readers.jl's `_reader_violation` spells it, and the tap set. A
# refusal the read's own resolution raised stays its `ReadResolution`.
_tap_violation(read::MountedRead, reason::Symbol; kw...) =
    _tap_violation(read.label, read.authored, read.mount, reason;
                   field = read.face === nothing ? read.head : read.face, kw...)

# The kind check's form, before the selector is rebased.
_tap_violation(label::Symbol, authored, mount::String, reason::Symbol; kw...) =
    TapResolution(; label = label, selector = _spell(authored), reason = reason,
                  mount = mount, tap = _tap(authored),
                  path = _mounted_path(mount, _selpath(authored)),
                  leaf = _leaf_string(authored), kw...)

"""
    _resolve_taps(tap_set, build, T) → (x_entries, u_entries, y_entries)

Resolve the three lists in §13.1's collecting form, one `DiagnosticError` with
every violation. The checks run at the nominal activation, so every payload
carries nominal types; the entries returned are the seeded activation's. An `x`
entry is its `xbuf` site paired with the `DerivRead` its row is read through,
a `u` entry the root input's `CellRead`, a `y` entry its cell's. A second `x`
or `u` tap at a site already seeded is refused naming the earlier label, since
its seed would overwrite the first; `y` taps are reads and may repeat.

Each list is mounted (§14.9, D-277). The kind check reads the selector as
authored and runs before the rebase, and everything after it reads the rebased
selector: a `get_output_face` in the `y` list is admitted, and seeded, as the
`get_output` of its producer. A `get_input_face` in the `u` list whose face a
component feeds arrives as that producer's `get_output` too, and its seeding
refuses it (D-516). A mount chain
that fails is reported once, for every list that carries it. The rebase in
readers.jl adds its own refusals to the same error, `:no_input_face` among
them (D-277).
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

# A seed site's identity (D-272): an `x` entry's `xbuf` slot and a `u` entry's
# location, the one slot its leaf has, so every spelling of a leaf names one
# site, `[3]` and `[1,2]` on one matrix among them. A `y` entry is a read, not a
# seed, and has none.
_site_key(::Val{:x}, entry::Tuple{Int,DerivRead}) = first(entry)
_site_key(::Val{:u}, entry::CellRead) = entry.addr
_site_key(::Val{:y}, ::CellRead) = nothing

# A seed is a `Float64` direction written into one slot, so a seeded tap lands on
# a `Float64` leaf. A non-`Real` leaf is the vector tap, checked before the
# leaf's type so that an unindexed `SVector` reads as one. Whether the leaf
# follows the seeded scalar is read at the seeded activation, by the `u` list.
function _check_seedable(read::MountedRead, leaf_type::Type, diags::Vector{Diagnostic})
    leaf_type <: Real ||
        return (push!(diags, _tap_violation(read, :vector_tap; declared = leaf_type)); false)
    leaf_type === Float64 ||
        return (push!(diags, _tap_violation(read, :unseedable; declared = leaf_type)); false)
    true
end

# The `x` list: a discrete store is refused with its tier in hand (D-197).
_seeded_tap(::Val{:x}, ::StoreRead, ::GetState, read::MountedRead, ::Build, ::Activation,
            diags::Vector{Diagnostic}) =
    (push!(diags, _tap_violation(read, :discrete_state)); nothing)

# The `x` list's continuous leaf: the offset is `T`-independent (§9.2), so the
# seeded entries are the nominal one retyped. The seed site is the leaf's slot
# in `xbuf`, its location's offset plus one.
function _seeded_tap(::Val{:x}, entry::StateRead{P}, ::GetState, read::MountedRead,
                     ::Build, ::Activation{T}, diags::Vector{Diagnostic}) where {P,T}
    _check_seedable(read, P, diags) || return nothing
    (entry.offset + 1, DerivRead{retype(T, P)}(entry.offset))
end

# The `u` list: the root input's cell follows the seeded scalar only when every
# consumer tolerates it, D-168's meet. A consumer whose entry refuses the walked
# type is a pinning consumer, build.jl's `pinning_consumers` at this
# activation's scalar (D-468), named with its tier and its declared entry: a continuous
# one pins by declaration (D-263), a discrete one by tier (§8.2). The entry is
# named with its `NoFeedthrough` stripped, which has no part in the pinning
# (§8.2). The face is the root input the mount step landed on, so the meet is
# right at a mount (D-277). An unpinned root input's leaf takes the seed where
# it follows the scalar, its slot at the seeded activation holding `T`.
function _seeded_tap(::Val{:u}, entry::CellRead, ::GetInputFace, read::MountedRead,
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
    # The refusal names the root input the pinning consumers read, not the face
    # the read was authored against.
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

# The `u` list's fed face: its chain lands on the port of the component that
# feeds it, and a seed goes into a root input alone, so it is refused with that
# port (D-516).
_seeded_tap(::Val{:u}, ::CellRead, selector::GetOutput, read::MountedRead, ::Build,
            ::Activation, diags::Vector{Diagnostic}) =
    (push!(diags, _tap_violation(read, :internally_wired; producer = (selector.path, read.head)));
     nothing)

# Where a leaf stops following the scalar, between the root input's declared type
# `P` and its seeded cell's `S`: the first part along the chain the seeded
# activation leaves as declared, as the nearest struct that holds it and the
# steps from that struct to it, or `P` alone where the whole cell keeps its type
# (§14.10, D-510). A tuple, a `NamedTuple` or an `SArray` takes its type from its
# parts and fixes nothing, so the steps start at the struct above it, or at `P`.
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

# The `y` list: any `Real` leaf is readable, `Float64` or not, since a row is a
# read and not a seed. A `Real` the walk stores whole, as `BigFloat`, reads so
# too, the one opaque leaf with a tap (D-514). A `get_output_face` arrives
# rebased to its producer's port.
function _seeded_tap(::Val{:y}, entry::CellRead, selector::GetOutput, read::MountedRead,
                     ::Build, act::Activation, diags::Vector{Diagnostic})
    leaf_type = _port_type(entry.addr)
    leaf_type <: Real ||
        return (push!(diags, _tap_violation(read, :vector_tap; declared = leaf_type));
                nothing)
    CellRead(_location(act.layout.addr[(selector.path, read.head)], Tuple(read.steps)))
end

# The value at a seed site before any seed is written.
_site_value(exec::Executor, site::Int) = ForwardDiff.value(exec.xbuf[site])
_site_value(exec::Executor, site::CellRead) = ForwardDiff.value(_read(site, exec))

# One seed: the site's value with the unit partial in slot `pos`, or all-zero
# partials when `pos` is zero and the site is outside the pass's group.
_seed(::Type{ForwardDiff.Dual{TG,Float64,W}}, site_value::Float64, pos::Int) where {TG,W} =
    ForwardDiff.Dual{TG}(site_value, ForwardDiff.Partials(ntuple(j -> Float64(j == pos), Val(W))))

_seed_site!(exec::Executor, site::Int, seed) = (exec.xbuf[site] = seed; nothing)
# A root input's leaf at its location: one store into one slot, the one-leaf form
# of the whole-value write, so no value of the cell's type is built (§14.10).
_seed_site!(exec::Executor, site::CellRead, seed) = scatter_cell!(exec.store, site.addr, seed)

# One row of a matrix pair out of one read: the group's partials into the `x`
# matrix's or the `u` matrix's column, the value returned. A frozen `Float64`
# read carries no partials, and its row is zero.
function _readback!(state_matrix::Matrix{Float64}, input_matrix::Matrix{Float64}, i::Int,
                    reading, group, n_x::Int)
    for (pos, k) in enumerate(group)
        partial = reading isa ForwardDiff.Dual ? ForwardDiff.partials(reading, pos) : 0.0
        k ≤ n_x ? (state_matrix[i, k] = partial) : (input_matrix[i, k - n_x] = partial)
    end
    ForwardDiff.value(reading)
end
