# The diagnostic layer (§13.1, §13.2, Appendix C, D-058, D-214, D-215): the
# closed kind set the build and the services raise, and the carrier that moves
# it. A payload holds paths and names as strings and symbols, never component
# instances or model types. The declared and observed port types are the
# exception. The runtime warning kinds sit in their own section below, beside
# `EmptyGreedyClaim`; their cells and `KINDS` are `src/dataplane.jl`'s.

# Design: §13.2, Appendix B, Appendix C.
"""
    Diagnostic

The abstract type of every diagnostic, the plain value a refusal or a warning
carries.

Each [kind](@ref g-kind) is a struct under `Diagnostic`, and the struct's fields
are its [payload](@ref g-payload). [`warnings`](@ref) returns a
`Vector{Diagnostic}`.
"""
abstract type Diagnostic end

# Design: §13.2, D-214.
"""The kinds of warning severity, logged or accounted and never thrown."""
abstract type Warning <: Diagnostic end

# A Base function called on a value inference has no type for ties the compiled
# caller to that function's method table, and a package's new method then throws
# the caller away. `invokelatest` leaves no such edge.
"""`value` as an `F`, by `convert` where it is not one."""
_as_type(::Type{F}, @nospecialize(value)) where {F} =
    value isa F ? value : invokelatest(convert, F, value)::F

# The call sites hand over untyped values, which a struct's own constructor would
# `convert` in the open (see `_as_type`).
"""`Base.@kwdef` for a kind, whose constructor takes each field through `_as_type`."""
macro diagnostic(definition)
    head, body = definition.args[2], definition.args[3]
    kind = Meta.isexpr(head, :(<:)) ? head.args[1] : head
    declared = [Meta.isexpr(line, :(=)) ? line.args[1] : line for line in body.args if line isa Expr]
    names = Symbol[field.args[1] for field in declared]
    values = [:(_as_type($(field.args[2]), $(field.args[1]))) for field in declared]
    push!(body.args, __source__, :($kind($(names...)) = new($(values...))))
    esc(:(Base.@kwdef $definition))
end

# Use `nameof`, never the type itself. Interpolating a type qualifies it by its
# module unless that module is the printing context, and some of these names
# ride a trace header (§11.5) matched on replay.
_typename(value) = string(nameof(typeof(value)))
_typename(type::Type) =
    type isa Union ? "Union{" * join(_typename.(Base.uniontypes(type)), ", ") * "}" :
                     string(nameof(type)::Symbol)    # (see `_as_type`)

# Design: §13.2.
# A parameter is spelled through `invokelatest` (see `_as_type`).
"""A type spelled with its parameters, each unqualified, for the two container kinds."""
_typespell(type::Type) =
    !(type isa DataType) || isempty(type.parameters) ? _typename(type) :
    _typename(type) * "{" *
    join(String[p isa Type ? _typespell(p) : invokelatest(sprint, print, p)::String for p in type.parameters], ", ") * "}"

# Design: §13.2, D-214.
severity(::Diagnostic) = :error  # COV_EXCL_LINE
severity(::Warning) = :warning  # COV_EXCL_LINE

"""
The attributed component path in slash form, the sort key within a kind group:
the kind's `path` field, or the root's where it has none.
"""
path(d::Diagnostic) = hasfield(typeof(d), :path) ? d.path : ""

# A kind whose every reason has one site carries its text, written there. A
# kind whose arms serve several sites defines a method. The text carries no kind
# name, since `showerror` and `logline` lead each line with it.
message(d::Diagnostic) = d.text

# --- the shared renderings ----------------------------------------------------

_at_path(path::AbstractString) = isempty(path) ? "the root component" : "`$path`"
"""The event `name` of the component at `path`, as the messages name it."""
_at_event(path::AbstractString, name::Symbol) =
    isempty(path) ? "the root component's `$name`" : "`$path`.$name"
_pathlist(paths) = isempty(paths) ? "none" : join((_at_path(p) for p in paths), ", ")
_namelist(list) = isempty(list) ? "none" : join(("`$n`" for n in list), ", ")
_faceset(list) = isempty(list) ? "empty" : "{$(join(list, ", "))}"
_plainlist(list) = join(list, ", ")
_in_hand(kinds::String, list) = isempty(list) ? "" : ", and the $kinds in hand are $(_plainlist(list))"
_symtuple(list) = "(" * join((":$n" for n in list), ", ") * (length(list) == 1 ? ",)" : ")")

_named(prefix, name::Symbol, sep::AbstractString = ".") = string(prefix, sep, name)

_at_port(path::AbstractString, name::Symbol) =
    isempty(path) ? "`$name`" : "`$(_named(path, name, "/"))`"

# --- the carrier (§13.1, §13.2, D-222) ----------------------------------------

# Design: §9.1, §13.1, §13.2, §13.9, D-222, D-250, D-434.
# The parameter is the policy, a kind for a fail-fast throw or
# `Vector{Diagnostic}` for a collection. Rendering, `kinds` and `_species`
# (`model.jl`) dispatch on it, and `_species` falls back silently.
"""
The one carrier, holding one diagnostic or a collection, the build's warnings so
far and, past the structure step, its `Structure`.
"""
struct DiagnosticError{P <: Union{Diagnostic, Vector{Diagnostic}}} <: Exception
    carried::P
    warnings::Vector{Diagnostic}
    structure::Any   # `Structure` is declared after this type
end

DiagnosticError(d::Diagnostic, warning_list::Vector{Diagnostic} = Diagnostic[],
                structure = nothing) =
    DiagnosticError{typeof(d)}(d, warning_list, structure)
DiagnosticError(diags::AbstractVector{<:Diagnostic},
                warning_list::Vector{Diagnostic} = Diagnostic[], structure = nothing) =
    DiagnosticError{Vector{Diagnostic}}(Vector{Diagnostic}(diags), warning_list, structure)

# Out of line and unspecialized, so a throwing call site compiles no carrier.
"""Throw `d`, the one diagnostic of a fail-fast site."""
@noinline refuse(@nospecialize(d::Diagnostic)) = throw(DiagnosticError(d))

"""Throw the collection `diags`."""
@noinline refuse(diags::Vector{Diagnostic}) = throw(DiagnosticError(diags))

"""Throw the collection `diags` unless it is empty."""
refuse_any(diags::Vector{Diagnostic}) = isempty(diags) ? nothing : refuse(diags)

diagnostic(carrier::DiagnosticError{<:Diagnostic}) = carrier.carried

diagnostics(carrier::DiagnosticError{Vector{Diagnostic}}) = carrier.carried

"""The kinds in the collection, in first-appearance order."""
kinds(carrier::DiagnosticError{Vector{Diagnostic}}) = unique(typeof.(carrier.carried))

# `MergeSort` is stable, so diagnostics at one path keep the pass's order.
function _groups(diags::Vector{Diagnostic})
    order = DataType[]
    for d in diags
        kind = typeof(d)
        kind in order || push!(order, kind)
    end
    [sort(filter(d -> typeof(d) === kind, diags); by = path, alg = MergeSort)
     for kind in order]
end

# Design: §9.1, D-250.
function _show_warnings(io::IO, warning_list::Vector{Diagnostic})
    for d in warning_list
        print(io, "\n  ", nameof(typeof(d)), ": ", message(d))
    end
    nothing
end

function Base.showerror(io::IO, carrier::DiagnosticError{<:Diagnostic})
    print(io, "DiagnosticError: ", nameof(typeof(carrier.carried)), ": ",
          message(carrier.carried))
    _show_warnings(io, carrier.warnings)
end

function Base.showerror(io::IO, carrier::DiagnosticError{Vector{Diagnostic}})
    diags, warning_list = carrier.carried, carrier.warnings
    print(io, "DiagnosticError: ", length(diags), length(diags) == 1 ? " diagnostic" : " diagnostics")
    isempty(warning_list) ||
        print(io, ", ", length(warning_list),
              length(warning_list) == 1 ? " warning" : " warnings")
    for group in _groups(diags), d in group
        print(io, "\n  ", nameof(typeof(d)), ": ", message(d))
    end
    _show_warnings(io, warning_list)
end

# Design: §13.2, D-214.
"""
The kind-name-leading line the carrier prints, for a warning that is logged and
never thrown.
"""
logline(d::Diagnostic) = string(nameof(typeof(d)), ": ", message(d))

# Design: §9.1, D-250.
# A `ScopedValue`, since a declaration body holds no artifact to append to.
"""The build's warning list, bound by `build` around its steps and `nothing` outside one."""
const BUILD_WARNINGS = ScopedValue{Union{Nothing,Vector{Diagnostic}}}(nothing)

# Design: §9.1, D-250.
# The bound case does not log, since `build` logs each warning once at return.
"""Append a warning to the bound build's list, or log it where no build is bound."""
function _warn!(d::Warning)
    warning_list = BUILD_WARNINGS[]
    warning_list === nothing ? (@warn logline(d)) : push!(warning_list, d)
    nothing
end

# --- the runtime carrier (§13.4, D-059) ---------------------------------------

# Design: §13.4, Appendix C.
_seconds(t::Real) = Float64(t)
_seconds(t::ForwardDiff.Dual) = _seconds(ForwardDiff.value(t))

# Design: §13.4, D-452.
"""
An immutable copy of the execution cursor at the catch, the frame a `StepError`
carries.
"""
struct CursorFrame
    path::Union{Nothing,String}   # nothing where the cursor named none
    fn::Symbol
    phase::Symbol
    index::Int
    attempt::Int   # 0 outside integration
end
CursorFrame(path, fn::Symbol, phase::Symbol, index::Int) = CursorFrame(path, fn, phase, index, 0)

Base.:(==)(a::CursorFrame, b::CursorFrame) =
    a.path == b.path && a.fn === b.fn && a.phase === b.phase && a.index == b.index &&
    a.attempt == b.attempt

# Design: §13.4, D-225, D-577.
# `host` tells a boundary-zero throw, the first step's and a service's apart, the
# first two sharing `t_entry`.
"""
The runtime carrier, `DiagnosticError`'s counterpart: the cursor's frame, the
clock, the start of the stretch, the host of the catch and the cause.
"""
struct StepError{C <: Union{Diagnostic, Exception}} <: Exception
    cursor::CursorFrame
    t::Float64       # `_seconds(clock.t)` at the catch: the boundary time in a boundary
                     # phase, the stage or trial time mid-integration
    t_entry::Float64 # the time the stretch stands at: under :loop the start of the failing
                     # step, where step!(…; t_until = t_entry) halts
    host::Symbol     # the catch that took the throw: :boundary_zero under init!,
                     # :overlay under overlay!, :restore under a restore,
                     # :trim and :linearize inside a service's evaluation,
                     # :loop inside a step
    cause::C
end

diagnostic(carrier::StepError{<:Diagnostic}) = carrier.cause

# Design: §13.4, D-452, D-590.
# An `:integrate` frame at index 0 is one of the framework's own checks, not a stage.
_phase_text(cursor::CursorFrame) =
    cursor.phase === :integrate  ? string(cursor.index == 0 ? "integration" :
                                                         "integration stage $(cursor.index)",
                                          cursor.attempt > 1 ? " in attempt $(cursor.attempt)" : "") :
    cursor.phase === :start      ? "starting estimate, evaluation $(cursor.index)" :
    cursor.phase === :jacobian   ? string("Jacobian", cursor.index == 0 ? "" : ", evaluation $(cursor.index)") :
    cursor.phase === :arrival    ? "arrival sweep" :
    cursor.phase === :validation ? "θ = 0 validation" :
    cursor.phase === :trial      ? "localization trial $(cursor.index)" :
    cursor.phase === :project    ? "projection" :
    cursor.phase === :round      ? "event round $(cursor.index)" :
    cursor.phase === :ticks      ? "tick updates" :
    cursor.phase === :drain      ? "drain" :
    cursor.phase === :evaluation ? "evaluation $(cursor.index)" : string(cursor.phase)

# Design: §13.2, §13.4, D-274, D-429, D-441.
# A step's recipe is the halt then `step!`, from the origin too. The halt restores
# the header and runs no boundary zero, so the first step's record is still ahead.
function _host_lines(carrier::StepError)
    host, t_entry, phase = carrier.host, carrier.t_entry, _phase_text(carrier.cursor)
    host === :boundary_zero ? (
        "$phase of boundary zero",
        "init!(sim2, condition) under the same condition reproduces it",
        "an interrupt cut boundary zero, so nothing reproduces it; " *
        "init!(sim2, condition) under the same condition runs it again") :
    host === :overlay ? (
        "$phase of the overlay's settling",
        "overlay!(sim2, condition) on the same stopped state reproduces it",
        "an interrupt cut the settling, so nothing reproduces it; " *
        "overlay!(sim2, condition) on the same stopped state runs it again") :
    host === :restore ? (
        "restoring the state at t = $t_entry",
        "restore!(sim2, cp) of the same checkpoint reproduces it",
        "an interrupt cut the restore, so nothing reproduces it; " *
        "restore!(sim2, cp) of the same checkpoint resumes from t = $t_entry") :
    host === :trim ? (
        "$phase of trim!",
        "trim!(sim2, problem; baseline, t0) with the same arguments reproduces it",
        "an interrupt cut the trim, so nothing reproduces it; " *
        "trim!(sim2, problem; baseline, t0) with the same arguments runs it again") :
    host === :linearize ? (
        "$phase of linearize",
        "linearize(sim2, tap_set; about, t0) at the same operating point reproduces it",
        "an interrupt cut the linearization, so nothing reproduces it; " *
        "linearize(sim2, tap_set; about, t0) at the same operating point runs it again") :
    ("$phase of the step from t = $t_entry",
     "replay!(sim2, trc); step!(sim2; t_until = $t_entry); step!(sim2) reproduces it",
     "an interrupt cut the step, so nothing reproduces it; " *
     "replay!(sim2, trc); step!(sim2; t_until = $t_entry) resumes from the boundary it " *
     "started at")
end

# Design: §13.2.
# `nothing` drops the "in …" clause. `""` is a bare-leaf build's root component.
function Base.showerror(io::IO, carrier::StepError)
    cursor = carrier.cursor
    print(io, "StepError: ")
    if cursor.path !== nothing
        print(io, "in ", _at_path(cursor.path))
        cursor.fn === :none || print(io, " ", cursor.fn)
        print(io, ", ")
    end
    location, recipe, interrupted = _host_lines(carrier)
    print(io, location, " (t = ", carrier.t, "):\n  ",
          carrier.cause isa InterruptException ? interrupted : recipe)
    print(io, "\n  cause: ")
    carrier.cause isa Diagnostic ? print(io, logline(carrier.cause)) :
                                   showerror(io, carrier.cause)
    nothing
end

# Design: §13.4, D-157, D-577.
"""
A nonfinite continuous-state leaf found by the boundary's first act: the sweep
over `x` immediately after integrate returns, before `x_projection` and before
the boundary sweep, so the component whose own block diverged is the one named,
not the innocent downstream one the NaN would reach next. Thrown as a fail-fast
`DiagnosticError`, and the loop's catch site makes it a `StepError` species.
"""
@diagnostic struct NonfiniteState <: Diagnostic
    path::String
    leaf::String     # the leaf's dotted spelling within the state, `"q"`, `"v[2]"`, `"x"` for a bare scalar (D-438)
    value::Any       # the offending value: NaN, Inf or -Inf
    t::Float64       # the time the substep ended at
end

message(d::NonfiniteState) = string(
    _at_path(d.path), ": state leaf `", d.leaf, "` is ",
    d.value, " at t = ", d.t, ", the end of a substep — the model diverged; replay to the ",
    "step's start and step! to inspect it")

# Design: §10.5, §13.4, D-572.
"""
A boundary that the run's clock cannot reach. Either the `Float64` nearest it is
the one the clock already holds, a tie, or it lies past the last position that
the clock's exact integers can hold. Thrown as a fail-fast `DiagnosticError`
inside a step, and the loop's catch site makes it a `StepError` species.
"""
@diagnostic struct ClockLimit <: Diagnostic
    reason::Symbol             # :resolution, the tie, or :range, the integers
    t::Float64                 # the clock
    instant::Rational{BigInt}  # the boundary's instant, exact, since a tie's `Float64` is `t`
end

message(d::ClockLimit) =
    d.reason === :resolution ?
    "the clock stands at t = $(d.t), and the next boundary, " *
    "$(Float64(abs(d.instant - Rational{BigInt}(d.t)))) s from it, would take the same " *
    "clock, since a `Float64` there moves in steps of $(eps(d.t)) s — an origin nearer 0, or " *
    "longer steps, would keep the two apart (§10.5)" :
    "the clock stands at t = $(d.t), and the next instant it must count, " *
    "t = $(Float64(d.instant)), passes the last one that its exact integers can count from " *
    "the origin — an origin with a smaller denominator, or periods with a coarser common " *
    "divisor, would move it further (§10.5)"

# Design: D-215.
# Its own type keeps the assertions outside the acceptance-test contract.
"""An internal invariant firing, no kind since it names no failure the user can fix."""
struct InternalInvariant <: Exception
    message::String
end

Base.showerror(io::IO, invariant::InternalInvariant) =
    print(io, "InternalInvariant: internal invariant violated: ", invariant.message)

# ==============================================================================
# The structure step — declaration and wiring (§6.1, §8.2, §8.5–§8.8; collected)
# ==============================================================================

# Design: §8.4 w1, Appendix C.
"""A wire end naming no port of the endpoint it resolved to, with that end's port list."""
@diagnostic struct UnknownPort <: Diagnostic
    entry::String                            # the declaring method and entry
    endpoint::Symbol                         # :source | :destination | :connection (D-210)
    path::String = ""                        # the component that end resolved to
    spelling::String = ""                    # the endpoint path as the entry wrote it
    port::Union{Nothing,Symbol} = nothing    # the unknown port or face name
    candidates::Vector{Symbol} = Symbol[]    # that end's port list, the did-you-mean
end
function message(d::UnknownPort)
    d.endpoint === :connection &&
        return "$(d.entry): the entry routes to no internal endpoint — every `input_wires` " *
               "entry routes to at least one, a face feeding nothing declaring nothing (§8.6)"
    side = d.endpoint === :source ? "output" : "input"
    # The child segment alone names a child and no port (D-437).
    d.port === nothing &&
        return "$(d.entry): `$(d.spelling)` names " *
               (d.spelling == d.path ? "a child" : _at_path(d.path)) * " and no port — an " *
               "endpoint is `path/face`, and " *
               (isempty(d.candidates) ? "it has no $side face" :
                "its $side faces are $(_plainlist(d.candidates))") *
               (length(d.candidates) == 1 ? ", as in `$(d.spelling)/$(only(d.candidates))`" : "") * " (§6.1, §8.6)"
    "$(d.entry): `$(d.spelling)` names no `$(d.port)` on $(_at_path(d.path)) — its " *
    "faces are $(_plainlist(d.candidates))"
end

# Design: §6.1, §8.4 w2.
"""An input no local wire and no `input_wires` chain feeds."""
@diagnostic struct UnconnectedInput <: Diagnostic
    path::String
    face::Symbol
    declared::Any                            # the declared entry type, at nominal
    # the faces `input_wires` entries handed it up through, innermost first; the
    # last is the outermost face nobody wired, and none when nothing handed it up
    handed::Vector{Tuple{String,Symbol}} = Tuple{String,Symbol}[]
end
message(d::UnconnectedInput) =
    "$(_at_port(d.path, d.face)) declared $(d.declared) is fed by nothing" *
    (isempty(d.handed) ? "" :
     ", handed up through " * join((_at_port(p, f) for (p, f) in d.handed), ", ") *
     " and fed by nothing there") *
    " — every input is fed exactly once, by a local wire or by an `input_wires` chain " *
    "ending at a root input face (§6.1)"

# Design: §6.1, §8.8.
"""An input claimed twice, both producers named with their declarations."""
@diagnostic struct TwoProducers <: Diagnostic
    path::String                             # the destination terminal's component
    port::Symbol                             # the destination terminal's port
    incumbent::String                        # the entry that claimed it first
    entry::String                            # the entry that claimed it second
    incumbent_producer::String               # the terminal, or handing face, the first entry feeds it from
    producer::String                         # the terminal, or handing face, the second entry feeds it from
end
message(d::TwoProducers) =
    "$(_at_port(d.path, d.port)) is fed twice: from $(d.incumbent_producer) by $(d.incumbent), " *
    "and from $(d.producer) by $(d.entry) — every input takes exactly one connection, " *
    "across levels included (§6.1)"

# Design: §6.1, §8.2, §8.4 w4.
"""
A wire whose producer's declaration at `Float64` is not `<:` the consumer's
entry at `Float64`.
"""
@diagnostic struct WireTypeMismatch <: Diagnostic
    path::String                             # the consumer
    face::Symbol
    declared::Any                            # the declared entry type
    producer_path::String                    # "" for a root input
    producer_port::Symbol
    observed::Any                            # the producer face type
end
message(d::WireTypeMismatch) =
    "$(_at_port(d.path, d.face)) declared $(d.declared), fed from " *
    (isempty(d.producer_path) ? "root input `$(d.producer_port)`" :
     _at_port(d.producer_path, d.producer_port)) *
    "::$(d.observed)" *
    (isempty(d.producer_path) ?
     " — a root input takes its type from the inputs it feeds that declare a concrete one, so " *
     "declare this input to take that type, or feed it from another root input" :
     " — wire it to an output whose type fits the declaration, or declare the input to take this one")

# Design: §6.1, §8.2, D-506.
"""
A walking producer leaf feeding a pinned entry leaf of a continuous consumer, or
a producer that does not follow the scalar feeding an abstract entry that walks.
"""
@diagnostic struct WalkingFaceAtFrozenEntry <: Diagnostic
    path::String                             # the consumer
    face::Symbol                             # its entry
    producer_path::String
    producer_port::Symbol
    leaf::Union{Nothing,String}              # the offending leaf's dotted spelling; `nothing` when the entry is abstract
    declared::Any                            # the entry's type there: a pinned leaf type, or the whole abstract entry
    observed::Any                            # the producer's declaration there, at the marker
end
# `retype` puts `Marker` at each position that follows the scalar, so an entry
# walks where one sits among its parameters.
_entry_walks(P) = P === Marker || P isa DataType && any(_entry_walks, P.parameters) ||
                  P isa Core.TypeofVararg && isdefined(P, :T) && _entry_walks(P.T)
# Spelled here and not by a `Base.show` on the type, which would invalidate the
# compiled code of whatever prints a type, Julia's exit hooks among it.
"""The spelling of a type held at the marker, with `T` where the scalar walks."""
_scalar_spelling(@nospecialize(P)) = replace(string(P), r"(?<![\w.])(Redstone\.)?Marker(?!\w)" => "T")
# Design: D-236, D-266, D-506.
function message(d::WalkingFaceAtFrozenEntry)
    declared, observed = _scalar_spelling(d.declared), _scalar_spelling(d.observed)
    d.leaf === nothing && _entry_walks(d.declared) &&
        return _at_port(d.path, d.face) * " is declared $declared, which walks with the " *
               "activation, but " *
               (isempty(d.producer_path) ?
                "root input `$(d.producer_port)` takes $observed from its concrete consumers," :
                "$(_at_port(d.producer_path, d.producer_port)) declares $observed there,") *
               " a type that does not follow the scalar — mark the entry `Pinned`, or declare " *
               "it so that this type satisfies it at every activation (§6.1, §8.2, D-506)"
    _at_port(d.path, d.face) *
    (d.leaf === nothing || isempty(d.leaf) ? "" : " at leaf `$(d.leaf)`") *
    " is declared $declared, frozen, but $(_at_port(d.producer_path, d.producer_port)) " *
    "declares $observed there, which walks with the activation — remove the entry's " *
    "`Pinned` if the consumer promotes or can supply its own derivative by a local rule; " *
    "feed it from a non-walking source, such as `Freeze`, if the freeze is genuine " *
    "(§6.1, §8.2, §14.10)"
end

# Design: §8.2.
"""A root input whose consumers all declare abstract entries, so no type determines it."""
@diagnostic struct AbstractAtRoot <: Diagnostic
    face::Symbol
    paths::Vector{String}                    # the consuming leaves
    declared::Vector{Any}                    # their abstract entries
end
# Design: §13.2.
# A port type is interpolated whole, since `_typename` would strip its
# parameters and print `AbstractVector{Float64}` as `AbstractArray`.
message(d::AbstractAtRoot) =
    "root input `$(d.face)` is declared " *
    join(("$(_at_path(p))::$(P)" for (p, P) in zip(d.paths, d.declared)), ", ") *
    " — every entry is abstract, and a root input is typed by its consumers alone, so " *
    "nothing determines its type; wire `$(d.face)` to a concrete producer — in a test " *
    "rig, a stub child (§8.2, §13.7)"

# Design: §8.2, D-168, D-236.
"""
Two consumers of one root input face declaring different entry types. A root
input takes its type from the consumer declaration alone, so under fan-out the
concrete declaration has to be unique. The comparison is *at nominal*, which is
what makes a tolerance difference no conflict: `SVector{3,T}` and
`SVector{3,Float64}` both evaluate to `SVector{3,Float64}` there, and their
disagreement about partials is the fan-out meet, a legitimate model. The
comparison runs in the structure step's wire pass over the *concrete* entries
alone; an abstract co-consumer names no type to conflict with, and is checked
against the one the concrete entries fixed by the bound clause.
"""
@diagnostic struct RootInputTypeConflict <: Diagnostic
    face::Symbol                             # the root input face
    paths::Vector{String}                    # the consuming components
    declared::Vector{Any}                    # their entry declarations at nominal
end
message(d::RootInputTypeConflict) =
    "root input `$(d.face)` is declared " *
    join(("$(_at_path(p))::$(P)" for (p, P) in zip(d.paths, d.declared)), ", ") *
    " — a root input is typed by its consumers alone, so its concrete declaration " *
    "has to be unique across the fan-out; agree the entries, or give the face a " *
    "producer (§8.2, D-168)"

# Design: §6.1, §13.3.
"""A path that resolves to nothing, or reaches past the one level its client admits."""
@diagnostic struct PathResolution <: Diagnostic
    path::String                             # the level whose children were searched
    entry::String                            # the condition or wiring entry
    spelling::String                         # the path as written
    reason::Symbol   # :not_a_terminal|:unknown_child|:reaches_past|:empty_path
    from_body::Bool = false                  # a declaration body resolved it, on the component it holds
    segment::String = ""                     # the offending segment
    level::String = ""                       # the level it stopped at
    candidates::Vector{String} = String[]    # the sibling child names
    tail::Int = 0                            # 1 for a wiring endpoint, 0 for a bare child path
end
function message(d::PathResolution)
    d.reason === :not_a_terminal &&
        return "$(d.entry): `$(d.spelling)` is not an endpoint — a terminal path names a " *
               "child and one of its ports or faces (§8.6)"
    d.reason === :empty_path &&
        return "$(d.entry): the empty path names no child — a path here names an immediate " *
               "child of the component in hand (§13.3)"
    d.reason === :unknown_child &&
        return "$(d.entry): `$(d.spelling)` names no child `$(d.segment)` of " *
               (d.from_body ? "the component in hand" : _at_path(d.path)) *
               (isempty(d.candidates) ? " — it has no children" :
                " — its children are $(_plainlist(d.candidates))")
    "$(d.entry): `$(d.spelling)` reaches past `$(d.level)` — " *
    (d.tail == 1 ?
     "a connection endpoint names an immediate child and one of its faces, so an " *
     "endpoint path is one child segment (plus the key segment where the child is a " *
     "container element) and one face name; route through `$(d.segment)`'s own face " *
     "instead, declared level by level (§6.1)" :
     "a path here names an immediate child: one child segment, plus the key " *
     "segment where the child is a container element, and nothing further (§6.1, §13.3)")
end

# Design: §8.2.
"""
A declared store, `x_init` or `s_init`, on a primitive that defines neither
`x_deriv` nor `s_update`.
"""
@diagnostic struct StoreWithoutUpdate <: Diagnostic
    path::String
    store::Symbol                            # :x_init | :s_init
end
message(d::StoreWithoutUpdate) =
    "$(_at_path(d.path)) declares `$(d.store)` but defines neither `x_deriv` nor " *
    "`s_update` — a store needs its update (§8.2)"

# Design: §8.2, D-215.
"""
An event declared with one half, a `state_events` entry that is not a
`StateEvent`, or a `state_events` that is no `NamedTuple` of them.
"""
@diagnostic struct EventHalfMissing <: Diagnostic
    path::String
    event::Union{Nothing,Symbol} = nothing   # `nothing` under :not_a_namedtuple
    reason::Symbol                           # :guard | :handler | :not_an_event | :not_a_namedtuple
    found::String                            # the component type's name, the entry type's or the return's
end
message(d::EventHalfMissing) =
    d.reason === :not_a_namedtuple ?
    "$(_at_path(d.path)): `state_events` returned a `$(d.found)` — it returns a NamedTuple of " *
    "name => `StateEvent(guard, handler; localized)`, and `(;)` for none (§8.2)" :
    d.reason === :not_an_event ?
    "$(_at_path(d.path)): `state_events` entry `$(d.event)` is a `$(d.found)` — an entry is " *
    "`StateEvent(guard, handler; localized)` (§8.2)" :
    "$(_at_path(d.path)): event `$(d.event)`'s $(d.reason) has no method for `$(d.found)` — an " *
    "event needs both halves (§8.2)"

# Design: §8.1, D-246.
"""
A family name the component's module binds to a function of its own — the
forgotten import.
"""
@diagnostic struct DeclarationShadowed <: Diagnostic
    path::String
    parent_module::String                    # the parent module, `string(M)`
    names::Vector{Symbol}                    # the foreign names, family order
end
message(d::DeclarationShadowed) =
    "$(_at_path(d.path)): its module `$(d.parent_module)` defines its own " *
    "$(_namelist(d.names)), distinct from " *
    (length(d.names) == 1 ? "`Redstone.$(only(d.names))`" : "`Redstone`'s") *
    "; add `import Redstone: $(join(d.names, ", "))` (§8.1)"

# Design: §8.5.
"""
A component declaring neither family, so its class cannot be read off
declaration shape.
"""
@diagnostic struct ClassUnreadable <: Diagnostic
    path::String
    type::String                             # the component type's name
    found::Vector{Symbol}                    # the `DECLARATION_FAMILY` names it does declare, family order
    assembly_family::Vector{Symbol}          # the assembly family list, the list-in-hand
    leaf_family::Vector{Symbol}              # the leaf family list, the list-in-hand
    holds_components::Bool = false
end
message(d::ClassUnreadable) =
    "$(_at_path(d.path))::`$(d.type)` declares neither family: " *
    "$(_namelist(d.assembly_family)) would make it an assembly, any of " *
    "$(_namelist(d.leaf_family)) a primitive (§8.5)" *
    (isempty(d.found) ? "" : " — it declares $(_namelist(d.found))") *
    (d.holds_components ?
     " — it holds components but declares no `local_wires`" : "")

# Design: §8.5.
"""A component declaring both families — an assembly owns no state and no contract."""
@diagnostic struct ClassMixed <: Diagnostic
    path::String
    declarations::Vector{Symbol}             # the offending leaf declarations
end
message(d::ClassMixed) =
    "$(_at_path(d.path)) declares `local_wires` and the leaf declaration(s) " *
    "$(_plainlist(d.declarations)) — an assembly owns no state and no contract of its " *
    "own (§8.5)"

# Design: §8.5.
"""A container field mixing components with plain data."""
@diagnostic struct ContainerMixed <: Diagnostic
    path::String
    field::Symbol
    keys::Vector{Any}                        # the non-component element keys or indices
    types::Vector{String}                    # the unique non-component element types, spelled with their shape (§13.2)
end
message(d::ContainerMixed) =
    "$(_at_path(d.path)): container field `$(d.field)` mixes components with " *
    "$(_plainlist(d.types)) at $(_namelist(d.keys)) — a container holds components only " *
    "(§8.5)"

# Design: §8.5.
"""
A container whose element is itself a component-bearing container — deeper
grouping is what assemblies are for.
"""
@diagnostic struct ContainerNested <: Diagnostic
    path::String
    field::Symbol
    keys::Vector{Any}                        # the offending element keys or indices
    types::Vector{String}                    # their types, spelled with their shape, one per key (§13.2)
end
message(d::ContainerNested) =
    "$(_at_path(d.path)): container field `$(d.field)` holds containers at " *
    "$(_namelist(d.keys)) ($(_plainlist(d.types))) — containers of containers are " *
    "rejected in the first cut; deeper grouping is an assembly (§8.5)"

# Design: §5.2, §8.2, §8.5, D-263.
"""
A declaration written in the other tier's form, a `Pinned` entry on a discrete
leaf, or `x_projection` on a stateless one.
"""
@diagnostic struct DeclarationOnWrongTier <: Diagnostic
    path::String
    declaration::Symbol                      # the offending declaration
    reason::Symbol                           # :tier_form | :pinned_entry | :no_manifold
    found::Union{Nothing,Symbol} = nothing   # the tier the declaration is written in
    announced::Union{Nothing,Symbol} = nothing  # the tier the other declarations announce
    entry::Union{Nothing,Symbol} = nothing   # the `Pinned` entry, on the `:pinned_entry` arm
end
message(d::DeclarationOnWrongTier) =
    d.reason === :no_manifold ?
    "$(_at_path(d.path)) declares `$(d.declaration)` but no `x_init` — there is no state " *
    "manifold to project onto (§5.2)" :
    d.reason === :pinned_entry ?
    "$(_at_path(d.path)): entry `$(d.entry)` is declared `Pinned` in `$(d.declaration)`, " *
    "but this leaf is discrete, where every leaf is pinned — drop the marker (§8.2, §8.5)" :
    "$(_at_path(d.path)): `$(d.declaration)` is declared in the $(d.found)-tier form, but this " *
    "component's other declarations announce the $(d.announced) tier (§8.2)"

# Design: §8.2, §8.5, §8.6, §14.4, D-046, D-437, D-511.
"""
A declared name that is no Julia identifier — a child name, a face, a contract
or store key, or a field of a value the leaf walk opens.
"""
@diagnostic struct IllegalName <: Diagnostic
    path::String
    site::Symbol                             # :child | :face | :contract | :store | :field
    name::String                             # the name refused
    declaration::Symbol                      # where it is written: the component field (:child),
                                             # :input_wires | :output_wires, :u_types | :y_types,
                                             # :x_init | :s_init | :m_init; for :field the entry's,
                                             # :y_types | :root_input | :s_init | :m_init
    entry::Union{Nothing,Symbol} = nothing   # :field — the port, root input or store field holding it
    position::Union{Nothing,String} = nothing  # :field — its dotted position in the entry's value
    declared::Any = nothing                  # :field — the entry's type
end
function message(d::IllegalName)
    head = _at_path(d.path) * ": "
    isempty(d.name) &&
        return head * "`$(d.declaration)` declares an empty name — a name is never empty, and a " *
               "bare port is spelled by omitting the name, one type as the whole `u_types` " *
               "or `y_types`, its face then `u` or `y` (§8.6, D-437)"
    tail = " is no Julia identifier, and every name a path or a leaf address can mention is one"
    d.site === :child && d.name == String(d.declaration) &&
        return head * "the field `$(d.name)` holds a child or a container of children, and " *
               "`$(d.name)`$tail — rename the field (§8.5)"
    # A `Group`'s field `children` is no author's, so its key goes unqualified.
    d.site === :child &&
        return head * "the key `$(d.name)`" *
               (d.declaration === :children ? "" : " of container field `$(d.declaration)`") *
               " names a child, a path segment, and `$(d.name)`$tail — rename the key (§8.5)"
    d.site === :face &&
        return head * "`$(d.declaration)` declares the face `$(d.name)`, which$tail — join " *
               "words with `_`, as the passthrough helpers' default separator does (§8.6, §8.8)"
    d.site === :field &&
        return head * (d.declaration === :root_input ? "root input `$(d.entry)`" :
                       d.declaration === :y_types ? "port `$(d.entry)`" :
                       "`$(d.declaration)` field `$(d.entry)`") *
               " holds $(d.declared), whose field `$(d.name)`" *
               (d.position == d.name ? "" : " at `$(d.position)`") * "$tail — rename " *
               "the field (§8.2, §14.4)"
    head * "`$(d.declaration)` declares the $(d.site === :store ? "store field" : "port") " *
    "`$(d.name)`, which$tail (§8.2, §8.6, §14.4)"
end

# Design: §8.6.
"""
One face name declared twice — across an assembly's two methods, or at a
primitive root.
"""
@diagnostic struct FaceNameCollision <: Diagnostic
    path::String
    faces::Vector{String}
    site::Symbol                             # :assembly | :root
end
message(d::FaceNameCollision) =
    d.site === :root ?
    "$(_at_path("")): face name(s) $(_plainlist(d.faces)) appear twice — at the root a " *
    "primitive's faces are its `u_types` and `y_types` keys together, and a key " *
    "declared in both is the same build error a duplicate assembly face name is (§8.6)" :
    "$(_at_path(d.path)): face name(s) $(_plainlist(d.faces)) appear twice — face names " *
    "are unique across `input_wires` and `output_wires` together; to route " *
    "one input face to several children, write `name => (path, path, …)` (§8.6)"

# Design: §8.6, D-477.
"""A wire declaration whose value is no collection of pairs, a bare `Pair` included."""
@diagnostic struct IllegalWireEntry <: Diagnostic
    path::String
    declaration::Symbol                      # :local_wires | :input_wires | :output_wires
    reason::Symbol                           # :bare_pair | :not_a_pair | :malformed | :not_a_collection
    spelling::String                         # the value or the entry at fault, as `repr` text
end
function message(d::IllegalWireEntry)
    at = "`$(d.declaration)` of $(_at_path(d.path))"
    d.reason === :bare_pair &&
        return "$at returns the bare `Pair` `$(d.spelling)` — a wire declaration returns a " *
               "collection of pairs, so write the one-entry tuple `($(d.spelling),)` (§8.6)"
    shape = d.declaration === :local_wires ? "`\"child/face\" => \"child/face\"`" :
            d.declaration === :input_wires ? "`face => \"child/face\"`" : "`\"child/face\" => face`"
    d.reason === :not_a_pair &&
        return "$at holds the entry `$(d.spelling)`, which is not a `Pair` — every entry is " *
               "written $shape (§8.6)"
    d.reason === :malformed &&
        return "$at holds the malformed entry `$(d.spelling)` — every entry is written $shape" *
               (d.declaration === :input_wires ? ", with a tuple of paths to feed several (§8.6)" : " (§8.6)")
    "$at returns `$(d.spelling)`, which is no collection of pairs — it returns a tuple of " *
    "entries written $shape, and `()` for none (§8.6)"
end

# Design: §8.6.
"""An entry whose endpoint resolves to a port of the opposite direction."""
@diagnostic struct FaceDirectionConflict <: Diagnostic
    entry::String                            # the declaring method and entry
    path::String                             # the child the endpoint resolved to
    spelling::String                         # the endpoint path as written
    found::Symbol                            # :input | :output — the resolved direction
    wanted::Symbol                           # :producer | :consumer — the entry's side
end
message(d::FaceDirectionConflict) =
    "$(d.entry): `$(d.spelling)` resolves to " *
    (d.found === :input ? "an input" : "an output") * " of $(_at_path(d.path)), but this " *
    "entry's endpoint is a $(d.wanted) — direction is declared by the method (§8.6)"

# Design: §8.8.
"""
A passthrough filter naming faces the child does not have, or giving more than
one selector.
"""
@diagnostic struct UnknownFaceSelection <: Diagnostic
    who::String                              # the calling helper
    path::String                             # the child's full path
    reason::Symbol                           # :multiple_selectors | :unknown_names
    names::Vector{String} = String[]         # the offending names, or the selectors given
    candidates::Vector{String} = String[]    # the child's face list
end
message(d::UnknownFaceSelection) =
    d.reason === :multiple_selectors ?
    "`$(d.who)` at `$(d.path)`: $(_namelist(d.names)) were given together — the three " *
    "selectors are exclusive, one per call, and a second rule takes a second call (§8.8)" :
    "`$(d.who)` at `$(d.path)`: $(_namelist(d.names)) " *
    "$(length(d.names) == 1 ? "names" : "name") no face of that child — its faces are " *
    "$(_namelist(d.candidates)) (§8.8)"

# Design: §8.8, D-251.
"""A passthrough selector that kept no face of the child."""
@diagnostic struct EmptyFaceSelection <: Warning
    who::String                              # the calling helper
    path::String                             # the child's full path
    # `:only` is in the vocabulary but never constructed by the helper: a
    # non-empty `only` of known names keeps them all (`_passthrough_faces`).
    selector::Symbol                         # :except | :only | :select
    names::Vector{String} = String[]         # the selector's names; empty for `select`
    candidates::Vector{String} = String[]    # the child's face list on that side
end
function message(d::EmptyFaceSelection)
    side = startswith(d.who, "input") ? "input" : "output"
    isempty(d.candidates) &&
        return "`$(d.who)` at `$(d.path)`: `$(d.selector)` was given and the child has no " *
               "$side face, so nothing passes through — a bare call over a faceless child " *
               "says the same thing without the selector (§8.8)"
    isempty(d.names) &&
        return "`$(d.who)` at `$(d.path)`: `$(d.selector)` accepted no face of the child, so " *
               "nothing passes through — its $side faces are $(_namelist(d.candidates)) (§8.8)"
    "`$(d.who)` at `$(d.path)`: `$(d.selector)` names $(_namelist(d.names)), every $side face " *
    "of the child, so nothing passes through (§8.8)"
end

# Design: §6.3, §8.7.
"""
A `sample_times` declaration outside the value vocabulary, the residue bounds or
the key rule.
"""
@diagnostic struct RatesViolation <: Diagnostic
    path::String
    reason::Symbol   # :declaration_shape|:value_vocabulary|:multiplier|:phase|:range|:period|:offset|:unknown_child|:continuous_child
    key::Union{Nothing,Symbol} = nothing     # the offending key
    value::Any = nothing                     # the offending value
    candidates::Vector{String} = String[]    # the immediate child names
end
_rates_entry(d) = "`sample_times` at $(_at_path(d.path)), key `$(d.key)`"
function message(d::RatesViolation)
    d.reason === :declaration_shape &&
        return "$(_at_path(d.path)): `sample_times` must return a NamedTuple of child " *
               "name => `Relative`/`Absolute` entries (§8.7)"
    d.reason === :value_vocabulary &&
        return "$(_rates_entry(d)): $(repr(d.value)) — the wrappers are the whole value " *
               "vocabulary; a bare integer or a bare rational is a declaration error (§8.7)"
    # The time doors' `:range` refusals (D-459, D-465).
    d.reason === :range && d.value isa Absolute &&
        return "$(_rates_entry(d)): no base tick the model's anchors admit counts " *
               "Absolute($(d.value.Δt), $(d.value.τ)) in an `Int` (§9.2)"
    d.reason === :range && return "$(_rates_entry(d)): Relative($(d.value.D), $(d.value.Φ)) composes a divisor past `Int` (§9.1)"
    d.reason === :multiplier && return "$(_rates_entry(d)): Dₛ = $(d.value), and Dₛ ≥ 1 (§6.3)"
    d.reason === :phase && return "$(_rates_entry(d)): Φₛ = $(d.value), and 0 ≤ Φₛ < Dₛ (§6.3)"
    d.reason === :period && return "$(_rates_entry(d)): period $(d.value), and Δt > 0 (§6.3)"
    d.reason === :offset && return "$(_rates_entry(d)): offset $(d.value), and 0 ≤ τ < Δt (§6.3)"
    d.reason === :continuous_child &&
        return "`sample_times` at $(_at_path(d.path)) schedules `$(d.key)`, a continuous " *
               "component — a sample time is a discrete-tier fact; keys name discrete or " *
               "scope children (§8.7)"
    "$(_rates_entry(d)): names no immediate child of $(_at_path(d.path)) — keys are " *
    "immediate child names only; a deep key would edit another type's design from " *
    "outside (§8.7)" *
    (isempty(d.candidates) ? "" : "; its children are $(_plainlist(d.candidates))")
end

# Design: §9.3, D-501, D-507.
"""
A root input whose declared type the synthesis chain cannot value, built by
`cell_layout` from the chain's miss on `inner`, the declared type or a part of
it. `:no_method` is a struct no `probe_value` method values; `:wrong_type` a
value of another type, out of a `probe_value` method or a `zero`.
"""
@diagnostic struct MissingProbeValue <: Diagnostic
    face::Symbol                               # the root input face
    declared::Any                              # the face's declared type
    reason::Symbol                             # :no_method | :wrong_type
    inner::Any                                 # the type the chain failed on
    observed::Any = nothing                    # :wrong_type: the value's type
end
# Interpolated whole, not through `_typename` (see `AbstractAtRoot`).
function message(d::MissingProbeValue)
    head = "root input `$(d.face)` declares `$(d.declared)`, and the build synthesizes " *
           "no probe value for it: "
    if d.reason === :wrong_type
        source = d.inner <: Number ? "a `probe_value` method or `zero` returned it, and each" :
                 "a `probe_value` method returned it, and such a method"
        return head * "the value synthesized for `$(d.inner)` is a `$(d.observed)` — " * source *
               " returns a value of the type it is called at (§9.3)"
    end
    head * (d.inner === d.declared ? "" : "it holds the struct `$(d.inner)`, and ") *
    "a struct's probe value is its owner's to state — define " *
    "`probe_value(::Type{$(d.inner)})` if the type is yours, or wrap it in a struct of " *
    "your own and define the method on that (§9.3)"
end

# Design: §8.5, D-211, D-212.
"""
Two children under one name — a bare container key against the sugar, a sibling
field, or a plain duplicate.
"""
@diagnostic struct ChildNameCollision <: Diagnostic
    path::String
    name::String                             # the colliding child name
    reason::Symbol                           # :sample_times_sugar | :sibling_field | :two_children
    declarations::Vector{String} = String[]  # one entry for the bare-key arms, two for the duplicate
    field::Union{Nothing,Symbol} = nothing   # the container field the key came from
end
_declaration(d, ordinal) = ordinal ≤ length(d.declarations) ?
                           d.declarations[ordinal] : "an undetermined declaration"
message(d::ChildNameCollision) =
    d.reason === :sample_times_sugar ?
    "$(_at_path(d.path)): the bare key `$(d.name)` — " *
    "$(_declaration(d, 1)) — collides with " *
    "`sample_times`' field-name sugar, which spells one declaration for every element of " *
    "`$(d.field)` under that same name (§8.5, §8.7, D-211)" :
    d.reason === :sibling_field ?
    "$(_at_path(d.path)): the bare key `$(d.name)` — " *
    "$(_declaration(d, 1)) — collides with " *
    "container field `$(d.name)`, whose own children are named " *
    "`$(d.name)/<key>`: no " *
    "child bears the bare name, but the segment grammar that reaches those children does, " *
    "and the key shadows it — leaving them unreachable behind a diagnostic naming the " *
    "wrong child (§8.5, §6.1, D-212)" :
    "$(_at_path(d.path)): two children are named `$(d.name)` — " *
    "$(_declaration(d, 1)) and " *
    "$(_declaration(d, 2)); a child name is a path segment, and a path segment " *
    "addresses one component (§8.5, D-211)"

# Design: §8.5, D-211.
"""
`transparent_container` returning anything but `nothing` or the name of a
`NamedTuple` container field.
"""
@diagnostic struct TransparentContainerUnknown <: Diagnostic
    path::String
    field::Any                               # what the declaration returns, a `Symbol` or not
    component::String                        # the declaring type, as a string
    candidates::Vector{Symbol}               # the type's `NamedTuple` container fields, the list-in-hand
    reason::Symbol = :no_container           # :no_container | :tuple, a `Tuple` container named (D-511)
end
message(d::TransparentContainerUnknown) =
    "$(_at_path(d.path)): `transparent_container` returns `$(repr(d.field))`, which names " *
    (d.reason === :tuple ?
     "a `Tuple` container of `$(d.component)` — an index is no name, so a tuple's elements " *
     "keep their field segment, `$(d.field)/1`; " :
     "no container field of `$(d.component)` — ") *
    "its `NamedTuple` container fields are $(_namelist(d.candidates)); a name-transparent " *
    "declaration names one `NamedTuple` field whose elements are all components, the empty " *
    "one included (§8.5, D-211)"

# Design: §8.2, D-263.
"""
A primitive declaring neither `x_init` nor `s_init`, the store every leaf
declares its tier by.
"""
@diagnostic struct TierUnreadable <: Diagnostic
    path::String
    type::String                             # the component type's name
    declarations::Vector{Symbol} = Symbol[]  # the leaf declarations found
end
message(d::TierUnreadable) =
    "$(_at_path(d.path)) (`$(d.type)`) declares no store — every leaf declares its tier by its " *
    "store, mandatory even when empty: a stateless leaf writes `x_init(::C) = nothing` or " *
    "`s_init(::C) = nothing`. Its leaf declarations are $(_namelist(d.declarations)) (§8.2)"

# Design: §8.2, §8.3, D-263.
"""
A leaf with an empty store and no `y_types`, which produces nothing and stores
nothing.
"""
@diagnostic struct StatelessWithoutOutputs <: Diagnostic
    path::String
    type::String                             # the component type's name
    declarations::Vector{Symbol} = Symbol[]  # the leaf declarations found
end
message(d::StatelessWithoutOutputs) =
    "$(_at_path(d.path)) (`$(d.type)`) has an empty store and declares no `y_types`, so it " *
    "produces nothing and stores nothing — declare `y_types`, or give the store " *
    "fields and the update law that drives them. Its leaf declarations are " *
    "$(_namelist(d.declarations)) (§8.2)"

# Design: §4.3, §7.3, Appendix C, D-518, D-519, D-521.
# In the order the walk tests them; `_port_type_cause` words each and its remedy.
const PORT_TYPE_CAUSES = (:function, :symbol, :big_real, :mutable, :primitive, :not_concrete,
                          :recursive)

_port_type_cause(reason::Symbol) =
    reason === :function ?
        ("a function type", "pass a callable struct that does not subtype `Function`, or " *
         "hold the function on the component instance (§4.3)") :
    reason === :symbol ?
        ("a `Symbol`", "an enum is the label that replaces it (§4.3)") :
    reason === :big_real ?
        ("a `Real` that is not isbits", "use an isbits number type (§4.3)") :
    reason === :mutable ?
        ("a mutable type", "use a static array, or one of fixed capacity beside a count, and " *
         "hold bulk data on the instance of each component that queries it (§4.3, §4.4)") :
    reason === :primitive ?
        ("a primitive type that is neither a real nor an enum",
         "carry the value as a real or an enum, a character as its code point `UInt32(c)` (§4.3)") :
    reason === :not_concrete ?
        ("a type that is not concrete", "declare a concrete type, and carry an optional " *
         "value as a flag beside it or a `NaN` (§4.3)") :
        ("a type that holds a field of its own type, or nests its own name more than " *
         "$MAX_NAME_OCCURRENCES deep", "use a static array of fixed " *
         "capacity and a count, or an index in place of the nested value (§4.3)")

"The clause naming the type at fault, and the cause's remedy, as two strings."
function _cause_clause(declared, reason::Symbol, position)
    what, remedy = _port_type_cause(reason)
    (position == "" ? "is " : "holds `$(last(refused_position(declared)))` at `$position`, ") *
        what, remedy
end

# Design: §4.3, §7.1, §8.2, §13.5, D-215, D-265, D-316, D-506, D-507, D-518,
# D-519.
"""
A port type or input entry the leaf walk cannot lay out — no leaves, a type on
the walk that is not isbits or not admitted, by its cause, an abstract input
entry only as a function type, a walked entry whose parameters cannot follow the
scalar, a `Pinned` or `NoFeedthrough` marker below the top of an entry, or
`NoFeedthrough` on an output port; a `StopFlag` nested in another port type or
at a root input; or an entry that is no type at all.
"""
@diagnostic struct IllegalPortType <: Diagnostic
    path::String
    site::Symbol                             # :port | :face | :root_input
    name::Symbol
    declared::Any                            # the offending type; the value itself under :not_a_type
    reason::Symbol = :no_leaves              # :no_leaves | the seven causes of `PORT_TYPE_CAUSES` |
                                             # :nested_marker | :stop_flag_nested | :stop_flag_at_root |
                                             # :not_a_type | :mark_on_port | :marker_without_type |
                                             # :scalar_bound
    position::Any = nothing                  # the seven causes — the dotted position of the type
                                             # refused, "" for the port itself
end
function message(d::IllegalPortType)
    site = (d.site === :root_input ? "root input" : d.site === :face ? "input face" : "port") *
           " `$(d.name)`"
    d.reason === :not_a_type &&
        return "$(_at_path(d.path)): $site declares $(repr(d.declared)), which is no type — " *
               "a `u_types` or `y_types` entry is one type written at `Float64`, such as " *
               "`Float64` or `SVector{3, Float64}`; a tuple of types is one named entry per " *
               "port, a value such as `1.0` is written as its type, and a contract with no " *
               "entries is `(;)` or left undeclared (§8.2)"
    d.reason === :nested_marker &&
        return "$(_at_path(d.path)): $site declares $(d.declared), with a `Pinned` or " *
               "`NoFeedthrough` marker below the top of the entry — a marker wraps a whole " *
               "entry, `NoFeedthrough` outermost, and a field that never follows the scalar is " *
               "typed concretely in its struct (§8.2, D-265)"
    d.reason === :mark_on_port &&
        return "$(_at_path(d.path)): $site declares $(d.declared) — `NoFeedthrough` marks an " *
               "input that no output stage reads, so it belongs on a `u_types` entry; a port " *
               "computed from state alone is returned from `y_state` (§5.3, §8.2)"
    d.reason === :marker_without_type &&
        return "$(_at_path(d.path)): $site declares $(d.declared), a marker with no one type " *
               "under it — a marker wraps the entry's type, as in `NoFeedthrough{Float64}` (§8.2)"
    if d.reason in PORT_TYPE_CAUSES
        clause, remedy = _cause_clause(d.declared, d.reason, d.position)
        return "$(_at_path(d.path)): $site declares $(d.declared), which $clause, and a port " *
               "value is isbits — $remedy"
    end
    d.reason === :scalar_bound &&
        return "$(_at_path(d.path)): $site declares $(d.declared), which the leaf walk cannot " *
               "retype: a bound among its type parameters refuses the scalar a `Float64` " *
               "parameter takes at another activation — where the type is your own and the " *
               "bound only narrows that parameter, widen it to admit any `Real` and the entry " *
               "walks, which keeps the derivative through the port; otherwise mark the entry " *
               "`Pinned`, which keeps the type as declared at every activation (§8.2, D-263, D-506)"
    d.reason === :stop_flag_nested &&
        return "$(_at_path(d.path)): $site declares $(d.declared), which nests a " *
               "`StopFlag` — a stop request is a port of exactly `StopFlag`, rostered per port, " *
               "so publish the flag as a port of its own (§13.5, D-316)"
    d.reason === :stop_flag_at_root &&
        return "$(_at_path(d.path)): root input `$(d.name)` carries a `StopFlag`, and a stop request " *
               "is the model's, never an operator's — feed its consumers from a component's " *
               "`StopFlag` port, and stop a run from outside with `stop!` (§12.1, §13.5, D-316)"
    "$(_at_path(d.path)): $site declares $(d.declared), which has no leaves"
end

# Design: §8.2.
"""A store declared `(;)`, a retired spelling of the empty store."""
@diagnostic struct EmptyStore <: Diagnostic
    path::String
    store::Symbol                            # :x_init | :s_init | :m_init
end
message(d::EmptyStore) =
    "$(_at_path(d.path)): `$(d.store)` returns `(;)`, a retired spelling — " *
    (d.store === :m_init ? "a primitive without modes defines no `m_init`, or returns `nothing`" :
     "a stateless primitive writes `$(d.store)(::C) = nothing`") * " (§8.2)"

# Design: §7.1, §8.2, D-094.
"""
An `x_init` field, or a bare `x_init` value, outside the closed vocabulary — a
mode value, a real off the common eltype, a nested `NamedTuple`, or a wrapper
type.
"""
@diagnostic struct IllegalStateLeaf <: Diagnostic
    path::String
    name::Symbol                             # the field, `x` for a bare value (D-438)
    declared::Any                            # the offending field type
    reason::Symbol                           # :mode_value | :eltype | :nested | :wrapper
end
function message(d::IllegalStateLeaf)
    head = "$(_at_path(d.path)): `x_init` field `$(d.name)::$(d.declared)`"
    d.reason === :mode_value &&
        return "$head is not a continuous state — integers, `Bool`s and enums belong in " *
               "`m_init` (§7.1, §8.2)"
    d.reason === :eltype &&
        return "$head is not at the common eltype — state leaves are written at `Float64` " *
               "and walked to the activation scalar (§7.1, §7.2)"
    d.reason === :nested &&
        return "$head is not a state leaf — a field is one scalar or `SArray`; split it " *
               "into fields, structure comes from the component tree (§7.1)"
    "$head is not a state leaf — declare the `SVector` backing and cast where the domain " *
    "semantics are wanted (§7.1)"
end

# Design: §7.3, §8.2, D-231, D-518, D-519.
"""A store field, or a bare store value, that a cause refusing a port type refuses."""
@diagnostic struct IllegalStoreField <: Diagnostic
    path::String
    store::Symbol                            # :s_init | :m_init
    name::Symbol                             # the field, `s` or `m` for a bare value (D-438)
    declared::Any                            # the offending field type
    reason::Symbol                           # one of the seven causes of `PORT_TYPE_CAUSES`
    position::Any                            # the dotted position of the type refused, "" for the field itself
end
function message(d::IllegalStoreField)
    clause, remedy = _cause_clause(d.declared, d.reason, d.position)
    "$(_at_path(d.path)): `$(d.store)` field `$(d.name)::$(d.declared)` $clause, which a store " *
        "refuses as a port does (§7.3) — $remedy"
end

# ==============================================================================
# Nominal evaluation and activation: schedule, contract (§5.5, §8.3, §9.3, §9.5)
# ==============================================================================

# Design: §5.5, §13.8, D-493.
"""
One strongly connected cluster of the stage-2 feedthrough graph. `members` are
component paths in walk order and `wires` the cluster's own wires as
`(producer, port) => (consumer, face)`, in the same order. It carries no verdict on
the cycle.
"""
@diagnostic struct AlgebraicCycle <: Diagnostic
    members::Vector{String}
    wires::Vector{Pair{Tuple{String,Symbol},Tuple{String,Symbol}}}
end
path(d::AlgebraicCycle) = first(d.members)

_wirelist(wires) = join((_named(p..., "/") * " → " * _named(c..., "/") for (p, c) in wires), ", ")

# Design: §13.8, D-140, D-493.
message(d::AlgebraicCycle) =
    "algebraic loop among $(_namelist(d.members)): $(_wirelist(d.wires)). " *
    "Break it with a state, a `y_state` port, or a `UnitDelay`, which makes the signal " *
    "discrete, sampled every base tick and held in between (§5.5). If a member's " *
    "`y_feedthrough` does not read its input on the loop, mark that input `NoFeedthrough` " *
    "in `u_types`. If it reads that input only for an output off the loop, split or " *
    "refactor that member (§5.4, §8.2)"

# Design: §8.3.
"""One port written by both stages."""
@diagnostic struct ProducedByTwoStages <: Diagnostic
    path::String
    ports::Vector{Symbol}
end
message(d::ProducedByTwoStages) =
    "$(_at_path(d.path)): " *
    join(("`$p` by `y_state` and by `y_feedthrough`" for p in d.ports), ", ") *
    " — a port is produced once: drop it from `y_feedthrough`, or from its stage-1 " *
    "producer (§5.3, §8.3)"

# Design: §8.3.
"""A declared port no stage writes — a cell no one fills, reading as a silent zero."""
@diagnostic struct DeclaredNotProduced <: Diagnostic
    path::String
    ports::Vector{Symbol}
    products::Vector{Symbol} = Symbol[]      # the stage-product list
    state_fields::Vector{Symbol} = Symbol[]  # the tier's store field names (§5.3)
end
message(d::DeclaredNotProduced) =
    "$(_at_path(d.path)): declared port(s) $(_plainlist(d.ports)) produced by no stage — " *
    "`y_state` returns them, or `y_types` drops them (§5.3, §8.3); the stages " *
    "return $(_namelist(d.products)); the state fields are $(_namelist(d.state_fields))"

# Design: §8.3, §8.4 w5.
"""A stage returning a field `y_types` does not declare."""
@diagnostic struct UndeclaredReturnField <: Diagnostic
    path::String
    stage::String
    name::Symbol
    candidates::Vector{Symbol} = Symbol[]    # `y_types`' keys
end
message(d::UndeclaredReturnField) =
    "$(_at_path(d.path)): $(d.stage) returns `$(d.name)`, which `y_types` does not declare — " *
    "declare it, or drop it from the return; the declared ports are $(_namelist(d.candidates))"

# Design: §5.2, §9.3.
"""A stage method that returned bare `(;)`, producing no ports."""
@diagnostic struct DeadStage <: Diagnostic
    path::String
    stage::String                            # "y_state" | "y_feedthrough"
end
message(d::DeadStage) =
    "$(_at_path(d.path)): `$(d.stage)` returns bare `(;)`, producing no ports — a stage " *
    "that produces nothing computes nothing any consumer can read; return the ports the " *
    "stage owns, or drop the method so the stage is absent (§5.2, §9.3)"

# Design: §9.5, D-249.
"""
The return laws, probed. `shape` names what the return had to be shaped like and
`reason` which half of the law failed, the return's own type, its field set, or
one field's type. `event` is the event name on a handler's occurrence, at the
probe and at run time alike; the simulation time of a runtime occurrence rides
the `StepError` carrier, never the diagnostic.
"""
@diagnostic struct ConformanceFailure <: Diagnostic
    path::String
    what::String                             # the function or stage at fault
    reason::Symbol                           # :return_type | :field_set | :field_type
    shape::Symbol                            # :ports|:namedtuple|:state|:x_init|:s_init|:stores|:mode|:string
    observed::Any = nothing
    declared::Any = nothing
    field::Union{Nothing,Symbol} = nothing   # the field or port, a bare one's letter (D-437, D-438)
    observed_fields::Vector{Symbol} = Symbol[]
    declared_fields::Vector{Symbol} = Symbol[]
    activation::Any = nothing                # the activation scalar, for the pin hint
    event::Union{Nothing,Symbol} = nothing   # the event, on a handler's occurrence
end

_conformance_what(d::ConformanceFailure) =
    d.event === nothing ? d.what : "event `$(d.event)`'s $(d.what)"

_conformance_expect(shape::Symbol) =
    shape === :ports      ? "must return a NamedTuple of port values" :
    shape === :state      ? "must return a NamedTuple shaped like the state" :
    shape === :x_init     ? "must return a NamedTuple shaped like `x_init`" :
    shape === :s_init     ? "must return a NamedTuple shaped like `s_init`" :
    shape === :stores     ? "must return a NamedTuple of the stores it writes" :
    shape === :mode       ? "must return `m` as a NamedTuple" :
    shape === :string     ? "must return a `String`" :
                        "must return a NamedTuple"
_conformance_section(shape::Symbol) =
    (shape === :stores || shape === :mode) ? " (§5.2)" : shape === :string ? " (§8.2)" : ""

# Design: §9.5, D-263.
_pin(d::ConformanceFailure) =
    d.observed isa Type && d.declared isa Type &&
        d.observed <: Integer && d.declared <: AbstractFloat ?
    " — an integer literal where a real was declared: return `zero(…)` of a value at " *
    "the activation, not `0`" :
    d.declared isa Type && d.observed isa Type && d.activation isa Type ?
    _pin_hint(d.declared, d.observed, d.activation) : ""

function message(d::ConformanceFailure)
    d.reason === :return_type &&
        return "$(_at_path(d.path)): $(_conformance_what(d)) $(_conformance_expect(d.shape)), got $(d.observed)" *
               _conformance_section(d.shape)
    if d.reason === :field_set
        d.shape === :mode &&
            return "$(_at_path(d.path)): $(_conformance_what(d)) writes mode `$(d.field)`, and `m_init` declares " *
                   "$(_symtuple(d.declared_fields)) — `m` is a names-subset write (§5.2)"
        d.shape === :x_init &&
            return "$(_at_path(d.path)): $(_conformance_what(d)) returns fields $(_symtuple(d.observed_fields)), " *
                   "state has $(_symtuple(d.declared_fields)) — derivative completeness is " *
                   "structural (§7.1)"
        return "$(_at_path(d.path)): $(_conformance_what(d)) returns fields $(_symtuple(d.observed_fields)), " *
               "state has $(_symtuple(d.declared_fields)) — a state write-back is complete " *
               "against the field set (§9.3, §9.5)"
    end
    d.shape === :ports &&
        return "$(_at_path(d.path)): $(_conformance_what(d)) returns `$(d.field)`::$(d.observed), " *
               "declared $(d.declared)" * _pin(d)
    d.shape === :mode &&
        return "$(_at_path(d.path)): $(_conformance_what(d)) mode `$(d.field)` is $(d.observed), declared " *
               "$(d.declared) (§5.2)"
    d.shape === :x_init &&
        return "$(_at_path(d.path)): derivative field `$(d.field)` is $(d.observed), state field " *
               "is $(d.declared)" * _pin(d)
    "$(_at_path(d.path)): $(_conformance_what(d)) field `$(d.field)` is $(d.observed), state field is " *
    "$(d.declared)" * _pin(d)
end

# Design: §9.5, D-053, D-566.
"""
A guard returning a type other than the one its event's declared policy asks
for, at the probe or at run time.
"""
@diagnostic struct GuardForm <: Diagnostic
    path::String
    event::Symbol
    localized::Bool                          # the declared policy
    observed::Any
end
message(d::GuardForm) =
    "$(_at_path(d.path)): event `$(d.event)` is declared `localized = $(d.localized)`, and its " *
    "guard returns $(d.observed) — " *
    (d.localized ? "a localized event's guard returns the continuous sign value, a `Float64` in " *
                   "every branch, `-1.0` and not `-1`" :
                   "a non-localized event's guard returns a `Bool` in every branch") *
    " (§9.5, §10.4)"

# Design: §5.2, §8.2, §13.2, D-500.
"""
A bundle field a component function destructured that its bundle does not carry,
classified against the legal sets, or an input face a `NoFeedthrough` mark
withholds from `y_feedthrough`.
"""
@diagnostic struct BundleFieldError <: Diagnostic
    path::String
    family::String                           # "y_state" | "y_feedthrough" | "x_deriv" | "s_update" | "guard" | "handler"
    tier::Symbol                             # :continuous | :discrete
    field::Symbol                            # the requested field
    legal::Vector{Symbol}                    # the bundle's own field names, the list in hand; the
                                             # faces `y_feedthrough` receives on a withheld face
    reason::Symbol                           # :undeclared | :wrong_tier | :illegal_for_family |
                                             # :no_feedthrough
end

# Design: §5.2.
# `y_x` and `y_s` name no declaration, since a stage-1 port is a probe
# discovery.
_bundle_declaration(field::Symbol) =
    field === :x  ? "x_init"  : field === :s ? "s_init" : field === :m ? "m_init" :
    field === :ws ? "ws_init" : field === :u ? "u_types" :
    field === :y  ? "y_types" : ""

function message(d::BundleFieldError)
    d.reason === :no_feedthrough &&
        return "$(_at_path(d.path)): `$(d.family)` reads `$(d.field)`, which a `NoFeedthrough` " *
               "mark in `u_types` withholds from every output stage — it receives " *
               "$(_faceset(d.legal)). Drop the mark if an output needs the input (§5.2, §8.2)"
    head = "$(_at_path(d.path)): `$(d.family)` destructures `$(d.field)`"
    tail = " — the bundle carries $(_faceset(d.legal)) (§5.2"
    if d.reason === :undeclared
        decl = _bundle_declaration(d.field)
        return head * ", but " * _at_path(d.path) *
               (isempty(decl) ? " produces no stage-1 port" : " declares no `$decl`") *
               tail * ")"
    end
    d.reason === :wrong_tier &&
        return head * ", a $(d.tier === :continuous ? "discrete" : "continuous")-tier fact, " *
               "and $(_at_path(d.path)) is $(d.tier)" * tail * ", D-195)"
    head * ", which no `$(d.family)` bundle carries on the $(d.tier) tier" * tail * ")"
end

# Design: §5.2, §9.5.
"""A handler key naming no store the component declares."""
@diagnostic struct HandlerReturnKey <: Diagnostic
    path::String
    event::Symbol
    key::Symbol
    stores::Vector{Symbol} = Symbol[]        # `{x, m}` narrowed to what exists
end
message(d::HandlerReturnKey) =
    "$(_at_path(d.path)): event `$(d.event)`'s handler returns `$(d.key)` — a handler's keys name " *
    "the stores it writes, and this component's are " *
    (isempty(d.stores) ? "none" : _namelist(d.stores)) * " (§5.2)"

# Design: §13.2, D-248.
"""A throw out of a user-authored method the build invoked, framed with where it ran."""
@diagnostic struct UserCodeFraming <: Diagnostic
    path::String = ""                        # `COMPONENT_PATH` where a declaration or the chain ran
    fn::String                               # the method's name
    bundle::Vector{Symbol} = Symbol[]        # the bundle's field names; empty for a declaration
    inputs::String = ""                      # the synthesized inputs as a spelling; empty without `u`
    face::Union{Nothing,Symbol} = nothing    # a probe value's: the root input, once `cell_layout` fills it; a condition's: the root input
    inner::Any = nothing                     # a probe value's: the type the method was called for (§9.3); a condition's: the type converted to
    store::Union{Nothing,Symbol} = nothing   # a condition's conversion (§14.3): :x | :s | :m | :input
    field::Union{Nothing,Symbol} = nothing   # a condition's: the store's field or the authored face
    cause::Exception
end

# Design: §13.2.
function message(d::UserCodeFraming)
    head = d.store !== nothing ? _conversion_frame(d) :
        d.inner !== nothing ? _probe_value_frame(d) :
        isempty(d.bundle) ?
        "$(_at_path(d.path)): `$(d.fn)` threw while the build read its declarations (§13.2)" :
        "$(_at_path(d.path)): `$(d.fn)` threw during the build's probe — bundle " *
        _faceset(d.bundle) * (isempty(d.inputs) ? "" : ", inputs $(d.inputs)") * " (§13.2)"
    head * "\n  cause: " * sprint(showerror, d.cause)
end

# Design: D-501, D-507.
function _probe_value_frame(d::UserCodeFraming)
    where_ran = d.face === nothing ? "$(_at_path(d.path)): " : "root input `$(d.face)`: "
    during = d.face === nothing ? "the component's code called the probe-value chain" :
                                  "the build synthesized a probe value"
    d.fn == "probe_value" &&
        return where_ran * "`probe_value(::Type{$(d.inner)})` threw while " * during *
               " (§9.3, §13.2)"
    where_ran * "`zero($(d.inner))` threw while " * during * "; a method " *
    "`probe_value(::Type{$(d.inner)})` can state its probe value instead (§9.3, §13.2)"
end

# A `Dual` of the activation's tag and another width throws from inside
# ForwardDiff's `Partials` conversion with no `Dual` among the error's
# arguments, so no clause is added.
function _conversion_frame(d::UserCodeFraming)
    leaf = d.face !== nothing ? "root input `$(d.face)`" :
                                "`$(_named(d.store, d.field))` at $(_at_path(d.path))"
    held = leaf_types(d.inner)
    met = d.cause isa MethodError &&
          any(a -> a isa ForwardDiff.Dual && !(typeof(a) in held), d.cause.args)
    clause = !met ? "" :
        any(L -> L <: ForwardDiff.Dual, held) ?
        "; the value carries a `Dual` of another tag or width than this type holds" :
        "; the value carries a `Dual`, and this type holds none. A value whose type does not " *
        "declare its `Dual`s, such as a `Vector{Any}`, converts as a constant, at the declared type"
    "$leaf: `convert` to `$(d.inner)` threw on the value a condition entered (§14.3, §13.2)" * clause
end

# ==============================================================================
# Deployment, periphery and services (§9.1, §11, §12, §13.5, §14)
# ==============================================================================

# Design: §11.3, §12.6, D-232, D-522.
# Each is an immutable tuple and every site fills the payload through `collect`,
# so no two refusals share one mutable list.
const ADVANCE_LEGAL = (:initialized,)
const READER_LEGAL = (:built, :initialized, :stopped, :errored)
const STOPPED_SIM_LEGAL = (:built, :initialized, :stopped)
const REST_LEGAL = (:initialized, :stopped)
const RECORDED_LEGAL = (:initialized, :stopped, :errored)
const ROSTER_LEGAL = (:built, :stopped)

# Design: §11.3, §14.
"""A service call against a lifecycle status that does not admit it."""
@diagnostic struct ServiceLifecycle <: Diagnostic
    op::Symbol
    status::Symbol
    legal::Vector{Symbol}                    # the statuses that admit the operation
end

_advance_entry(op::Symbol) = op === :run! || op === :step!

# Design: D-488.
# `state` and `modes` have no snapshot form. The four reads freeze no roster.
_snapshot_read(op::Symbol) = op === :signal || op === :gather
_hand_read(op::Symbol) = _snapshot_read(op) || op === :state || op === :modes

message(d::ServiceLifecycle) =
    d.status === :running ?
    (_advance_entry(d.op) ?
     "`$(d.op)`: the simulation is already running — one advance owns the stores between " *
     "drains, and a second one from another thread would race it (§12.6)" :
     "`$(d.op)` is a stopped-sim operation and the simulation is running — " *
     (_hand_read(d.op) ? "" : "the roster is frozen per run and ") *
     "the loop owns the stores between drains" *
     (_snapshot_read(d.op) ? "; read the published snapshot instead, `$(d.op)(latest(sim), …)`" : "") *
     " (§11.3, §12.5, §12.6)") :
    d.status === :errored ?
    "`$(d.op)` on a simulation that ended `errored` — terminally stopped, never resumable " *
    "or re-initialized; reproduction is replaying its trace on a fresh `Simulation` " *
    "(§13.6, §12.7)" :
    d.status === :stopped ?
    "`$(d.op)` on a stopped simulation: re-running is the `stopped → init! → run!` cycle " *
    "— `init!` re-runs boundary zero and opens a fresh trajectory (§12.6)" :
    d.status === :initialized ?     # the roster's two operations alone are refused here
    "`$(d.op)` while the simulation is `initialized` — a run is open, and its roster is " *
    "fixed until the next door. Close it with `stop!(sim)` then `step!(sim)`, which advances " *
    "no step, change the roster, and open the next run with `init!`, or with `restore!` of " *
    "a checkpoint taken first (§11.3, §12.6)" :
    d.status === :built ?
    "`$(d.op)` before `init!`: the simulation is `built`, with no run open — open one with " *
    "`init!`, or with `restore!` of a checkpoint (§12.6)" :
    "`$(d.op)` on a model that is not consistent — it takes a model whose stores hold a " *
    "settled boundary, which `init!` or `restore!` establishes and a throw undoes (§12.6, §14)"

# Design: §13.5.
"""An `ignore_stop_requests` path that names no stop requester."""
@diagnostic struct StopRequestInvalid <: Diagnostic
    path::String                             # the path as given
    site::Symbol                             # :run! | :step!, the advance (D-316)
    candidates::Vector{String}               # the roster's requester paths, in roster order
end

message(d::StopRequestInvalid) =
    "`$(d.site)`'s `ignore_stop_requests` names $(_at_path(d.path)), which publishes no stop " *
    "request — the list takes `:all` or the component paths of requesters, and this " *
    "model's are $(_pathlist(d.candidates)) (§13.5)"

# --- the grid attribution (§9.2, D-187, D-466) --------------------------------
# Defined here since `DeploymentInvalid`'s payload names them and this file is
# included first. `structure.jl`'s `_grid_report` fills them.

# Design: §9.1, §9.2.
"""
One constraint-pool entry, an anchor's period or its nonzero offset, with its
leave-one-out refinement factor `Qₚ = gcd(pool ∖ p) / gcd(pool)`.
"""
struct GridEntry
    kind::Symbol                          # :period | :offset
    value::Rational{Int}
    scope::String                         # the anchor's declaring scope path
    key::Symbol                           # the anchor's declaring key
    factor::Int                           # Qₚ ≥ 1
    alternatives::Vector{Rational{Int}}   # a driving offset's nearest non-refining neighbours that fit `Int`; else empty
end

# Design: §9.2, D-459.
# A cofactor the trial division left whole may be composite.
_unfactored(prime::Int) = prime ≥ PRIME_DIVISOR_CAP^2

_anchor_label(scope::String, key::Symbol) =
    "`sample_times` at $(_at_path(scope)), key `$key`"

# Design: §9.2, D-187.
"""
The grid attribution: the pool, the coarsest admissible `Δt_base` and each prime
power of its denominator traced to its suppliers.
"""
struct GridReport
    pool::Vector{GridEntry}
    admissible::Union{Nothing,Rational{Int}}   # gcd(pool); nothing for an empty pool
    primes::Vector{@NamedTuple{prime::Int, power::Int, suppliers::Vector{Int}}}  # indices into pool
end

# Design: §9.1, Appendix C, D-256, D-261.
# Deployment parameters alone. The other keywords validate under
# `ArgumentInvalid`.
"""A deployment parameter outside its constraint, or a grid that does not close."""
@diagnostic struct DeploymentInvalid <: Diagnostic
    parameter::Symbol
    reason::Symbol   # :range|:inexact|:not_a_quantity|:missing|:both_given|:unanchored|:anchor_period|:anchor_offset
    value::Any = nothing
    related::Any = nothing                   # the value it is measured against
    paths::Vector{String} = String[]         # the unanchored components
    scope::String = ""                       # the anchor's declaring scope path, on the two anchor arms
    key::Union{Nothing,Symbol} = nothing     # the anchor's declaring key, on the two anchor arms
    grid::Union{Nothing,GridReport} = nothing   # the attribution, on the three grid refusals
    text::String
end

const _SUPERSCRIPTS = collect("⁰¹²³⁴⁵⁶⁷⁸⁹")
_superscript(power::Int) = power == 1 ? "" : join(_SUPERSCRIPTS[c - '0' + 1] for c in string(power))

_grid_label(entry::GridEntry) = "$(entry.key) $(entry.kind)"

# Design: §9.2, D-187, D-466.
# The block opens with a newline, to append to a grid refusal's first line;
# `show(::Structure)` drops the empty first piece and sets the rows under
# `grid:`.
function _grid_block(grid::GridReport)
    grid.admissible === nothing && return ""
    labels = [_anchor_label(e.scope, e.key) for e in grid.pool]
    kind_values = ["$(e.kind) $(e.value)" for e in grid.pool]
    factors = ["×$(e.factor)" for e in grid.pool]
    label_width, kind_value_width, factor_width =
        maximum(textwidth, labels), maximum(textwidth, kind_values), maximum(textwidth, factors)
    rows = ["  admissible: gcd(pool)/Q, coarsest $(grid.admissible)", "  pool:"]
    for (i, entry) in enumerate(grid.pool)
        row = "    " * rpad(labels[i], label_width) * "  " * rpad(kind_values[i], kind_value_width) *
              "  " * rpad(factors[i], factor_width)
        isempty(entry.alternatives) ||
            (row *= "  declaring " * join(entry.alternatives, " or ") *
                    " keeps $(entry.factor * grid.admissible)")
        push!(rows, rstrip(row))
    end
    prime_powers = [_unfactored(p.prime) ? "$(p.prime) unfactored" :
                    "$(p.prime)$(_superscript(p.power))" for p in grid.primes]
    isempty(prime_powers) ||
        push!(rows, "  primes: $(denominator(grid.admissible)) = " *
                    join(prime_powers, "·"))
    for (i, attribution) in enumerate(grid.primes)
        push!(rows, "    " *
                    rpad(prime_powers[i], maximum(textwidth, prime_powers)) * "  " *
                    join((_grid_label(grid.pool[j]) for j in attribution.suppliers), ", "))
    end
    "\n" * join(rows, "\n")
end

# Design: §11.3.
"""A claim naming no root input face."""
@diagnostic struct AttachUnknownFace <: Diagnostic
    device::String                           # the device type, admission not yet reached
    binding::String                          # the binding type, as a string
    face::Symbol
    candidates::Vector{Symbol} = Symbol[]    # the root input-face list
end
message(d::AttachUnknownFace) =
    "$(d.device)'s $(d.binding) claims `$(d.face)`, which names no root input face — the " *
    "root faces are $(_faceset(d.candidates)) (§11.3)"

# Design: §11.3.
"""The same device instance offered to `attach!` twice."""
@diagnostic struct AlreadyAttached <: Diagnostic
    device::String                           # the candidate's type, as a string
    incumbent::String                        # the existing roster entry's device id
    binding::String                          # the incumbent's binding type
end
message(d::AlreadyAttached) =
    "this $(d.device) instance is already rostered as $(d.incumbent) under $(d.binding) — " *
    "rebinding is spelled `detach!` then `attach!` (§11.3)"

# Design: §11.3.
"""One root input face claimed by two devices."""
@diagnostic struct ClaimConflict <: Diagnostic
    face::Symbol
    device::String
    incumbent::String
end
message(d::ClaimConflict) =
    "`$(d.face)` is claimed by both $(d.device) and $(d.incumbent) — one writer per root " *
    "input at any time (§11.3)"

# Design: §11.3, §11.6.
"""A greedy binding whose computed complement was empty — every face already claimed."""
@diagnostic struct EmptyGreedyClaim <: Warning
    device::String
    binding::String
end
message(d::EmptyGreedyClaim) =
    "$(d.device) under $(d.binding) staked the empty remainder — every root input face is " *
    "already claimed (§11.6)"

# Design: §10.2, §14.10, D-599.
"""
A real leaf of a continuous output that never carries partials, from a stage that takes
the state or an input that can carry them, under a method that solves with the state's
Jacobian. A dependence through it reads as zero there.
"""
@diagnostic struct FrozenOutput <: Warning
    path::String
    port::Symbol
    stage::Symbol     # :y_state | :y_feedthrough
    method::Symbol
end
message(d::FrozenOutput) =
    "$(_at_port(d.path, d.port)): `$(d.stage)` takes the state or an input that can carry partials, " *
    "and this output never does, so `$(d.method)` reads as zero any dependence through it — where the state " *
    "drives it on a fast path the steps shorten or the run goes wrong without a sign; drop the " *
    "`Pinned`, or ignore this where the output changes at events alone (§10.2)"

# --- the runtime channel's kinds (§11.8, §13.2, Appendix C) --------------------

# Design: §10.4, §10.6, §10.7, §11.3, §11.4, §11.6, §11.8, §12.4, §13.2,
# Appendix B, Appendix C, D-203, D-250, D-317.
# No kind carries the writer, since the cell supplies it. `DeviceJoinTimeout`'s
# `who` is the abandoned device, the payload's subject. The loop's cell is its
# writer.
"""
    MalformedDatum(cause) -> MalformedDatum

The diagnostic a [device](@ref g-device) reports for a
[bad datum](@ref g-bad-datum).

A device's [`loop`](@ref) builds one after catching its own parser error, for a
datum that failed for reasons outside the framework, such as a truncated
datagram, malformed JSON or an out-of-range field. It passes the diagnostic to
[`report!`](@ref) and goes on. The pattern is catch, stage nothing, report,
continue.

`cause` is any value the device chooses to record, such as the caught exception.
The classification is the device's, since only its author knows its parser. Any
other exception the loop lets escape reaches the framework as a `DeviceCrash`,
apart from the cases [`loop`](@ref) lists.

`MalformedDatum` is a warning, which never throws. The report is counted in the
reporting device's [`WriterStatus`](@ref) from the next [step](@ref g-step)'s
start, or in the [termination record](@ref g-termination-record)'s residue past
the last one.
"""
struct MalformedDatum <: Warning
    cause::Any
end

# Design: §11.4.
"""Out-of-schema entry: no position in the writer's compiled surface."""
struct OutOfClaimEntry <: Warning
    face::Symbol
    value::Any                      # the discarded value
    surface::Vector{Symbol}         # the writer's claim set, the list-in-hand
    incumbent::Union{Nothing,String} # who claims the face, when someone does
end

# Design: §11.3.
"""Harness write to a claimed face, naming the incumbent."""
struct ClaimedFaceEntry <: Warning
    face::Symbol
    incumbent::String
    value::Any
end

# Design: §11.4.
"""
A device's write whose pair type does not name its root input's declared type as
the value's, rejected at staging; the harness writer refuses one as `ArgumentInvalid`.
"""
struct EntryTypeMismatch <: Warning
    face::Symbol
    value::Any
    declared::Any                   # the root input's declared type
end

# Design: §10.4, D-583.
"""
Localization-budget exhaustion: the event's further crossings in the step fire at
boundary resolution. Reported once per episode, a run of steps with the fault.
"""
struct ChatteringBudget <: Warning
    path::String
    event::Symbol
    t::Float64
    budget::Int
    count::Int
end

# Design: §10.6, D-583.
"""
Firing-budget exhaustion: the event's further edges at this boundary are lost.
Reported once per episode, a run of steps with the fault.
"""
struct FiringBudget <: Warning
    path::String
    event::Symbol
    t::Float64
    budget::Int
    count::Int
end

# Design: §10.2, D-460, D-583.
"""
The floor: a substep an adaptive method took at the floor `h_min`, accepted
although its error test failed (`reason` `:rejected`), or reached once the substep
spent its attempt budget (`:budget`). `t` is the substep's start, `h` the floor
attempt's length, and `attempts` the attempts it had made. Reported into
the model's own cell once per episode, a run of steps with the fault.
"""
struct StepFloor <: Warning
    t::Float64
    h::Float64
    h_min::Float64
    attempts::Int
    reason::Symbol      # :rejected | :budget
end

# Design: §10.2, D-583, D-597.
"""
A partial derivative that is not finite in the Jacobian an implicit method takes at an
attempt's start `t`, read as zero there. `leaf` is the state whose derivative has it,
since one such partial makes others of the same derivative `NaN` too. Reported into the
model's own cell once per state and episode, a run of steps with the fault.
"""
struct NonfinitePartial <: Warning
    path::String
    leaf::String     # as `NonfiniteState`'s
    value::Float64   # the first such partial: NaN, Inf or -Inf
    t::Float64
end

# Design: §10.7, D-574.
"""Forgiveness: debt past 100 ms of wall time cleared by a re-anchor, on the loop's own cell."""
struct DebtReanchor <: Warning
    forgiven::Float64   # seconds of debt cleared
    t::Float64          # the new anchor's boundary time
    τ::Float64          # the new anchor's wall clock
end

# Design: §12.4, §13.5, D-255, D-316.
"""
An unbounded run: `run!` with `t_end = Inf` and no honoured stop request, the
interactive shape whose escape is the operator interrupt. The model has no
requester, and `ignored` is empty, or the advance ignores them all, and
`ignored` names them. It is raised once per `run!`, into the loop's own cell,
and the ring is the rate limit.
"""
struct UnboundedRun <: Warning
    t_end::Float64              # Inf
    ignored::Vector{String}     # the ignored requester paths; empty with no requester
end

# Design: §12.2, D-027, D-593.
"""
Thread-budget tightness: fewer threads than the roster plus one, the loop's own
task. Raised once per run into the loop's cell, at `run!`, against the frozen
roster. A warning and a sizing rule, never a hard error.
"""
struct ThreadBudget <: Warning
    threads::Int        # the default pool's, and the loop's own outside it
    device_tasks::Int   # the frozen roster's size, one task each
end

# Design: §9.8, §11.2.
"""
A large log: the storage a door reserved for its run's log, the whole of it or
the first page under `log_max = Inf`, passes half the machine's memory. Raised
once per run into the loop's cell. A warning, never a hard error.
"""
struct LogMemory <: Warning
    reserved::Int       # bytes the door reserved, a first page alone under `log_max = Inf`
    total::Int          # `Sys.total_memory()`, in bytes
end

# Design: §12.4.
"""
Device failure — the wrapper's catch, or the init bracket's; `required` is the
attachment's.
"""
struct DeviceCrash <: Warning
    cause::Any
    required::Bool
end

# Design: §12.4, §13.6, Appendix C, D-567.
"""
A device's `shutdown!` or `unblock!` that threw, or a `shutdown!` that an interrupt
cut, its `cause` then the `InterruptException`.
"""
struct DeviceHookFailure <: Warning
    hook::Symbol        # :shutdown! | :unblock!
    cause::Any
end

# Design: §11.6, §12.4, Appendix C, D-571.
"""
A device that a run leaves out, since a task that an earlier run abandoned still holds
it. `required` is the attachment's.
"""
struct DeviceUnavailable <: Warning
    required::Bool
end

# Design: §12.4(5), Appendix C, D-203.
"""
A join-timeout abandonment, written to the loop's own cell at the tail and
collected by the run's-end sweep into the termination record. `who` names the
abandoned device, the payload beside the cap and the final snapshot's boundary
time and index at shutdown.
"""
struct DeviceJoinTimeout <: Warning
    who::String
    timeout::Float64
    t::Float64
    boundary::Int
end

# Design: §11.8, §12.7, D-451, D-584.
"""
Live staging met by a replay: the trace feeds the drain, so a batch found in a
cell is taken and dropped rather than applied. The attribution is the cell's, as
everywhere in this channel, since the emitting site knows whose cell it writes,
and the payload is what the drop cost: the faces the batch touched, and the time
of the drain that took it, a step's start or the clock at a replaying advance's
halt. Rate-limited by
construction: the drain takes each cell once per step, the halt once more per
advance, and coalescing makes a batch at most one per writer per take, which
keeps the per-source limit.
"""
struct ReplayDiscardedStaging <: Warning
    faces::Vector{Symbol}
    t::Float64
end

# Design: §11.4.
"""The clause of a staging mismatch that says what to write, naming the cast where it cannot throw."""
function _staging_remedy(declared::Type, value)
    typeof(value) === declared &&
        return " in a pair whose own type hides the value's, as a `Pair{String,Any}` does — " *
               "build the pair from the value itself, `face => value`"
    value isa Union{Integer,AbstractFloat,Rational,AbstractIrrational} && declared <: AbstractFloat ||
        return " — `stage!` never converts: write a value of the declared type"
    (value isa Integer ? " — an integer where a real is declared, and `stage!` never converts: " :
                         " — `stage!` never converts: ") *
        "write the cast, `$declared($(invokelatest(repr, value)::String))`"    # (see `_as_type`)
end

message(d::MalformedDatum) =
    "a datum could not be mapped: $(d.cause) (§11.6)"
message(d::OutOfClaimEntry) =
    "`$(d.face)` has no position in the writer's compiled surface " *
    "$(_faceset(d.surface)) — $(repr(d.value)) discarded" *
    (d.incumbent === nothing ? "" : "; the face is claimed by $(d.incumbent)") * " (§11.4)"
message(d::ClaimedFaceEntry) =
    "`$(d.face)` is claimed by $(d.incumbent) — the harness write $(repr(d.value)) is " *
    "discarded at staging (§11.3, §11.4)"
message(d::EntryTypeMismatch) =
    "`$(d.face)` is declared $(d.declared), and the value is $(repr(d.value))::" *
    "$(typeof(d.value))$(_staging_remedy(d.declared, d.value)); the entry is discarded (§11.4)"
message(d::ChatteringBudget) =
    "$(_at_event(d.path, d.event)) exhausted its localization budget $(d.budget) at t = $(d.t) " *
    "after $(d.count) localizations — its further crossings in the step fire " *
    "at boundary resolution, and the next steps with one are not reported until a step has none (§10.4)"
message(d::FiringBudget) =
    "$(_at_event(d.path, d.event)) exhausted its firing budget $(d.budget) at t = $(d.t) after " *
    "$(d.count) firings — its further edges at this boundary are lost, and the next steps that lose " *
    "one are not reported until a step loses none (§10.6)"
message(d::StepFloor) =
    d.reason === :rejected ?
    "the substep from t = $(d.t) was accepted at the floor, $(d.h) s against h_min = " *
    "$(d.h_min) s, though its error test failed in attempt $(d.attempts) — its error is " *
    "not controlled, and further floor steps are not reported until a step takes none (§10.2)" :
    "the substep from t = $(d.t) spent its attempt budget of $(d.attempts), and its next " *
    "attempt is at the floor, $(d.h) s against h_min = $(d.h_min) s — further floor " *
    "steps are not reported until a step takes none (§10.2)"
# Design: §10.2, D-605.
# Read off what ForwardDiff does, since the name of its own flag is internal.
const _KEEPS_FINITE_PARTIALS = !isnan(ForwardDiff.partials(sqrt(ForwardDiff.Dual(0.0, 1.0, 0.0)), 2))
"""The cures of a row spoiled by a partial, where ForwardDiff's `nansafe_mode` is on (`nansafe`) or off."""
_partial_cures(nansafe::Bool) =
    (nansafe ? "" :
     "set ForwardDiff's preference `nansafe_mode`, in a project that names ForwardDiff, as the " *
     "docstring of `Rodas5P` shows, or else ") *
    "write the function so that it is smooth there, as `sqrt(v⋅v + ε²)` for `norm(v)`"
message(d::NonfinitePartial) =
    "$(_at_path(d.path)): the derivative of state leaf `$(d.leaf)` has a partial of $(d.value) at " *
    "t = $(d.t), and each such partial of it is read as zero — a function of the state, of an input " *
    "or of the clock has no finite slope there, and the steps may shorten; " *
    "$(_partial_cures(_KEEPS_FINITE_PARTIALS)); the next steps with one are not reported " *
    "until a step has none (§10.2)"
message(d::DebtReanchor) =
    "the pacer forgave $(d.forgiven) s of debt, past the limit of $DEBT_LIMIT s, and re-anchored at " *
    "t = $(d.t) (τ = $(d.τ)) rather than catch up (§10.7)"
message(d::UnboundedRun) =
    "this `run!` declared `t_end = $(d.t_end)` and " *
    (isempty(d.ignored) ? "the model publishes no stop request" :
     "ignores every stop request the model publishes, $(_faceset(d.ignored))") *
    " — nothing in the model or the clock can end it, so it runs until a " *
    "stop: `stop!(sim)`, a device's stop button, a required device leaving, or the operator " *
    "interrupt, which is the sanctioned escape from this configuration. Give " *
    "`run!` a finite `t_end`, or " *
    (isempty(d.ignored) ? "the model a `StopFlag` port, such as a `StopRequest`," :
     "honour a request by leaving its path out of `ignore_stop_requests`,") *
    " to bound it (§13.5, §12.4)"
message(d::ThreadBudget) =
    "the run occupies $(d.device_tasks + 1) tasks, the loop and one per rostered device, " *
    "on $(d.threads) thread$(d.threads == 1 ? "" : "s"), so co-resident tasks share a " *
    "thread and inputs lag — start Julia with `julia -t $(d.device_tasks + 1)` or more (§12.2)"
message(d::LogMemory) =
    "the run's log reserved $(Base.format_bytes(d.reserved)), past half of this machine's " *
    "$(Base.format_bytes(d.total)) — memory is committed as the log fills, so pass a smaller " *
    "`log_max` or a read set to `log_signals`, or switch a part off with `log_signals = false` " *
    "or `log_status = false` (§11.2, §9.8)"
message(d::DeviceCrash) =
    "the device task failed" *
    (d.required ? ", and the run requires the device" : ", and the simulation continues without it") *
    " (§12.4)\n  cause: " * sprint(showerror, d.cause)
message(d::DeviceHookFailure) =
    "`$(d.hook)` " * (d.cause isa InterruptException ? "was interrupted" : "threw") *
    (d.hook === :shutdown! ? ", so the device's resources may leak and its hardware may be " *
                             "out of its safe state (§11.6, §12.4)" :
     ", so a loop still blocked can end only through the join timeout (§12.4)") *
    "\n  cause: " * sprint(showerror, d.cause)
message(d::DeviceUnavailable) =
    "the device's task from an earlier run is still alive and may hold its hardware, so this " *
    "run leaves the device out" *
    (d.required ? ", and the run requires the device" :
                  ", and the root inputs it claims keep the values the run started with") *
    " (§11.6, §12.4)"
message(d::DeviceJoinTimeout) =
    "$(d.who) did not join within $(d.timeout)s at t = $(d.t) (boundary $(d.boundary)) — " *
    "abandoned by name rather than hanging the shutdown tail (§12.4)"
message(d::ReplayDiscardedStaging) =
    "$(_faceset(d.faces)) was staged for the step from t = $(d.t) and discarded — the trace feeds " *
    "the drain under replay, and mixing live writes into one would destroy the property " *
    "replay exists to provide; a session that wants live input is a continuation, after " *
    "the recording's end or `live!` (§12.7)"

# Design: §11.6.
"""A binding whose traits and whose methods disagree, in either direction."""
@diagnostic struct BindingContractMismatch <: Diagnostic
    binding::String                          # the binding type, by name (§13.2)
    reason::Symbol   # :claims_missing|:reads_missing|:greedy_without_input|:neither_side|
                     # :greedy_with_claims|:claims_without_input|:reads_without_output|
                     # :reads_not_namedtuple|:reads_not_selectors
    observed::Any = nothing                  # what `reads` returned, where that is the fact
    text::String
end

# Design: §11.6, D-244, D-538, D-571.
"""
The device twin of `BindingContractMismatch` — no `loop` method, `gather`
against a binding with no output side, or a write or a stop through a handle
that acts on no run.
"""
@diagnostic struct DeviceContractMismatch <: Diagnostic
    device::String                           # the device type, or the roster id where that is what the site holds
    reason::Symbol                           # :no_loop | :no_output_side | :detached | :abandoned
    text::String
end

# Design: §14.4, D-406, D-488.
"""
A read selector that does not resolve against this build, or a value read that
does not.
"""
@diagnostic struct ReadResolution <: Diagnostic
    label::Union{Nothing,Symbol} = nothing   # the read's label in the set; `nothing` for a lone read (D-488)
    selector::String                         # the selector as authored, or the value read's call
    mount::String = ""                       # the joined mount path it was authored at (D-277)
    reason::Symbol   # Appendix C's; a missed name is :undeclared, its family in `declares`
    # Both describe the read as authored, at a mount too. `path` is the mount
    # path joined to the selector's own path. `field` is the name a table
    # selector asks at its level and a store selector's head.
    path::String = ""
    field::Union{Nothing,Symbol} = nothing
    leaf::String = ""                        # the leaf address as authored
    step::String = ""                        # the step at fault, as spelled
    # :state_field | :mode_field | :input_port | :output_port at a primitive |
    # :input_face | :output_face at an assembly | :signal, or :assembly_face at `signal`
    declares::Union{Nothing,Symbol} = nothing
    declared::Any = nothing
    candidates::Vector{Symbol} = Symbol[]
end

_declares_noun(declares) = declares === :output_port ? "output port" :
                           declares === :input_port ? "input port" :
                           declares === :output_face ? "output face" :
                           declares === :input_face ? "input face" :
                           declares === :mode_field ? "mode" : "state field"

# Design: D-517.
_other_side_read(d::ReadResolution) = d.reason === :input_not_output ?
    "get_input" * chopprefix(d.selector, "get_output") :
    "get_output" * chopprefix(d.selector, "get_input")

# Design: D-437, D-438, D-488, D-490, D-517.
function message(d::ReadResolution)
    d.reason === :not_logged &&
        return _read_message(d, "the run's log does not keep its cell — the log keeps the " *
                           "whole cells of the read set given to `log_signals`, " *
                           (isempty(d.candidates) ? "which labeled nothing" :
                            "labeled $(_namelist(d.candidates))") *
                           "; a replay under another `log_signals` recovers the rest", "§11.2")
    d.reason === :store_selector && d.declares === :mode_field &&
        return _read_message(d, "it is a *store* selector — the store selectors resolve only " *
                           "against live stores, and this reader reads a published snapshot, " *
                           "which deliberately carries none; a mode reaches the log only through " *
                           "an output port, so the remedy is to declare one that returns the mode " *
                           "and read it", "§14.4, §11.2, D-490")
    d.reason === :store_selector &&
        return _read_message(d, "it is a *store* selector — the store selectors resolve only " *
                           "against live stores, and this reader reads a published snapshot, " *
                           "which deliberately carries none; the remedy is to declare the field " *
                           "public and read the port published from it", "§14.4, §11.2")
    d.reason === :deriv_at_rest &&
        return _read_message(d, "it is `get_deriv` on a model or a simulation at rest, which holds " *
                           "no derivative of its state — the `ẋ` buffer holds what the last " *
                           "integrator stage left, or zeros after `init!`; only a `TrimProblem`'s `reads` " *
                           "resolves one, and `linearize` returns the derivative at its operating " *
                           "point as `ẋ₀`", "§14.4, D-488")
    d.reason === :input_not_output &&
        return _read_message(d, "`$(d.field)` is an *input* of $(_at_path(d.path)), which " *
                           "`get_output` does not read — read it with `$(_other_side_read(d))`",
                           "§14.4, D-517")
    d.reason === :output_not_input &&
        return _read_message(d, "`$(d.field)` is an *output* of $(_at_path(d.path)), which " *
                           "`get_input` does not read — read it with `$(_other_side_read(d))`",
                           "§14.4, D-517")
    d.reason === :undeclared && d.declares === :signal &&
        return _read_message(d, "the signal table holds no signal `$(d.field)` at " *
                           "$(_at_path(d.path)) — the signals there are " *
                           "$(_namelist(d.candidates))", "§14.4, D-488")
    d.reason === :assembly_path &&
        return _read_message(d, "$(_at_path(d.path)) is an assembly, which holds no store — a " *
                           "store selector reads what a primitive keeps to itself, and a " *
                           "level's inputs and outputs are read with `get_input` and `get_output`",
                           "§14.4, D-517")
    d.reason in LEAF_REASONS && return _read_message(d, _leaf_clause(d), "§14.4, D-276")
    d.reason === :discrete_deriv &&
        return _read_message(d, "$(_at_path(d.path)) is a discrete component — a discrete `s` " *
                           "has no derivative, and `ẋ` exists on the continuous tier alone",
                           "§7.1, §14.4, D-195")
    d.reason === :store_shape && d.declares === :mode_field &&
        return _read_message(d, isempty(d.candidates) ?
                           "the address names no mode, and $(_at_path(d.path)) declares no modes" :
                           "the address names no mode, which only a bare `m` store leaves out, " *
                           "and $(_at_path(d.path))'s modes are named — they are " *
                           "$(_namelist(d.candidates)); name the mode at the head of the address",
                           "§14.4, D-438, D-490")
    d.reason === :store_shape &&
        return _read_message(d, "the address names no field, which only a bare store " *
                           "leaves out, and $(_at_path(d.path))'s state is not bare — its state " *
                           "field names are $(_namelist(d.candidates)); name the field at the " *
                           "head of the address", "§14.4, D-438")
    d.reason === :port_shape && d.declares in (:signal, :assembly_face) &&
        return _read_message(d, isempty(d.candidates) ?
                           "the read leaves the name out, and $(_at_path(d.path)) " *
                           (d.declares === :assembly_face ? "is an assembly that exports no output face" :
                                                            "declares no output port") :
                           d.declares === :assembly_face ?
                           "the read leaves the name out, which only a primitive's bare output " *
                           "admits, and $(_at_path(d.path)) is an assembly — the signals the " *
                           "table holds there are $(_namelist(d.candidates)); name one of them" :
                           "the read leaves the name out, which only a bare output admits, " *
                           "and the signals the table holds at $(_at_path(d.path)) are " *
                           "$(_namelist(d.candidates)); name one of them", "§14.4, D-437, D-488")
    d.reason === :port_shape && d.declares in (:input_face, :output_face) &&
        return _read_message(d, "the address names no $(_declares_noun(d.declares)), which only a " *
                           "primitive's bare contract leaves out, and $(_at_path(d.path)) is an " *
                           "assembly, whose faces are named — they are $(_namelist(d.candidates)); " *
                           "name the face at the head of the address", "§14.9, D-437")
    d.reason === :port_shape && isempty(d.candidates) &&
        return _read_message(d, "the address names no $(_declares_noun(d.declares)), and " *
                           "$(_at_path(d.path)) declares no $(_declares_noun(d.declares))",
                           "§14.4, D-437")
    d.reason === :port_shape &&
        return _read_message(d, "the address names no $(_declares_noun(d.declares)), which only a " *
                           "bare contract leaves out, and $(_at_path(d.path))'s are named, " *
                           "$(_namelist(d.candidates)); name the port at the head of the address",
                           "§14.4, D-437")
    _read_message(d, "$(_at_path(d.path)) declares no $(_declares_noun(d.declares)) " *
                "`$(d.field)` — its $(_declares_noun(d.declares)) names are " *
                "$(_namelist(d.candidates))")
end

# Design: §14.2, §14.3.
"""A condition leaf that does not resolve against this build."""
@diagnostic struct ConditionResolution <: Diagnostic
    path::String = ""
    store::Symbol = :input                   # :x | :s | :m | :input
    field::Union{Nothing,Symbol}             # `nothing` for a bare payload no bare declaration takes
    reason::Symbol   # :assembly_path|:unexported_face|:no_input_face|
                     # :internally_wired|:no_store|:undeclared_field|:unconvertible|
                     # :store_shape|:port_shape
    face::Union{Nothing,Symbol} = nothing    # the root input the chain lands on
    origin::String = ""                      # the tree's chain to this value
    candidates::Vector{Symbol} = Symbol[]
    declared::Any = nothing                  # the declared leaf type
    observed::Any = nothing                  # the authored value's type
    value::Any = nothing
    tier::Union{Nothing,Symbol} = nothing
    role::Union{Nothing,Symbol} = nothing    # :output_port | :input_port | :workspace | :assembly_face
    producer::Union{Nothing,Tuple{String,Symbol}} = nothing
    activation::Any = nothing                # set when this is the seeded activation's refusal
end

_cleaf(d) = d.face !== nothing ? "root input `$(d.face)`" :
            d.field === nothing ? "the bare `$(d.store === :input ? :u : d.store)` payload at " *
                                  _at_path(d.path) :
            d.store === :input ? "input face `$(d.field)` of $(_at_path(d.path))" :
                                 "`$(_named(d.store, d.field))` at $(_at_path(d.path))"
_ctail(d) = " (§14.3) [$(d.origin)]"
_role_word(role) = role === :output_port ? "an output port" :
                role === :input_port  ? "an input port" : "a workspace entry"

function message(d::ConditionResolution)
    d.reason === :assembly_path &&
        return "the condition addresses $(_at_path(d.path)), which is an assembly — " *
               "assemblies own no state, and a condition addresses components and root " *
               "inputs (§14.1, §8.5) [$(d.origin)]"
    d.reason === :unexported_face &&
        return "`$(d.field)` is no root input face — the root's inputs are " *
               "$(_namelist(d.candidates)) (§14.2) [$(d.origin)]"
    d.reason === :no_input_face &&
        return "$(_at_path(d.path)) declares no input face `$(d.field)` " *
               "— its input faces are $(_namelist(d.candidates)) (§14.2) " *
               "[$(d.origin)]"
    d.reason === :internally_wired &&
        return "$(_at_path(d.path))'s input face `$(d.field)` reaches no " *
               "root input — it is wired internally, to $(_at_port(d.producer...)), and " *
               "the first sweep overwrites it; unexported stays unpokeable (§14.2) " *
               "[$(d.origin)]"
    d.reason === :no_store &&
        return "$(_cleaf(d)) — $(_at_path(d.path)) is a $(d.tier) " *
               "component and declares " *
               "no `$(d.store)_init`" *
               (d.store === :x && d.tier === :discrete ?
                "; the discrete tier's state is `s` (D-195)" :
                d.store === :s && d.tier === :continuous ?
                "; the continuous tier's state is `x` (D-195)" :
                d.store === :m ?
                "; modes are declared by `m_init`, continuous-only (§3.2)" : "") *
               _ctail(d)
    d.reason === :store_shape &&
        return "$(_cleaf(d)) names a bare store's field `$(d.store)`, but `$(d.store)_init` " *
               "there is named, declaring $(_namelist(d.candidates)) — name the fields it " *
               "sets, `set($(d.store) = ($(first(d.candidates)) = …,))`" *
               " (§14.3, D-438) [$(d.origin)]"
    d.reason === :port_shape && d.role === :assembly_face &&
        return "$(_cleaf(d)) names the face `u` of a primitive's bare `u_types`, and " *
               "$(_at_path(d.path)) is an assembly, whose input faces are named — they are " *
               "$(_namelist(d.candidates)); name the faces it sets, `set(; u = (face = …,))` " *
               "(§14.2, D-437) [$(d.origin)]"
    d.reason === :port_shape &&
        return "$(_cleaf(d)) names the face `u` of a primitive's bare `u_types`, and the " *
               "input faces there are $(_namelist(d.candidates)) — name the faces it sets, " *
               "`set(; u = (face = …,))` (§14.2, D-437) [$(d.origin)]"
    d.reason === :undeclared_field &&
        return "$(_cleaf(d)) is not declared — `$(d.store)_init` at " *
               "$(_at_path(d.path)) " *
               "declares $(_namelist(d.candidates))" *
               (d.role === nothing ? "" :
                "; `$(d.field)` is $(_role_word(d.role)), and a condition " *
                "specifies state, " *
                "modes and root inputs — never outputs, never workspace (§14.1)") *
               _ctail(d)
    "$(_cleaf(d)) takes $(d.declared), and the authored value is " *
    "$(repr(d.value))::$(d.observed), which does not convert" *
    (d.activation === nothing ? "" :
     "; this is the seeded activation's own refusal — a value at $(d.activation) " *
     "is a decision variable and this leaf is pinned, and a decision variable descends into " *
     "neither a frozen discrete `s` nor a pinned leaf (§14.3, §9.4)") * _ctail(d)
end

# Design: §14.2.
"""One leaf written by two fragments of a `combine` — collision-intolerant by design."""
@diagnostic struct DuplicateConditionLeaf <: Diagnostic
    path::String = ""
    store::Symbol = :input
    field::Symbol
    face::Union{Nothing,Symbol} = nothing
    origins::Vector{String} = String[]       # both chains
end
_origin(d, ordinal) = ordinal ≤ length(d.origins) ?
                         d.origins[ordinal] : "an undetermined declaration"
message(d::DuplicateConditionLeaf) =
    "$(_cleaf(d)) is written twice — by $(_origin(d, 1)), and by " *
    "$(_origin(d, 2)). `combine` " *
    "is collision-intolerant by design — use `override(base, patch)` to layer (§14.2, §14.6)"

# Design: §14.2, D-278.
"""
A value handed to a condition combinator that is not a condition node, or an
empty `at` prefix.
"""
@diagnostic struct ConditionNodeMisuse <: Diagnostic
    observed::Any                            # the offending argument's type
    reason::Symbol = :not_a_node             # :not_a_node | :set_payload | :empty_prefix
    payload::Union{Nothing,Symbol} = nothing # which `set` payload, for :set_payload
    in_hand::Vector{Symbol} = Symbol[]       # the node kinds in hand
    text::String
end

# Design: §14.6.
"""An application whose condition leaves a root input with no value — nothing is written."""
@diagnostic struct UninitializedInputs <: Diagnostic
    op::Symbol
    faces::Vector{Symbol}                    # every uncovered root face, in declaration order
end
message(d::UninitializedInputs) =
    "the condition given to `$(d.op)` covers no value for root input(s) " *
    "$(_namelist(d.faces)); nothing was written (§14.6, D-068)"

# Design: §14.10.
"""A tap the tap set itself refuses, beside the reads' `ReadResolution` values."""
@diagnostic struct TapResolution <: Diagnostic
    label::Symbol                            # the read's label in the set
    selector::String                         # the selector as authored
    mount::String = ""                       # the joined mount path it was authored at (D-277)
    reason::Symbol   # the tap set's (§14.10): :tap_kind|:discrete_state|:vector_tap|:unseedable|
                     # :duplicate_site|:internally_wired
    tap::Union{Nothing,Symbol} = nothing     # :x | :u | :y
    # `path` is the mount path joined to the selector's own, `field` the name a
    # table selector asks or a store selector's head. `:unseedable` names the
    # root input instead.
    path::String = ""
    field::Union{Nothing,Symbol} = nothing
    leaf::String = ""                        # the leaf address as authored
    step::String = ""                        # the steps at fault, as spelled
    declared::Any = nothing
    list::Union{Nothing,Symbol} = nothing          # :tap_kind — the list the selector sat in
    pinning::Vector{Tuple{String,Symbol,Any}} = Tuple{String,Symbol,Any}[]  # :unseedable — (consumer path, its tier, its declared entry)
    duplicate_of::Union{Nothing,Symbol} = nothing  # :duplicate_site — the earlier tap's label
    producer::Union{Nothing,Tuple{String,Symbol}} = nothing  # :internally_wired — the port that feeds the face (D-516)
end

# Design: §14.10, D-272.
_tap_list_kinds(list) = list === :x ? "`get_state` alone" :
                        list === :u ? "`get_input` alone" : "`get_output` alone"

# Design: §14.10, D-277.
"""
The message both read kinds share, with `what` the clause and `citation` its own
group.
"""
_read_message(d, what, citation = "§14.4") =
    "the read " * (d.label === nothing ? "" : "labeled `$(d.label)` ") * "is $(d.selector)" *
    (isempty(d.mount) ? "" : ", mounted at `$(d.mount)`") *
    (d isa TapResolution && d.tap !== nothing ? " (tap `$(d.tap)`)" : "") *
    ", and $what ($citation)"

const LEAF_REASONS = (:leaf_syntax, :no_such_field, :not_indexable, :index_arity,
                      :index_bounds)

# Design: §14.4, D-276, D-510.
"""The clause for a leaf-address refusal, without the prefix or the citation."""
function _leaf_clause(d)
    d.reason === :leaf_syntax &&
        return (isempty(d.leaf) ? "its leaf address is empty" :
                "its leaf address `$(d.leaf)` cannot be read at `$(d.step)`") *
               " — an address is a name, or none on a bare store or port, followed by `.name` and " *
               "`[k]` or `[k,l]` steps"
    d.reason === :no_such_field &&
        return "`$(d.step)` steps into `$(d.declared)`, which has no " *
               (isempty(d.candidates) ? "fields" :
                "field `$(d.step[2:end])` — its fields are $(_namelist(d.candidates))")
    d.reason === :not_indexable &&
        return "`$(d.step)` indexes `$(d.declared)`, which has no components — an index " *
               "step takes an `SArray` or a tuple"
    d.reason === :index_arity &&
        return "`$(d.step)` gives $(_count_word(count(==(','), d.step) + 1)) indices to " *
               "`$(d.declared)`, which takes " *
               (d.declared <: Tuple || ndims(d.declared) == 1 ? "one" :
                "one or $(_count_word(ndims(d.declared)))")
    "`$(d.step)` is outside `$(d.declared)`"
end

_count_word(n::Int) = n ≤ 4 ? ("one", "two", "three", "four")[n] : string(n)

function message(d::TapResolution)
    d.reason === :tap_kind &&
        return _read_message(d, "it sits in the tap list `$(d.list)`, which takes " *
                           "$(_tap_list_kinds(d.list)) — membership is closed per list",
                           "§14.10, D-272")
    d.reason === :discrete_state &&
        return _read_message(d, "$(_at_path(d.path)) is a discrete component — the pass " *
                           "holds the discrete tier frozen, so a tap on its store " *
                           "`$(_named(:s, d.field))` " *
                           "could only yield a zero row and column; the recorded next move is " *
                           "the sampled-data step map Φ", "§14.10, D-197")
    d.reason === :vector_tap &&
        return _read_message(d, "the leaf it names is declared $(d.declared) — a tap is one " *
                           "scalar" * _vector_tap_remedy(d), "§14.10, D-276")
    d.reason === :unseedable && return _read_message(d, _unseedable_clause(d)...)
    d.reason === :internally_wired &&
        return _read_message(d, "`$(d.field)` is fed by $(_at_port(d.producer...)), so no " *
                           "root input holds it — a seed goes into a root input, the one cell " *
                           "nothing computes, and a face the world computes is not free",
                           "§14.10, D-516")
    _read_message(d, "it resolves to the site the tap labeled `$(d.duplicate_of)` " *
                "already seeds — one site is one column, and a second seed there " *
                "would overwrite the first", "§14.10, D-272")
end

_vector_tap_remedy(d::TapResolution) =
    !any(leaf_type -> leaf_type <: Real, leaf_types(d.declared)) ?
        ", and no step reaches a `Real` inside it, so it has no tap" :
    d.declared <: SArray && eltype(d.declared) <: Real ?
        ", so write one tap per component, each with an index step" :
        ", so step to a scalar field with `.name` and index steps, one tap per scalar"

# Design: §8.2, D-168, D-263, D-272, D-510.
"""The clause and its citation group, as a tuple."""
function _unseedable_clause(d::TapResolution)
    seed = "a seed is a `Float64` direction written into one slot, and only a " *
           "`Float64` leaf that follows the scalar takes one"
    carried = "a seed enters a `Float64` leaf a type parameter carries to the scalar"
    isempty(d.pinning) && !isempty(d.step) &&
        return ("`$(d.declared)` fixes the type of `$(d.step)`, which stays as declared at " *
                "the seeded scalar, so it takes no seed — $carried", "§14.10")
    isempty(d.pinning) && !(d.declared <: Real) &&
        return ("`$(d.declared)` fixes the type of root input `$(d.field)`, which stays as " *
                "declared at the seeded scalar, so no leaf of it takes a seed — $carried",
                "§14.10")
    isempty(d.pinning) &&
        return ("the leaf it names is declared $(d.declared), which no seed enters — $seed",
                "§14.10")
    by_entry = [(consumer, entry) for (consumer, tier, entry) in d.pinning if tier === :continuous]
    by_tier = [consumer for (consumer, tier, _) in d.pinning if tier === :discrete]
    clauses, citation = String[], ["§14.10"]
    if !isempty(by_entry)
        push!(clauses, "root input `$(d.field)` is declaredly unseedable: " *
                       join(("consumer `$consumer` declares `$entry`" for
                             (consumer, entry) in by_entry), ", ") *
                       " — promote that entry to a tolerant one, or route the tap around it")
        append!(citation, ["D-168", "D-263"])
    end
    if !isempty(by_tier)
        push!(clauses, "root input `$(d.field)` is unseedable by tier: " *
                       join(("consumer `$consumer` is on the discrete tier" for
                             consumer in by_tier), ", ") *
                       ", which the pass holds, so the cell carries no partials at any " *
                       "activation — tap the continuous cell that consumer drives, or take " *
                       "the recorded step map Φ")
        push!(citation, "D-272")
    end
    (join(clauses, "; and "), join(citation, ", "))
end

# Design: §14.7, §14.8.
"""A `TrimProblem` field that does not meet the problem's closed shape."""
@diagnostic struct TrimProblemInvalid <: Diagnostic
    field::Symbol
    reason::Symbol   # :not_a_namedtuple|:key_set|:field_types|:inverted_box|
                     # :nonpositive_tolerance|:not_a_read_set
    observed::Any = nothing
    names::Vector{Symbol} = Symbol[]         # the names in hand
    expected::Vector{Symbol} = Symbol[]      # the names it has to match
    key::Union{Nothing,Symbol} = nothing     # the offending decision, residual or check
    value::Any = nothing
    bound::Any = nothing
    bad::Vector{Pair{Symbol,Any}} = Pair{Symbol,Any}[]   # field => observed type
end

_trim_shape(field::Symbol) =
    field === :tolerances ?
        "the per-residual convergence test is an all-`Float64` NamedTuple" :
    field === :check_tolerances ?
        "the per-check tolerance set is an all-`Float64` NamedTuple" :
    field === :residuals ?
        "the residual system is a NamedTuple of named equations, " *
        "same-named as `tolerances`" :
    field === :checks ?
        "the checks are a NamedTuple of named equations, " *
        "same-named as `check_tolerances`" :
        "the decisions and their two bounds are same-named all-`Float64` " *
        "NamedTuples"
_trim_floats(field::Symbol) =
    field === :tolerances ?
        "a tolerance is a `Float64` or an integer in its residual's own physical units" :
    field === :check_tolerances ?
        "a check tolerance is a `Float64` or an integer in its check's own physical units" :
        "decisions and bounds are `Float64`s or integers"
_trim_verb(field::Symbol) = field in (:residuals, :checks) ? "returned" : "is"
_trim_bad(d) = join(("`$k`::$v" for (k, v) in d.bad), ", ")

function message(d::TrimProblemInvalid)
    d.reason === :not_a_read_set &&
        return "`reads` is $(d.observed) — the declared read set is a `reads(…)` value: " *
               "reads(name = get_deriv(\"path\", :field), …) (§14.4)"
    d.reason === :not_a_namedtuple &&
        return "`$(d.field)` $(_trim_verb(d.field)) $(d.observed) — $(_trim_shape(d.field)) " *
               "(§14.7)"
    d.reason === :key_set &&
        return d.field === :residuals ?
               "`residuals` returns $(_namelist(d.names)) and `tolerances` names " *
               "$(_namelist(d.expected)) — the two share one key set, and order is never a " *
               "mismatch (§14.7)" :
               d.field === :checks ?
               "`checks` returns $(_namelist(d.names)) and `check_tolerances` names " *
               "$(_namelist(d.expected)) — the two share one key set, and order is never a " *
               "mismatch (§14.7)" :
               "`$(d.field)` names $(_namelist(d.names)) and `guess` names " *
               "$(_namelist(d.expected)) — the three share one key set, a permuted " *
               "spelling pairing by name (§14.7)"
    d.reason === :field_types &&
        return d.field === :residuals ?
               "`residuals` field(s) $(_trim_bad(d)) — each residual is a real scalar (§14.7)" :
               d.field === :checks ?
               "`checks` field(s) $(_trim_bad(d)) — each check is a real scalar (§14.7)" :
               "`$(d.field)` field(s) $(_trim_bad(d)) — $(_trim_floats(d.field)) (§14.7)"
    d.reason === :inverted_box &&
        return "`lower` names `$(d.key)` = $(d.value) above `upper`'s $(d.bound) — a " *
               "decision's box is `lower ≤ upper`, and an inverted pair admits no point at " *
               "all (§14.7)"
    "`$(d.field)` names `$(d.key)` = $(d.value) — a tolerance is finite and strictly " *
    "positive: it is the half-width of the box its equation has to sit in" *
    (d.field === :tolerances ? ", and the normalized acceptance test divides by it" : "") *
    " (§14.7)"
end

# Design: §14.8, D-262.
"""
Boundary zero fired events at the commit, moving the committed stores off the
solved point.
"""
@diagnostic struct TrimCommitEvents <: Warning
    events::Vector{Tuple{String,Symbol}}     # component path and event name
end
message(d::TrimCommitEvents) =
    "boundary zero fired " *
    join((_at_event(p, n) for (p, n) in d.events), ", ") * " at the commit — a handler that " *
    "fires there moves the committed stores off the solved point, and the committed-state " *
    "residuals are where they actually sit (§14.5, §14.8)"

# Design: §14.8, D-262.
"""A converged solve whose committed-state residuals leave the box."""
@diagnostic struct TrimCommitResiduals <: Warning
    residuals::Vector{Tuple{Symbol,Float64,Float64}}   # name, committed value, tolerance
end
message(d::TrimCommitResiduals) =
    "this solve converged, and the residuals re-gathered after the commit leave the box: " *
    join(("`$k` = $v against $tolerance" for (k, v, tolerance) in d.residuals), ", ") *
    " — the mover is boundary zero's `x_projection`, a commit-fired handler, or a discrete " *
    "output that depends on a decision, which the search held at its value for the guess; " *
    "the verdict is not re-litigated: it gated the commit, at the solved point (§14.5, §14.8)"

# Design: §14.8.
"""A converged solve whose committed-state checks leave their tolerances."""
@diagnostic struct TrimCommitChecks <: Warning
    checks::Vector{Tuple{Symbol,Float64,Float64}}   # name, committed value, tolerance
end
message(d::TrimCommitChecks) =
    "this solve converged to a real equilibrium, and the checks read back after the " *
    "commit leave their tolerances: " *
    join(("`$k` = $v against $tolerance" for (k, v, tolerance) in d.checks), ", ") *
    " — the equilibrium is not the point the problem asked for, which is what a " *
    "params-vs-world mismatch produces under elimination (§14.7, D-262)"

# Design: §8.7, §10.5, §11.4, §11.6, §12.4, §12.6, §14.7, D-215.
"""
An argument outside its constraint — `DeploymentInvalid`'s twin off the
deployment surface.
"""
@diagnostic struct ArgumentInvalid <: Diagnostic
    call::Symbol                             # the function or the type called
    reason::Symbol
    argument::Union{Nothing,Symbol} = nothing
    value::Any = nothing
    related::Any = nothing                   # what the value is measured against: a bound, a type, the legal names
    text::String
end

"""Whether `value` is an integer count in `1:high`, a `Bool` being none."""
_is_count(value, high::Real = typemax(Int)) =
    value isa Integer && !(value isa Bool) && 1 ≤ value ≤ high

"""
An `ArgumentInvalid` `:range` for `value`, which `head`, from the argument's name
to "got", says is none of the values it takes.
"""
@noinline _out_of_range(call::Symbol, argument::Symbol, @nospecialize(value), head::String,
                        citation::String) =
    ArgumentInvalid(call = call, reason = :range, argument = argument, value = value,
                    text = "$head $(repr(value)) ($citation)")

# Design: §11.2, §14.4, §14.10, D-215, D-272, D-278, D-474.
"""
A non-selector in a read set or a tap list, a tap list that is no NamedTuple, a
non-`Reads` where one is expected, an empty `at` prefix on a read set, or a read
`series` is given under a `Series` field's name — `ConditionNodeMisuse`'s twin.
"""
@diagnostic struct ReadSetMisuse <: Diagnostic
    observed::Any                            # the offending argument's type
    reason::Symbol = :not_a_read_set         # :not_a_selector | :not_a_read_set | :tap_set | :not_a_tap_list | :empty_prefix | :reserved_label
    label::Union{Nothing,Symbol} = nothing   # the read's label, or the tap list's (`x`/`u`/`y`)
    in_hand::Vector{Symbol} = Symbol[]       # the selector kinds in hand
    text::String
end

# Design: §11.3, D-215.
"""`detach!` offered a device the roster does not hold — `AlreadyAttached`'s mirror."""
@diagnostic struct NotAttached <: Diagnostic
    device::String
    roster::Vector{String} = String[]        # the roster's device ids
end
message(d::NotAttached) =
    "this $(d.device) instance is not rostered — `detach!` releases an existing " *
    "attachment, and the roster holds " *
    (isempty(d.roster) ? "no device" : join(("`$(r)`" for r in d.roster), ", ")) * " (§11.3)"

# --- the checkpoint check and replay's entry validation (§12.6, §12.7) ----------

# Design: §11.5, §12.6, §12.7, D-584.
"""
A checkpoint, a trace's header included, disagrees with the target build, its
scalar or its deployment binding.
"""
@diagnostic struct CheckpointMismatch <: Diagnostic
    what::Symbol                             # :layout | :port | :root_input | :deployment | :schedule
                                             # | :scope | :scalar | :record | :clock
    path::String = ""                        # the component path: the per-component :layout arms, a
                                             # port, a schedule row and a rate scope (§12.7)
    name::Union{Nothing,Symbol} = nothing    # :layout's :sizes|:paths|:events|:s|:m|:x, the port, the
                                             # root input, the deployment parameter, the row's or
                                             # scope's column, the writer, or :clock's :t₀|:t;
                                             # `nothing` for the list of root inputs, rows or scopes
    expected::Any = nothing                  # the checkpoint's value; :clock's, the recording's
    found::Any = nothing                     # the target's
end

_checkpoint_layout(subject, expected, found) =
    "the $subject was $expected when the checkpoint was taken and is $found here — the " *
    "structural layout is compared against the `Build`, structural mismatch being an error and " *
    "only *parametric* difference the what-if replay (§12.7)"

_checkpoint_subject(d::CheckpointMismatch) =
    d.name === :paths ? "component-path list" :
    d.name === :sizes ? "cell-size list" :
    d.name === :events ? "event list, `(path, name)` in the priors' order," :
    d.name === :x ? "$(_at_path(d.path))'s `x` type" :
    "$(_at_path(d.path))'s $(d.name) store type"

_checkpoint_cell(cell) = cell === nothing ? "absent" : "a $(cell[1]) cell at offsets $(cell[2])"

message(d::CheckpointMismatch) =
    # A model's checkpoint goes back only at the scalar it was taken at (D-319).
    d.what === :scalar ?
    "the checkpoint was taken on a `Model{$(d.expected)}` and the target is a " *
    "`Model{$(d.found)}` — the scalar is a structural fact of the activation, and a " *
    "model's state goes back into a model at the scalar it was taken at (§9.2, §12.6)" :
    d.what === :deployment ?     # "ten" counts the parameters `_walk_deployment!` compares
    "the checkpoint was taken at `$(d.name)` = $(d.expected) and this " *
    "simulation is bound at $(d.found) — the ten trajectory-determining " *
    "deployment parameters are compared, the schedule with them, never taken as a " *
    "what-if: a deployment change moves the grid the state continues on and the times " *
    "a trace's batches apply at, which is different inputs rather than a modified model " *
    "(§12.7)" :
    d.what === :schedule && d.name === nothing ?
    "the checkpoint's schedule covers $(_pathlist(d.expected)) and " *
    "this deployment's covers $(_pathlist(d.found)) — the rows are compared " *
    "by component path, so a differing component list is reported whole: past the first " *
    "difference the rows name different components (§12.7)" :
    d.what === :schedule ?
    "the schedule row for $(_at_path(d.path)) was taken with " *
    "`$(d.name)` = $(repr(d.expected)) and this deployment binds " *
    "$(repr(d.found)) — the schedule is " *
    "compared with every column, the anchor and rate chain included, so a rate re-declared " *
    "through a different anchor at the same tick table is a different deployment (§12.7)" :
    d.what === :scope && d.name === nothing ?
    "the checkpoint's deployment opened the rate scopes $(_namelist(d.expected)) and " *
    "this deployment opens $(_namelist(d.found)) — a scope is identified by its " *
    "path and its key, so a differing scope list is reported whole rather than column by " *
    "column (§12.7)" :
    d.what === :scope ?
    "the rate scope at $(_at_path(d.path)) was taken with " *
    "`$(d.name)` = $(repr(d.expected)) and " *
    "this deployment binds $(repr(d.found)) — a scope is compared with every " *
    "column, the anchor included, because it is what the rates under it were declared " *
    "through (§12.7)" :
    d.what === :clock ?
    (d.name === :t₀ ?
     "replay: the recording's origin is t₀ = $(d.expected) and that of the checkpoint given " *
     "as `from` is $(d.found) — a record applies at its time on the one clock both share " *
     "(§12.7)" :
     "replay: the checkpoint given as `from` stands at t = $(d.found), outside the " *
     "recording, which runs from t = $(first(d.expected)) to $(last(d.expected)) (§12.7)") :
    d.what === :record ?
    "replay: $(d.name)'s record is stamped t = $(d.found), which is outside the recording's " *
    "drains, " * (last(d.expected) === nothing ? "of which it has none" :
                  "from t = $(first(d.expected)) to $(last(d.expected))") *
    " — a batch replays at the time it was drained at (§11.5, §12.7)" :
    d.what === :root_input ?
    (d.name === nothing ?
     "the checkpoint records the root input-face list $(_faceset(d.expected)) and this " *
     "build's is $(_faceset(d.found)) — the checkpoint's table holds a cell per face, so " *
     "the two lists have to agree (§11.5, §12.7)" :
     "replay: the value $(repr(d.found)) recorded for the root input `$(d.name)` does not " *
     "convert to its declared type $(d.expected) — a record is replayed through the " *
     "target's own compiled scatter (§11.4, §12.7)") :
    d.what === :port ?
    _checkpoint_layout("cell of $(_at_path(d.path))'s port `$(d.name)`",
                       _checkpoint_cell(d.expected), _checkpoint_cell(d.found)) :
    _checkpoint_layout(_checkpoint_subject(d), repr(d.expected), repr(d.found))

# Design: §11.5, §12.7.
"""A recorded writer schema naming faces the target model does not export as root inputs."""
@diagnostic struct ReplaySchemaMismatch <: Diagnostic
    writer::String                           # the trace's writer tag (§11.8's own name)
    schema::Vector{Symbol}                   # the recorded face-name → position schema
    unknown::Vector{Symbol}                  # the disagreeing names
    faces::Vector{Symbol}                    # the target's root input-face list
end
message(d::ReplaySchemaMismatch) =
    "replay: $(d.writer)'s recorded schema $(_faceset(d.schema)) names " *
    "$(_namelist(d.unknown)), which this model does not export as a root input — its root " *
    "inputs are $(_faceset(d.faces)). A recorded schema is validated against the target's " *
    "own faces before the first step, because the positional records mean nothing without " *
    "it (§11.5, §12.7)"

# Design: §12.7, D-584.
"""A record position past the writer's recorded schema, so it resolves to no face."""
@diagnostic struct ReplayUnknownFace <: Diagnostic
    position::Int
    t::Float64                               # the time of the record's drain
    writer::String                           # the trace's writer tag
end
message(d::ReplayUnknownFace) =
    "replay: the record of t = $(d.t) for $(d.writer) touches position $(d.position), which " *
    "its recorded schema does not reach — a sparse record is a position against that " *
    "schema, and nothing else resolves it (§11.5, §12.7)"
