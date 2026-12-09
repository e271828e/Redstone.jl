# The diagnostic layer (§13.1, §13.2, Appendix C, D-058, D-214, D-215): the
# closed kind set the build and the services raise, and the one carrier that
# moves it. A diagnostic is a plain value whose *type* is its kind and whose
# fields are Appendix C's payload column — paths and names as strings and
# symbols, never component instances and never model types; the declared and
# observed *port* types are the payload exception, and they are small. Severity
# is a property of the kind, read as `severity(d)` and never stored per
# occurrence (§13.2 as amended, D-214). Where an occurrence surfaces and how it
# is reported are facts of the site, not of the value, so no kind carries them.
#
# Messages are presentation: `message(d)` renders one diagnostic in the didactic
# style (state the fix, show the list-in-hand) and carries no kind name —
# the carrier's `showerror` leads each line with it. Tests match on kind plus
# payload, never on message text (§13.2).
#
# The runtime warning stream's kinds sit in their own section below, beside
# `EmptyGreedyClaim`; the cells that carry them, and the closed set `KINDS`
# they form, are `src/dataplane.jl`'s.

# Design: §13.2, Appendix B, Appendix C.
# The root of the closed kind set. Every kind is an immutable struct under it,
# with three methods: `severity(d)`, `path(d)` and `message(d)`.
"""
    Diagnostic

The abstract type of every diagnostic, the plain value a refusal or a warning
carries.

Each [kind](@ref g-kind) is a struct under `Diagnostic`, and the struct's fields
are its [payload](@ref g-payload). [`warnings`](@ref) returns a
`Vector{Diagnostic}`.
"""
abstract type Diagnostic end

# A user type's name, for a payload field or a writer label: `nameof`, never the
# type itself. Interpolating a type qualifies it with the module it is defined
# in unless that module is the printing context, so one component would be named
# differently from `Main` and from a package or test module — and some of these
# names are recorded in a trace header (§11.5) and matched on replay.
_typename(value) = string(nameof(typeof(value)))
# A `Union` has no name of its own: spell it from its members, each unqualified.
_typename(type::Type) =
    type isa Union ? "Union{" * join(_typename.(Base.uniontypes(type)), ", ") * "}" :
                     string(nameof(type))
# A plain-data type with its shape, for the two container kinds alone: the outer
# name through `_typename` and every parameter spelled the same way, so a
# `Tuple{Gain,Gain}` keeps its arity and stays unqualified. A port type is
# interpolated whole (§13.2's exception), a label goes through `_typename`.
_typespell(type::Type) =
    !(type isa DataType) || isempty(type.parameters) ? _typename(type) :
    _typename(type) * "{" *
    join((p isa Type ? _typespell(p) : string(p) for p in type.parameters), ", ") * "}"

"""
The kind's severity (§13.2, D-214): `:error` — an occurrence throws, alone or
within a collection — or `:warning`, which never throws and joins no throw. The
default is `:error`; the warning kinds override it.
"""
severity(::Diagnostic) = :error  # COV_EXCL_LINE

"""
The component or assembly path a diagnostic is attributed to, in slash form and
without decoration — the renderer's sort key within a kind group. Kinds that
name no path answer `""`.
"""
path(::Diagnostic) = ""

# `message(d)::String` is the third method; it has no default, so a kind added
# without one fails loudly at its first rendering rather than printing a stub.

# --- the shared renderings ----------------------------------------------------
# The framework's own spellings, shared so every rendering spells a component
# path, a name list and a face set the same way.

_at_path(path::AbstractString) = isempty(path) ? "the root component" : "`$path`"
_namelist(list) = isempty(list) ? "none" : join(("`$n`" for n in list), ", ")
_faceset(list) = isempty(list) ? "empty" : "{$(join(list, ", "))}"
_plainlist(list) = join(list, ", ")
_symtuple(list) = "(" * join((":$n" for n in list), ", ") * (length(list) == 1 ? ",)" : ")")

# The one spelling of a `(prefix, name)` pair, `x.q` or `plant/out`.
_named(prefix, name::Symbol, sep::AbstractString = ".") = string(prefix, sep, name)

# A port or face in a message, `plant/integrator/out` in backticks, and one of
# the root by its name alone.
_at_port(path::AbstractString, name::Symbol) =
    isempty(path) ? "`$name`" : "`$(_named(path, name, "/"))`"

# --- the carrier (§13.1, §13.2, D-222) ----------------------------------------

"""
The one carrier: a fail-fast site throws it holding a single diagnostic, a
step barrier holding the whole collection its passes returned (§13.1). The
type parameter is the policy (§13.2, D-222): the diagnostic's kind for a
fail-fast throw, `Vector{Diagnostic}` for a collected one. Rendering, `kinds`
and the catch site's species rule dispatch on it.

`warnings` carries the build's warnings so far, and is empty everywhere else: a
step that throws renders its warnings with the collection it throws, because the
artifact that would have carried them never returned (§9.1, D-250). A warning
joins no collection, so `diagnostic`, `diagnostics` and `kinds` never see one.

`structure` is the complete `Structure` when the throw left the build's door
past the structure step, and `nothing` on every other throw (§13.9, D-434). The
door fills it where it rewraps the carrier with the warnings, and the failure
descriptor is its consumer. It is typed `Any` because `Structure` is declared
after the carrier.
"""
struct DiagnosticError{P <: Union{Diagnostic, Vector{Diagnostic}}} <: Exception
    carried::P
    warnings::Vector{Diagnostic}
    structure::Any
end

DiagnosticError(d::Diagnostic, warning_list::Vector{Diagnostic} = Diagnostic[],
                structure = nothing) =
    DiagnosticError{typeof(d)}(d, warning_list, structure)
DiagnosticError(diags::AbstractVector{<:Diagnostic},
                warning_list::Vector{Diagnostic} = Diagnostic[], structure = nothing) =
    DiagnosticError{Vector{Diagnostic}}(Vector{Diagnostic}(diags), warning_list, structure)

"The one diagnostic a fail-fast throw, or a `StepError` species, carries."
diagnostic(carrier::DiagnosticError{<:Diagnostic}) = carrier.carried

"The collection a barrier's throw carries."
diagnostics(carrier::DiagnosticError{Vector{Diagnostic}}) = carrier.carried

"The kinds present in a collection, in first-appearance order — what a test asks first."
kinds(carrier::DiagnosticError{Vector{Diagnostic}}) = unique(typeof.(carrier.carried))

# Groups in first-appearance order, each sorted by path; the sort is stable, so
# two diagnostics at one path keep the order the pass produced them in.
function _groups(diags::Vector{Diagnostic})
    order = DataType[]
    for d in diags
        kind = typeof(d)
        kind in order || push!(order, kind)
    end
    [sort(filter(d -> typeof(d) === kind, diags); by = path, alg = MergeSort)
     for kind in order]
end

# The warnings tail both renderings end with, one line per warning in
# first-appearance order and in the carrier's own layout (§9.1, D-250).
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
    print(io, "DiagnosticError: ", length(diags), " diagnostics")
    isempty(warning_list) ||
        print(io, ", ", length(warning_list),
              length(warning_list) == 1 ? " warning" : " warnings")
    for group in _groups(diags), d in group
        print(io, "\n  ", nameof(typeof(d)), ": ", message(d))
    end
    _show_warnings(io, warning_list)
end

"""
A warning-severity kind's rendering for the log (§13.2, D-214's `logged`
policy): the same kind-name-leading line the carrier prints, minus the carrier
— a logged warning never throws, so it has no `showerror` to lead it. Named
`logline` rather than `logged` because the policy's name is taken here by
`logged(sim)`, the retained-snapshot accessor (§11.4), and one generic function
over both would be two unrelated meanings sharing a name.
"""
logline(d::Diagnostic) = string(nameof(typeof(d)), ": ", message(d))

"""
The build's warning channel (§9.1, D-250). `build` binds it around its three
steps, so a helper raising a warning from inside a declaration body appends to
the build's list without knowing the build — a declaration body has no artifact
in hand. Unbound is the honest standalone case, and `_warn!` logs there instead.
"""
const BUILD_WARNINGS = ScopedValue{Union{Nothing,Vector{Diagnostic}}}(nothing)

"""
Raise a warning (§9.1, D-250): append it to the bound build's list, or, outside
any build, log it directly. Logging is presentation and never a home, so the
bound case does not log here — `build` logs each warning once at return.
"""
function _warn!(d::Diagnostic)
    severity(d) === :warning ||
        throw(InternalInvariant("`$(nameof(typeof(d)))` is an error-severity kind: it is " *
                                "collected or thrown, never warned"))
    warning_list = BUILD_WARNINGS[]
    warning_list === nothing ? (@warn logline(d)) : push!(warning_list, d)
    nothing
end

# --- the runtime carrier (§13.4, D-059) ---------------------------------------

# Appendix C's time payloads are plain `Float64` (§13.4): a diagnostic is
# reportage, never a value the model differentiates through. Under a `Dual`
# activation the clock and the snapshot's stamp are `Dual`s, which `Float64` has
# no method for, so the seconds are read off the value — recursively, so a
# nested activation's `Dual{…,Dual}` unwraps too.
_seconds(t::Real) = Float64(t)
_seconds(t::ForwardDiff.Dual) = _seconds(ForwardDiff.value(t))

"""
An immutable copy of the execution cursor at the catch (§13.4): the frame a
`StepError` carries. `path` is the component's — `""` for a bare-leaf build's
own root component — and `nothing` where the cursor named none, which the
rendering drops rather than spelling as the root. `attempt` is the step's
attempt ordinal inside integration, and 0 in every other phase, which the
four-field form spells (D-452).
"""
struct CursorFrame
    path::Union{Nothing,String}
    fn::Symbol
    phase::Symbol
    index::Int
    attempt::Int
end
CursorFrame(path, fn::Symbol, phase::Symbol, index::Int) = CursorFrame(path, fn, phase, index, 0)

# A payload value, compared as one: the default for an immutable holding a
# `String` is egality, which two equal frames built apart would fail.
Base.:(==)(a::CursorFrame, b::CursorFrame) =
    a.path == b.path && a.fn === b.fn && a.phase === b.phase && a.index == b.index &&
    a.attempt == b.attempt

"""
§13.4's runtime carrier, `DiagnosticError`'s counterpart: the cursor's frame, the
clock at the failure, the boundary index, the host of the catch, and the cause.
The index is the frame-entry boundary, the replay pointer, under a frame or a
door, and the boundary the scratch stands at under a service. The parameter is the cause's type (D-225): the
diagnostic's kind when the cause is one, the exception model code threw
otherwise. A *species* is a `StepError` whose `cause` is a typed diagnostic,
which is what lets a runtime check throw its kind and reach the one catch site
as a plain thrower. `host` tells a boundary-zero throw from frame one's, since
the two share pointer 0, and a service's from both.
"""
struct StepError{C <: Union{Diagnostic, Exception}} <: Exception
    cursor::CursorFrame
    t::Float64       # `_seconds(clock.t)` at the catch: the boundary time in a boundary
                     # phase, the stage or trial time mid-integration
    boundary::Int    # the pointer: under :loop the frame-entry boundary index,
                     # replay!(…; to_boundary = boundary); under any other host the
                     # boundary the stretch's model stands at
    host::Symbol     # the catch that took the throw: :boundary_zero under init!,
                     # :overlay under overlay!, :restore under a restore,
                     # :trim and :linearize inside a service's evaluation,
                     # :loop inside a frame
    cause::C
end

# The species' payload, read as a fail-fast `DiagnosticError`'s is (D-225).
diagnostic(carrier::StepError{<:Diagnostic}) = carrier.cause

# The phase, spelled per case (§13.4). The index rides only where one applies:
# an `:integrate` frame at index 0 is the framework's own act inside the
# integrate — the nonfinite sweep — and not a stage. The attempt rides past the
# first, so a step its backend accepted at once reads as it always did (D-452).
# A phase this list does not know renders as its own symbol, never as another
# phase's spelling.
_phase_text(cursor::CursorFrame) =
    cursor.phase === :integrate  ? string(cursor.index == 0 ? "integration" :
                                                         "integration stage $(cursor.index)",
                                          cursor.attempt > 1 ? " in attempt $(cursor.attempt)" : "") :
    cursor.phase === :arrival    ? "arrival sweep" :
    cursor.phase === :validation ? "θ = 0 validation" :
    cursor.phase === :trial      ? "localization trial $(cursor.index)" :
    cursor.phase === :project    ? "projection" :
    cursor.phase === :round      ? "event round $(cursor.index)" :
    cursor.phase === :ticks      ? "tick updates" :
    cursor.phase === :drain      ? "drain" :
    cursor.phase === :evaluation ? "evaluation $(cursor.index)" : string(cursor.phase)

# Each host's three lines, in one place (§13.2, §13.4): where the throw stood,
# the call that reproduces it, and the line an interrupt takes in its place.
# Nothing reproduces an interrupt, so that line names the call that resumes
# from the pointer or runs the cut sequence again (D-441). A frame's throw takes
# the halt then `step!` at every pointer, 0 included: the halt restores the
# header and runs no boundary zero, so frame one's record is still ahead. A
# boundary-zero throw leaves no trace, so `init!` reproduces it, and an
# overlay's leaves no header, so `overlay!` on the same stopped state does
# (D-274, D-429). A restore runs no phase of a frame, so its line names the
# boundary alone, and `restore!` of the same checkpoint reproduces it. A
# service runs no frame and is a function of its arguments, so its line names
# the service and the boundary its scratch stood at, and the same call
# reproduces it.
function _host_lines(carrier::StepError)
    host, boundary, phase = carrier.host, carrier.boundary, _phase_text(carrier.cursor)
    host === :boundary_zero ? (
        "$phase of the frame from boundary $boundary",
        "init!(sim2, condition) under the same condition reproduces it",
        "an interrupt cut boundary zero, so nothing reproduces it; " *
        "init!(sim2, condition) under the same condition runs it again") :
    host === :overlay ? (
        "$phase of the frame from boundary $boundary",
        "overlay!(sim2, condition) on the same stopped state reproduces it",
        "an interrupt cut the settling, so nothing reproduces it; " *
        "overlay!(sim2, condition) on the same stopped state runs it again") :
    host === :restore ? (
        "restoring boundary $boundary",
        "restore!(sim2, cp) of the same checkpoint reproduces it",
        "an interrupt cut the restore, so nothing reproduces it; " *
        "restore!(sim2, cp) of the same checkpoint resumes from boundary $boundary") :
    host === :trim ? (
        "$phase of trim! at boundary $boundary",
        "trim!(sim2, problem; baseline, t0) with the same arguments reproduces it",
        "an interrupt cut the trim, so nothing reproduces it; " *
        "trim!(sim2, problem; baseline, t0) with the same arguments runs it again") :
    host === :linearize ? (
        "$phase of linearize at boundary $boundary",
        "linearize(sim2, tap_set; about, t0) at the same operating point reproduces it",
        "an interrupt cut the linearization, so nothing reproduces it; " *
        "linearize(sim2, tap_set; about, t0) at the same operating point runs it again") :
    ("$phase of the frame from boundary $boundary",
     "replay!(sim2, trc; to_boundary = $boundary) then step!(sim2) reproduces it",
     "an interrupt cut the frame, so nothing reproduces it; " *
     "replay!(sim2, trc; to_boundary = $boundary) resumes from the boundary it started at")
end

# §13.2's doctrine: the didactic frame first, the raw throw second. The frame
# line names the path, the function, the phase, the time and the pointer, and
# states the reproduction; a `Diagnostic` cause renders as its logline. A frame
# whose cursor named no component drops the "in …" clause entirely: `_at_path`
# spells the empty path as "the root component", which is a *component* of a
# bare-leaf build and not "nowhere".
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

"""
A nonfinite continuous-state leaf found by the boundary's first act (§13.4,
D-157): the sweep over `x` immediately after integrate returns, before
`x_projection` and before the boundary sweep, so the component whose own block
diverged is the one named — not the innocent downstream one the NaN would
reach next. Thrown as a fail-fast `DiagnosticError`, and the frame loop's
catch site makes it a `StepError` species.
"""
Base.@kwdef struct NonfiniteState <: Diagnostic
    path::String
    leaf::String     # the leaf's dotted spelling within the state, `"q"`, `"v[2]"`, `"x"` for a bare scalar (D-438)
    value::Any       # the offending value: NaN, Inf or -Inf
    t::Float64       # the time the step ended at
    boundary::Int    # the frame-entry boundary index of the step's frame, as the carrier's
end

path(d::NonfiniteState) = d.path
message(d::NonfiniteState) = string(
    _at_path(d.path), ": state leaf `", d.leaf, "` is ",
    d.value, " at t = ", d.t, ", the end of a step in the frame from boundary ",
    d.boundary, " — the model diverged; replay to ",
    d.boundary, " and step! to inspect the frame")

"""
An internal invariant firing (D-215): not a diagnostic and not a kind, because
it names no failure the user can fix. Its own exception type so the assertions
stay outside the acceptance-test contract.
"""
struct InternalInvariant <: Exception
    message::String
end

Base.showerror(io::IO, invariant::InternalInvariant) =
    print(io, "InternalInvariant: internal invariant violated: ", invariant.message)

# ==============================================================================
# The structure step — declaration and wiring (§6.1, §8.2, §8.5–§8.8; collected)
# ==============================================================================

"Appendix C, §8.4 w1: a wire end naming no port of the endpoint it resolved to, with that end's port list."
Base.@kwdef struct UnknownPort <: Diagnostic
    entry::String                            # the declaring method and entry
    endpoint::Symbol                         # :source | :destination | :connection (D-210)
    path::String = ""                        # the component that end resolved to
    spelling::String = ""                    # the endpoint path as the entry wrote it
    port::Union{Nothing,Symbol} = nothing    # the unknown port or face name
    candidates::Vector{Symbol} = Symbol[]    # that end's port list, the did-you-mean
end
path(d::UnknownPort) = d.path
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

"§6.1, §8.4 w2: an input no local wire and no `input_wires` chain feeds."
Base.@kwdef struct UnconnectedInput <: Diagnostic
    path::String
    face::Symbol
    declared::Any                            # the declared entry type, at nominal
    # the faces `input_wires` entries handed it up through, innermost first; the
    # last is the outermost face nobody wired, and none when nothing handed it up
    handed::Vector{Tuple{String,Symbol}} = Tuple{String,Symbol}[]
end
path(d::UnconnectedInput) = d.path
message(d::UnconnectedInput) =
    "$(_at_port(d.path, d.face)) declared $(d.declared) is fed by nothing" *
    (isempty(d.handed) ? "" :
     ", handed up through " * join((_at_port(p, f) for (p, f) in d.handed), ", ") *
     " and fed by nothing there") *
    " — every input is fed exactly once, by a local wire or by an `input_wires` chain " *
    "ending at a root input face (§6.1)"

"§6.1, §8.8: an input claimed twice, both producers named with their declarations."
Base.@kwdef struct TwoProducers <: Diagnostic
    path::String                             # the destination terminal's component
    port::Symbol                             # the destination terminal's port
    incumbent::String                        # the entry that claimed it first
    entry::String                            # the entry that claimed it second
    incumbent_producer::String               # the terminal, or handing face, the first entry feeds it from
    producer::String                         # the terminal, or handing face, the second entry feeds it from
end
path(d::TwoProducers) = d.path
message(d::TwoProducers) =
    "$(_at_port(d.path, d.port)) is fed twice: from $(d.incumbent_producer) by $(d.incumbent), " *
    "and from $(d.producer) by $(d.entry) — every input takes exactly one connection, " *
    "across levels included (§6.1)"

"§6.1, §8.2, §8.4 w4: a wire whose producer's declaration at `Float64` is not `<:` the consumer's entry at `Float64`."
Base.@kwdef struct WireTypeMismatch <: Diagnostic
    path::String                             # the consumer
    face::Symbol
    declared::Any                            # the declared entry type
    producer_path::String                    # "" for a root input
    producer_port::Symbol
    observed::Any                            # the producer face type
end
path(d::WireTypeMismatch) = d.path
message(d::WireTypeMismatch) =
    "$(_at_port(d.path, d.face)) declared $(d.declared), fed from " *
    (isempty(d.producer_path) ? "root input `$(d.producer_port)`" :
     _at_port(d.producer_path, d.producer_port)) *
    "::$(d.observed)"

"§6.1, §8.2, D-506: a walking producer leaf feeding a pinned entry leaf of a continuous consumer, or a producer that does not follow the scalar feeding an abstract entry that walks."
Base.@kwdef struct WalkingFaceAtFrozenEntry <: Diagnostic
    path::String                             # the consumer
    face::Symbol                             # its entry
    producer_path::String
    producer_port::Symbol
    leaf::Union{Nothing,String}              # the offending leaf's dotted spelling; `nothing` when the entry is abstract
    declared::Any                            # the entry's type there: a pinned leaf type, or the whole abstract entry
    observed::Any                            # the producer's declaration there, at the marker
end
path(d::WalkingFaceAtFrozenEntry) = d.path
# Does an entry read at the marker walk? `retype` puts the marker scalar at each
# position that follows the scalar, so the entry walks where one sits among its
# parameters.
_entry_walks(P) = P === Marker || P isa DataType && any(_entry_walks, P.parameters) ||
                  P isa Core.TypeofVararg && isdefined(P, :T) && _entry_walks(P.T)
# The other direction, chosen by the entry: an abstract entry that walks, fed by
# a producer that does not follow the scalar, pinned with a type that cannot or
# of a type with no scalar parameter, or by a root input of either kind (D-236,
# D-506).
function message(d::WalkingFaceAtFrozenEntry)
    d.leaf === nothing && _entry_walks(d.declared) &&
        return _at_port(d.path, d.face) * " is declared $(d.declared), which walks with the " *
               "activation, but " *
               (isempty(d.producer_path) ?
                "root input `$(d.producer_port)` takes $(d.observed) from its concrete consumers," :
                "$(_at_port(d.producer_path, d.producer_port)) declares $(d.observed) there,") *
               " a type that does not follow the scalar — mark the entry `Pinned`, or declare " *
               "it so that this type satisfies it at every activation (§6.1, §8.2, D-506)"
    _at_port(d.path, d.face) *
    (d.leaf === nothing || isempty(d.leaf) ? "" : " at leaf `$(d.leaf)`") *
    " is declared $(d.declared), frozen, but $(_at_port(d.producer_path, d.producer_port)) " *
    "declares $(d.observed) there, which walks with the activation — remove the entry's " *
    "`Pinned` if the consumer promotes; feed it from a non-walking source if the freeze " *
    "is genuine (§6.1, §8.2)"
end

"§8.2: a root input whose consumers all declare abstract entries, so no type determines it."
Base.@kwdef struct AbstractAtRoot <: Diagnostic
    face::Symbol
    paths::Vector{String}                    # the consuming leaves
    declared::Vector{Any}                    # their abstract entries
end
path(::AbstractAtRoot) = ""
# A port type is §13.2's one payload exception, so the entry is interpolated
# whole, as `RootInputTypeConflict` beside it does: `_typename` would strip the
# parameters and print `AbstractVector{Float64}` as `AbstractArray`.
message(d::AbstractAtRoot) =
    "root input `$(d.face)` is declared " *
    join(("$(_at_path(p))::$(P)" for (p, P) in zip(d.paths, d.declared)), ", ") *
    " — every entry is abstract, and a root input is typed by its consumers alone, so " *
    "nothing determines its type; wire `$(d.face)` to a concrete producer — in a test " *
    "rig, a stub child (§8.2, §13.7)"

"""
§8.2: two consumers of one root input face declaring different entry types.
A root input takes its type from the consumer declaration alone, so under
fan-out the concrete declaration has to be unique. The comparison is *at
nominal*, which is what makes a tolerance difference no conflict: `SVector{3,T}`
and `SVector{3,Float64}` both evaluate to `SVector{3,Float64}` there, and their
disagreement about partials is the fan-out meet (D-168), a legitimate model.
The comparison runs in the structure step's wire pass over the *concrete* entries alone;
an abstract co-consumer names no type to conflict with, and is checked against
the one the concrete entries fixed by the bound clause (D-236).
"""
Base.@kwdef struct RootInputTypeConflict <: Diagnostic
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

"§6.1, §13.3: a path that resolves to nothing, or reaches past the one level its client admits."
Base.@kwdef struct PathResolution <: Diagnostic
    entry::String                            # the condition or wiring entry
    spelling::String                         # the path as written
    reason::Symbol   # :not_a_terminal|:unknown_child|:reaches_past|:empty_path
    owner::String = ""                       # the component the path was resolved against
    segment::String = ""                     # the offending segment
    level::String = ""                       # the level it stopped at
    candidates::Vector{String} = String[]    # the sibling child names
    tail::Int = 0                            # 1 for a wiring endpoint, 0 for a bare child path
end
path(d::PathResolution) = d.spelling
function message(d::PathResolution)
    d.reason === :not_a_terminal &&
        return "$(d.entry): `$(d.spelling)` is not an endpoint — a terminal path names a " *
               "child and one of its ports or faces (§8.6)"
    d.reason === :empty_path &&
        return "$(d.entry): the empty path names no child — a path here names an immediate " *
               "child of the component in hand (§13.3)"
    d.reason === :unknown_child &&
        return "$(d.entry): `$(d.spelling)` names no child `$(d.segment)` of $(d.owner)" *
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

"§8.2: a declared store, `x_init` or `s_init`, on a primitive that defines neither `x_deriv` nor `s_update`."
Base.@kwdef struct StoreWithoutUpdate <: Diagnostic
    path::String
    store::Symbol                            # :x_init | :s_init
end
path(d::StoreWithoutUpdate) = d.path
message(d::StoreWithoutUpdate) =
    "`$(d.path)` declares `$(d.store)` but defines neither `x_deriv` nor " *
    "`s_update` — a store needs its update (§8.2)"

"§8.2: an event declared with one half, or a `state_events` entry that is not a `StateEvent` (D-215)."
Base.@kwdef struct EventHalfMissing <: Diagnostic
    path::String
    event::Symbol
    reason::Symbol                           # :guard | :handler | :not_an_event
    found::String                            # the component type's name, or the entry type's
end
path(d::EventHalfMissing) = d.path
message(d::EventHalfMissing) =
    d.reason === :not_an_event ?
    "`$(d.path)`: `state_events` entry `$(d.event)` is a `$(d.found)` — an entry is " *
    "`StateEvent(guard, handler)`, with no detection keyword (§8.2)" :
    "`$(d.path)`: event `$(d.event)`'s $(d.reason) has no method for `$(d.found)` — an " *
    "event needs both halves (§8.2)"

"§8.1, D-246: a family name the component's module binds to a function of its own — the forgotten import."
Base.@kwdef struct DeclarationShadowed <: Diagnostic
    path::String
    parent_module::String                    # the parent module, `string(M)`
    names::Vector{Symbol}                    # the foreign names, family order
end
path(d::DeclarationShadowed) = d.path
message(d::DeclarationShadowed) =
    "$(_at_path(d.path)): its module `$(d.parent_module)` defines its own " *
    "$(_namelist(d.names)), distinct from " *
    (length(d.names) == 1 ? "`Redstone.$(only(d.names))`" : "`Redstone`'s") *
    "; add `import Redstone: $(join(d.names, ", "))` (§8.1)"

"§8.5: a component declaring neither family, so its class cannot be read off declaration shape."
Base.@kwdef struct ClassUnreadable <: Diagnostic
    path::String
    type::String                             # the component type's name
    found::Vector{Symbol}                    # the `DECLARATION_FAMILY` names it does declare, family order
    assembly_family::Vector{Symbol}          # the assembly family list, the list-in-hand
    leaf_family::Vector{Symbol}              # the leaf family list, the list-in-hand
    holds_components::Bool = false
end
path(d::ClassUnreadable) = d.path
message(d::ClassUnreadable) =
    "$(_at_path(d.path))::`$(d.type)` declares neither family: " *
    "$(_namelist(d.assembly_family)) would make it an assembly, any of " *
    "$(_namelist(d.leaf_family)) a primitive (§8.5)" *
    (isempty(d.found) ? "" : " — it declares $(_namelist(d.found))") *
    (d.holds_components ?
     " — it holds components but declares no `local_wires`" : "")

"§8.5: a component declaring both families — an assembly owns no state and no contract."
Base.@kwdef struct ClassMixed <: Diagnostic
    path::String
    declarations::Vector{Symbol}             # the offending leaf declarations
end
path(d::ClassMixed) = d.path
message(d::ClassMixed) =
    "$(_at_path(d.path)) declares `local_wires` and the leaf declaration(s) " *
    "$(_plainlist(d.declarations)) — an assembly owns no state and no contract of its " *
    "own (§8.5)"

"§8.5: a container field mixing components with plain data."
Base.@kwdef struct ContainerMixed <: Diagnostic
    path::String
    field::Symbol
    keys::Vector{Any}                        # the non-component element keys or indices
    types::Vector{String}                    # the unique non-component element types, spelled with their shape (§13.2)
end
path(d::ContainerMixed) = d.path
message(d::ContainerMixed) =
    "$(_at_path(d.path)): container field `$(d.field)` mixes components with " *
    "$(_plainlist(d.types)) at $(_namelist(d.keys)) — a container holds components only " *
    "(§8.5)"

"§8.5: a container whose element is itself a component-bearing container — deeper grouping is what assemblies are for."
Base.@kwdef struct ContainerNested <: Diagnostic
    path::String
    field::Symbol
    keys::Vector{Any}                        # the offending element keys or indices
    types::Vector{String}                    # their types, spelled with their shape, one per key (§13.2)
end
path(d::ContainerNested) = d.path
message(d::ContainerNested) =
    "$(_at_path(d.path)): container field `$(d.field)` holds containers at " *
    "$(_namelist(d.keys)) ($(_plainlist(d.types))) — containers of containers are " *
    "rejected in the first cut; deeper grouping is an assembly (§8.5)"

"§5.2, §8.2, §8.5, D-263: a declaration written in the other tier's form, a `Pinned` entry on a discrete leaf, or `x_projection` on a stateless one."
Base.@kwdef struct DeclarationOnWrongTier <: Diagnostic
    path::String
    declaration::Symbol                      # the offending declaration
    reason::Symbol                           # :tier_form | :pinned_entry | :no_manifold
    found::Union{Nothing,Symbol} = nothing   # the tier the declaration is written in
    announced::Union{Nothing,Symbol} = nothing  # the tier the other declarations announce
    entry::Union{Nothing,Symbol} = nothing   # the `Pinned` entry, on the `:pinned_entry` arm
end
path(d::DeclarationOnWrongTier) = d.path
message(d::DeclarationOnWrongTier) =
    d.reason === :no_manifold ?
    "$(_at_path(d.path)) declares `$(d.declaration)` but no `x_init` — there is no state " *
    "manifold to project onto (§5.2)" :
    d.reason === :pinned_entry ?
    "$(_at_path(d.path)): entry `$(d.entry)` is declared `Pinned` in `$(d.declaration)`, " *
    "but this leaf is discrete, where every leaf is pinned — drop the marker (§8.2, §8.5)" :
    "$(_at_path(d.path)): `$(d.declaration)` is declared in the $(d.found)-tier form, but this " *
    "component's other declarations announce the $(d.announced) tier (§8.2)"

"§8.2, §8.5, §8.6, §14.4, D-046, D-437, D-511: a declared name that is no Julia identifier — a child name, a face, a contract or store key, or a field of a value the leaf walk opens."
Base.@kwdef struct IllegalName <: Diagnostic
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
path(d::IllegalName) = d.path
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
    # A `Group`'s field `children` is one the author never wrote, so its key goes
    # unqualified.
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

"§8.6: one face name declared twice — across an assembly's two methods, or at a primitive root."
Base.@kwdef struct FaceNameCollision <: Diagnostic
    path::String
    faces::Vector{String}
    site::Symbol                             # :assembly | :root
end
path(d::FaceNameCollision) = d.path
message(d::FaceNameCollision) =
    d.site === :root ?
    "$(_at_path("")): face name(s) $(_plainlist(d.faces)) appear twice — at the root a " *
    "primitive's faces are its `u_types` and `y_types` keys together, and a key " *
    "declared in both is the same build error a duplicate assembly face name is (§8.6)" :
    "$(_at_path(d.path)): face name(s) $(_plainlist(d.faces)) appear twice — face names " *
    "are unique across `input_wires` and `output_wires` together; to route " *
    "one input face to several children, write `name => (path, path, …)` (§8.6)"

"§8.6, D-477: a wire declaration whose value is no collection of pairs, a bare `Pair` included."
Base.@kwdef struct IllegalWireEntry <: Diagnostic
    path::String
    declaration::Symbol                      # :local_wires | :input_wires | :output_wires
    reason::Symbol                           # :bare_pair | :not_a_pair | :not_a_collection
    spelling::String                         # the value or the entry at fault, as `repr` text
end
path(d::IllegalWireEntry) = d.path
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
    "$at returns `$(d.spelling)`, which is no collection of pairs — it returns a tuple of " *
    "entries written $shape, and `()` for none (§8.6)"
end

"§8.6: an entry whose endpoint resolves to a port of the opposite direction."
Base.@kwdef struct FaceDirectionConflict <: Diagnostic
    entry::String                            # the declaring method and entry
    path::String                             # the child the endpoint resolved to
    spelling::String                         # the endpoint path as written
    found::Symbol                            # :input | :output — the resolved direction
    wanted::Symbol                           # :producer | :consumer — the entry's side
end
path(d::FaceDirectionConflict) = d.path
message(d::FaceDirectionConflict) =
    "$(d.entry): `$(d.spelling)` resolves to " *
    (d.found === :input ? "an input" : "an output") * " of $(_at_path(d.path)), but this " *
    "entry's endpoint is a $(d.wanted) — direction is declared by the method (§8.6)"

"§8.8: a passthrough filter naming faces the child does not have, or giving more than one selector."
Base.@kwdef struct UnknownFaceSelection <: Diagnostic
    who::String                              # the calling helper
    path::String                             # the child's full path
    reason::Symbol                           # :multiple_selectors | :unknown_names
    names::Vector{String} = String[]         # the offending names, or the selectors given
    candidates::Vector{String} = String[]    # the child's face list
end
path(d::UnknownFaceSelection) = d.path
message(d::UnknownFaceSelection) =
    d.reason === :multiple_selectors ?
    "`$(d.who)` at `$(d.path)`: $(_namelist(d.names)) were given together — the three " *
    "selectors are exclusive, one per call, and a second rule takes a second call (§8.8)" :
    "`$(d.who)` at `$(d.path)`: $(_namelist(d.names)) " *
    "$(length(d.names) == 1 ? "names" : "name") no face of that child — its faces are " *
    "$(_namelist(d.candidates)) (§8.8)"

"§8.8, D-251: a passthrough selector that kept no face of the child."
Base.@kwdef struct EmptyFaceSelection <: Diagnostic
    who::String                              # the calling helper
    path::String                             # the child's full path
    # `:only` is in the vocabulary but never constructed by the helper: a
    # non-empty `only` of known names keeps them all (`_passthrough_faces`).
    selector::Symbol                         # :except | :only | :select
    names::Vector{String} = String[]         # the selector's names; empty for `select`
    candidates::Vector{String} = String[]    # the child's face list on that side
end
severity(::EmptyFaceSelection) = :warning  # COV_EXCL_LINE
path(d::EmptyFaceSelection) = d.path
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

"§6.3, §8.7: a `sample_times` declaration outside the value vocabulary, the residue bounds or the key rule."
Base.@kwdef struct RatesViolation <: Diagnostic
    path::String
    reason::Symbol   # :declaration_shape|:value_vocabulary|:multiplier|:phase|:range|:period|:offset|:unknown_child|:continuous_child
    key::Union{Nothing,Symbol} = nothing     # the offending key
    value::Any = nothing                     # the offending value
    candidates::Vector{String} = String[]    # the immediate child names
end
path(d::RatesViolation) = d.path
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

"""
§9.3, D-501, D-507: a root input whose declared type the synthesis chain cannot
value, built by `cell_layout` from the chain's miss on `inner`, the declared type
or a part of it. `:no_method` is a struct no `probe_value` method values;
`:wrong_type` a value of another type, out of a `probe_value` method or a `zero`.
"""
Base.@kwdef struct MissingProbeValue <: Diagnostic
    face::Symbol                               # the root input face
    declared::Any                              # the face's declared type
    reason::Symbol                             # :no_method | :wrong_type
    inner::Any                                 # the type the chain failed on
    observed::Any = nothing                    # :wrong_type: the value's type
end
path(::MissingProbeValue) = ""                 # a root input's path is the root's
# The remedy spells the type with its parameters, so the types are interpolated
# directly, as `IllegalPortType` does; `_typename` would strip them. A struct the
# reader does not own takes no lawful method at the face, so the message names
# the wrapper beside the method.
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

"§8.5, D-211, D-212: two children under one name — a bare container key against the sugar, a sibling field, or a plain duplicate."
Base.@kwdef struct ChildNameCollision <: Diagnostic
    path::String
    name::String                             # the colliding child name
    reason::Symbol                           # :sample_times_sugar | :sibling_field | :two_children
    declarations::Vector{String} = String[]  # one entry for the bare-key arms, two for the duplicate
    field::Union{Nothing,Symbol} = nothing   # the container field the key came from
end
path(d::ChildNameCollision) = d.path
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

"§8.5, D-211: `transparent_container` returning anything but `nothing` or the name of a `NamedTuple` container field."
Base.@kwdef struct TransparentContainerUnknown <: Diagnostic
    path::String
    field::Any                               # what the declaration returns, a `Symbol` or not
    component::String                        # the declaring type, as a string
    candidates::Vector{Symbol}               # the type's `NamedTuple` container fields, the list-in-hand
    reason::Symbol = :no_container           # :no_container | :tuple, a `Tuple` container named (D-511)
end
path(d::TransparentContainerUnknown) = d.path
message(d::TransparentContainerUnknown) =
    "$(_at_path(d.path)): `transparent_container` returns `$(repr(d.field))`, which names " *
    (d.reason === :tuple ?
     "a `Tuple` container of `$(d.component)` — an index is no name, so a tuple's elements " *
     "keep their field segment, `$(d.field)/1`; " :
     "no container field of `$(d.component)` — ") *
    "its `NamedTuple` container fields are $(_namelist(d.candidates)); a name-transparent " *
    "declaration names one `NamedTuple` field whose elements are all components, the empty " *
    "one included (§8.5, D-211)"

"§8.2, D-263: a primitive declaring neither `x_init` nor `s_init`, the store every leaf declares its tier by."
Base.@kwdef struct TierUnreadable <: Diagnostic
    path::String
    type::String                             # the component type's name
    declarations::Vector{Symbol} = Symbol[]  # the leaf declarations found
end
path(d::TierUnreadable) = d.path
message(d::TierUnreadable) =
    "$(_at_path(d.path)) (`$(d.type)`) declares no store — every leaf declares its tier by its " *
    "store, mandatory even when empty: a stateless leaf writes `x_init(::C) = nothing` or " *
    "`s_init(::C) = nothing`. Its leaf declarations are $(_namelist(d.declarations)) (§8.2)"

"§8.2, §8.3, D-263: a leaf with an empty store and no `y_types`, which produces nothing and stores nothing."
Base.@kwdef struct StatelessWithoutOutputs <: Diagnostic
    path::String
    type::String                             # the component type's name
    declarations::Vector{Symbol} = Symbol[]  # the leaf declarations found
end
path(d::StatelessWithoutOutputs) = d.path
message(d::StatelessWithoutOutputs) =
    "$(_at_path(d.path)) (`$(d.type)`) has an empty store and declares no `y_types`, so it " *
    "produces nothing and stores nothing — declare `y_types`, or give the store " *
    "fields and the update law that drives them. Its leaf declarations are " *
    "$(_namelist(d.declarations)) (§8.2)"

"§4.3, §7.1, §8.2, §13.5, D-215, D-237, D-243, D-265, D-316, D-506, D-507: a port type the leaf walk cannot lay out — no leaves, a mutable type on the walk, a primitive type on the walk that is neither a real nor an enum, a walked entry whose parameters cannot follow the scalar, an opaque leaf at a root input, a `Pinned` or `NoFeedthrough` marker below the top of an entry, or `NoFeedthrough` on an output port; a `StopFlag` nested in another port type or at a root input; or an entry that is no type at all."
Base.@kwdef struct IllegalPortType <: Diagnostic
    path::String
    site::Symbol                             # :port | :face | :root_input
    name::Symbol
    declared::Any                            # the offending type; the value itself under :not_a_type
    reason::Symbol = :no_leaves              # :no_leaves | :mutable | :primitive | :handle_at_root |
                                             # :nested_marker | :stop_flag_nested | :stop_flag_at_root |
                                             # :not_a_type | :mark_on_port | :marker_without_type |
                                             # :scalar_bound
    position::Any = nothing                  # :mutable, :primitive, :handle_at_root — the dotted
                                             # position of the type refused, "" for the port itself
end
path(d::IllegalPortType) = d.path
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
    d.reason === :mutable &&
        return "$(_at_path(d.path)): $site declares $(d.declared), which is " *
               "mutable$(d.position == "" ? "" : " at `$(d.position)`") — a port value is " *
               "immutable, bulk data rides behind an immutable handle (§4.4)"
    d.reason === :primitive &&
        return "$(_at_path(d.path)): $site declares $(d.declared), which " *
               (d.position == "" ? "is a primitive type" :
                "holds `$(last(unstorable_position(d.declared)))` at `$(d.position)`") *
               " — the leaf walk stores a " *
               "primitive type as a real or an enum alone, so carry the value as one, a " *
               "character as its code point `UInt32(c)` (§4.3)"
    d.reason === :scalar_bound &&
        return "$(_at_path(d.path)): $site declares $(d.declared), which the leaf walk cannot " *
               "retype: a bound among its type parameters refuses the scalar a `Float64` " *
               "parameter takes at another activation — where the type is your own and the " *
               "bound only narrows that parameter, widen it to admit any `Real` and the entry " *
               "walks, which keeps the derivative through the port; otherwise mark the entry " *
               "`Pinned`, which keeps the type as declared at every activation (§8.2, D-263, D-506)"
    d.reason === :handle_at_root &&
        return "$(_at_path(d.path)): root input `$(d.name)` declares $(d.declared), " *
               (d.position == "" ? "an opaque leaf, which has" :
                "which holds `$(last(opaque_position(d.declared)))` at `$(d.position)`, an " *
                "opaque leaf with") *
               " no synthesis and no producer here — wire a component that " *
               "emits it, or a stub child in a rig (§8.2, §13.7, D-237, D-364)"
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

"§8.2: a store declared `(;)`, a retired spelling of the empty store."
Base.@kwdef struct EmptyStore <: Diagnostic
    path::String
    store::Symbol                            # :x_init | :s_init | :m_init
end
path(d::EmptyStore) = d.path
message(d::EmptyStore) =
    "$(_at_path(d.path)): `$(d.store)` returns `(;)`, a retired spelling — " *
    (d.store === :m_init ? "a primitive without modes defines no `m_init`, or returns `nothing`" :
     "a stateless primitive writes `$(d.store)(::C) = nothing`") * " (§8.2)"

"§7.1, §8.2, D-094: an `x_init` field, or a bare `x_init` value, outside the closed vocabulary — a mode value, a real off the common eltype, a nested `NamedTuple`, or a wrapper type."
Base.@kwdef struct IllegalStateLeaf <: Diagnostic
    path::String
    name::Symbol                             # the field, `x` for a bare value (D-438)
    declared::Any                            # the offending field type
    reason::Symbol                           # :mode_value | :eltype | :nested | :wrapper
end
path(d::IllegalStateLeaf) = d.path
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

"§7.3, §8.2, D-231: a store field, or a bare store value, that is neither isbits nor a `Symbol`."
Base.@kwdef struct IllegalStoreField <: Diagnostic
    path::String
    store::Symbol                            # :s_init | :m_init
    name::Symbol                             # the field, `s` or `m` for a bare value (D-438)
    declared::Any                            # the offending field type
end
path(d::IllegalStoreField) = d.path
message(d::IllegalStoreField) =
    "$(_at_path(d.path)): `$(d.store)` field `$(d.name)::$(d.declared)` is not a store value — store values are isbits or `Symbol`s; text and bulk data " *
    "belong on the component instance (§7.3)"

# ==============================================================================
# The nominal evaluation and activation — schedule and contract conformance
# (§5.5, §8.3, §9.3, §9.5)
# ==============================================================================

"""
§5.5, §13.8: one strongly connected cluster of the stage-2 feedthrough graph.
`members` are component paths in walk order and `wires` the cluster's own
wires as `producer/port => consumer/face`, in the same order. It carries no
verdict on the cycle (D-493).
"""
Base.@kwdef struct AlgebraicCycle <: Diagnostic
    members::Vector{String}
    wires::Vector{Pair{String,String}}
end
path(d::AlgebraicCycle) = first(d.members)

# The cluster read out: its wires as one loop, then every exit, the delay with
# its tier caveat, the mark and the ladder's two remedies (§13.8, D-140, D-493).
_wirelist(wires) = join(("$p → $c" for (p, c) in wires), ", ")

message(d::AlgebraicCycle) =
    "algebraic loop among $(_namelist(d.members)): $(_wirelist(d.wires)). " *
    "Break it with a state, a `y_state` port, or a `UnitDelay`, which makes the signal " *
    "discrete, sampled every base tick and held in between (§5.5). If a member's " *
    "`y_feedthrough` does not read its input on the loop, mark that input `NoFeedthrough` " *
    "in `u_types`. If it reads that input only for an output off the loop, split or " *
    "refactor that member (§5.4, §8.2)"

"§8.3: one port written by both stages."
Base.@kwdef struct ProducedByTwoStages <: Diagnostic
    path::String
    ports::Vector{Symbol}
end
path(d::ProducedByTwoStages) = d.path
message(d::ProducedByTwoStages) =
    "$(_at_path(d.path)): " *
    join(("`$p` by `y_state` and by `y_feedthrough`" for p in d.ports), ", ") *
    " — a port is produced once: drop it from `y_feedthrough`, or from its stage-1 " *
    "producer (§5.3, §8.3)"

"§8.3: a declared port no stage writes — a cell no one fills, reading as a silent zero."
Base.@kwdef struct DeclaredNotProduced <: Diagnostic
    path::String
    ports::Vector{Symbol}
    products::Vector{Symbol} = Symbol[]      # the stage-product list
    state_fields::Vector{Symbol} = Symbol[]  # the tier's store field names (§5.3)
end
path(d::DeclaredNotProduced) = d.path
message(d::DeclaredNotProduced) =
    "$(_at_path(d.path)): declared port(s) $(_plainlist(d.ports)) produced by no stage — " *
    "`y_state` returns them, or `y_types` drops them (§5.3, §8.3); the stages " *
    "return $(_namelist(d.products)); the state fields are $(_namelist(d.state_fields))"

"§8.3, §8.4 w5: a stage returning a field `y_types` does not declare."
Base.@kwdef struct UndeclaredReturnField <: Diagnostic
    path::String
    stage::String
    name::Symbol
    candidates::Vector{Symbol} = Symbol[]    # `y_types`' keys
end
path(d::UndeclaredReturnField) = d.path
message(d::UndeclaredReturnField) =
    "`$(d.path)`: $(d.stage) returns `$(d.name)`, which `y_types` does not declare — " *
    "declare it, or drop it from the return; the declared ports are $(_namelist(d.candidates))"

"§5.2, §9.3: a stage method that returned bare `(;)`, producing no ports."
Base.@kwdef struct DeadStage <: Diagnostic
    path::String
    stage::String                            # "y_state" | "y_feedthrough"
end
path(d::DeadStage) = d.path
message(d::DeadStage) =
    "$(_at_path(d.path)): `$(d.stage)` returns bare `(;)`, producing no ports — a stage " *
    "that produces nothing computes nothing any consumer can read; return the ports the " *
    "stage owns, or drop the method so the stage is absent (§5.2, §9.3)"

"""
§9.5: the return laws, probed. `shape` names what the return had to be shaped
like and `reason` which half of the law failed — the return's own type, its
field set, or one field's type. `event` is the event name on a handler's
occurrence, at the probe and at run time alike (D-249); the simulation time of
a runtime occurrence rides the `StepError` carrier, never the diagnostic.
"""
Base.@kwdef struct ConformanceFailure <: Diagnostic
    path::String
    what::String                             # the function or stage at fault
    reason::Symbol                           # :return_type | :field_set | :field_type
    shape::Symbol                            # :ports|:namedtuple|:state|:x_init|:s_init|:stores|:mode
    observed::Any = nothing
    declared::Any = nothing
    field::Union{Nothing,Symbol} = nothing   # the field or port, a bare one's letter (D-437, D-438)
    observed_fields::Vector{Symbol} = Symbol[]
    declared_fields::Vector{Symbol} = Symbol[]
    activation::Any = nothing                # the activation scalar, for the pin hint
    event::Union{Nothing,Symbol} = nothing   # the event, on a handler's occurrence
end
path(d::ConformanceFailure) = d.path

# The function at fault, with its event where it has one: `what` names the
# handler and `event` the occurrence it belongs to, and the two compose here
# rather than at each construction site.
_conformance_what(d::ConformanceFailure) =
    d.event === nothing ? d.what : "event `$(d.event)`'s $(d.what)"

_conformance_expect(shape::Symbol) =
    shape === :ports      ? "must return a NamedTuple of port values" :
    shape === :state      ? "must return a NamedTuple shaped like the state" :
    shape === :x_init     ? "must return a NamedTuple shaped like `x_init`" :
    shape === :s_init     ? "must return a NamedTuple shaped like `s_init`" :
    shape === :stores     ? "must return a NamedTuple of the stores it writes" :
    shape === :mode       ? "must be a NamedTuple" :
                        "must return a NamedTuple"
_conformance_section(shape::Symbol) = (shape === :stores || shape === :mode) ? " (§5.2)" : ""

# §9.5's didactic hint: `0` where a real was declared names the fix outright.
# Otherwise the D-263 pin hint, as `_pin` renders it everywhere else.
_pin(d::ConformanceFailure) =
    d.observed isa Type && d.declared isa Type &&
        d.observed <: Integer && d.declared <: AbstractFloat ?
    " — an integer literal where a real was declared: return `zero(…)` of a value at " *
    "the activation, not `0`" :
    d.declared isa Type && d.observed isa Type && d.activation isa Type ?
    _pin_hint(d.declared, d.observed, d.activation) : ""

function message(d::ConformanceFailure)
    d.reason === :return_type &&
        return "`$(d.path)`: $(_conformance_what(d)) $(_conformance_expect(d.shape)), got $(d.observed)" *
               _conformance_section(d.shape)
    if d.reason === :field_set
        d.shape === :mode &&
            return "`$(d.path)`: $(_conformance_what(d)) writes mode `$(d.field)`, and `m_init` declares " *
                   "$(_symtuple(d.declared_fields)) — `m` is a names-subset write (§5.2)"
        d.shape === :x_init &&
            return "`$(d.path)`: $(_conformance_what(d)) returns fields $(_symtuple(d.observed_fields)), " *
                   "state has $(_symtuple(d.declared_fields)) — derivative completeness is " *
                   "structural (§7.1)"
        return "`$(d.path)`: $(_conformance_what(d)) returns fields $(_symtuple(d.observed_fields)), " *
               "state has $(_symtuple(d.declared_fields)) — a state write-back is complete " *
               "against the field set (§9.3, §9.5)"
    end
    d.shape === :ports &&
        return "`$(d.path)`: $(_conformance_what(d)) returns `$(d.field)`::$(d.observed), " *
               "declared $(d.declared)" * _pin(d)
    d.shape === :mode &&
        return "`$(d.path)`: $(_conformance_what(d)) mode `$(d.field)` is $(d.observed), declared " *
               "$(d.declared) (§5.2)"
    d.shape === :x_init &&
        return "`$(d.path)`: derivative field `$(d.field)` is $(d.observed), state field " *
               "is $(d.declared)" * _pin(d)
    "`$(d.path)`: $(_conformance_what(d)) field `$(d.field)` is $(d.observed), state field is " *
    "$(d.declared)" * _pin(d)
end

"§9.5: a guard returning neither of the two admissible forms."
Base.@kwdef struct GuardForm <: Diagnostic
    path::String
    event::Symbol
    observed::Any
end
path(d::GuardForm) = d.path
message(d::GuardForm) =
    "`$(d.path)`: event `$(d.event)`'s guard returns $(d.observed) — a guard is " *
    "`Bool`-valued (non-localized) or returns the continuous sign value (localized) " *
    "(§2.3, §10.4)"

"§5.2, §8.2, §13.2, D-500: a bundle field a component function destructured that its bundle does not carry, classified against the legal sets, or an input face a `NoFeedthrough` mark withholds from `y_feedthrough`."
Base.@kwdef struct BundleFieldError <: Diagnostic
    path::String
    family::String                           # "y_state" | "y_feedthrough" | "x_deriv" | "s_update" | "guard" | "handler"
    tier::Symbol                             # :continuous | :discrete
    field::Symbol                            # the requested field
    legal::Vector{Symbol}                    # the bundle's own field names, the list in hand; the
                                             # faces `y_feedthrough` receives on a withheld face
    reason::Symbol                           # :undeclared | :wrong_tier | :illegal_for_family |
                                             # :no_feedthrough
end
path(d::BundleFieldError) = d.path

# The declaration that would have put the field in the bundle (§5.2's iff
# table). `y_x`/`y_s` name no declaration at all, a stage-1 port being a probe
# discovery. That arm gets its own sentence below.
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

"§5.2, §9.5: a handler key naming no store the component declares."
Base.@kwdef struct HandlerReturnKey <: Diagnostic
    path::String
    event::Symbol
    key::Symbol
    stores::Vector{Symbol} = Symbol[]        # `{x, m}` narrowed to what exists
end
path(d::HandlerReturnKey) = d.path
message(d::HandlerReturnKey) =
    "`$(d.path)`: event `$(d.event)`'s handler returns `$(d.key)` — a handler's keys name " *
    "the stores it writes, and this component's are " *
    (isempty(d.stores) ? "none" : _namelist(d.stores)) * " (§5.2)"

"§13.2, D-248: a throw out of a user-authored method the build invoked, framed with where it ran."
Base.@kwdef struct UserCodeFraming <: Diagnostic
    path::String = ""                        # empty until the component frame fills it
    fn::String                               # the method's name
    bundle::Vector{Symbol} = Symbol[]        # the bundle's field names; empty for a declaration
    inputs::String = ""                      # the synthesized inputs as a spelling; empty without `u`
    face::Union{Nothing,Symbol} = nothing    # a probe value's: the root input, once `cell_layout` fills it; a condition's: the root input
    inner::Any = nothing                     # a probe value's: the type the method was called for (§9.3); a condition's: the type converted to
    store::Union{Nothing,Symbol} = nothing   # a condition's conversion (§14.3): :x | :s | :m | :input
    field::Union{Nothing,Symbol} = nothing   # a condition's: the store's field or the authored face
    cause::Exception
end
path(d::UserCodeFraming) = d.path

# The frame first, the raw throw second: the didactic sentence says where the
# code ran, and `showerror` on the cause says what it said (§13.2).
function message(d::UserCodeFraming)
    head = d.store !== nothing ? _conversion_frame(d) :
        d.inner !== nothing ? _probe_value_frame(d) :
        isempty(d.bundle) ?
        "$(_at_path(d.path)): `$(d.fn)` threw while the build read its declarations (§13.2)" :
        "$(_at_path(d.path)): `$(d.fn)` threw during the build's probe — bundle " *
        _faceset(d.bundle) * (isempty(d.inputs) ? "" : ", inputs $(d.inputs)") * " (§13.2)"
    head * "\n  cause: " * sprint(showerror, d.cause)
end

# A probe value's frame names the call: an author's `probe_value` at its type, or
# `zero` on a number, which the framework's own method calls and which is the
# owner's code (D-501, D-507). Without a face, a component's code called the
# chain, and the component frame filled in its path.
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

# A condition's conversion names the leaf the value entered, as a condition's
# refusal does, and the type, `convert`'s owner being the code that threw. A
# missing method met on a `Dual` the type does not hold gets a clause: where the
# type holds a `Dual`, the value's is of another tag or width; where it holds
# none, the value's `Dual` has no place in it, and one its type hid was taken
# for a constant. The clause has a limit: a `Dual` of the activation's tag and
# another width throws from inside ForwardDiff's `Partials` conversion, with no
# `Dual` among the error's arguments, so the frame carries no clause there.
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

"§12.6: an advance entry called before boundary zero has completed."
Base.@kwdef struct MissingInit <: Diagnostic
    op::Symbol                               # the entry point called
    status::Symbol                           # the simulation's status
end
message(d::MissingInit) =
    "`$(d.op)` before `init!`: boundary zero has not completed and this simulation is " *
    "`$(d.status)` — `init!` is mandatory (§12.6)"

# §12.6's legality table and §11.3's sentence, as the lists a refusal carries.
# The advance entries admit `:initialized` alone; a reader admits every status
# but `:running`; a stopped-sim operation adds `:errored` to the refusals
# (D-232). `checkpoint` and `linearize`'s default form narrow further and name
# their own list at the site. Each is an immutable tuple and every site fills
# the payload through `collect`, so no two refusals share one mutable list.
const ADVANCE_LEGAL = (:initialized,)
const READER_LEGAL = (:built, :initialized, :stopped, :errored)
const STOPPED_SIM_LEGAL = (:built, :initialized, :stopped)

"§11.3, §14: a service call against a lifecycle status that does not admit it."
Base.@kwdef struct ServiceLifecycle <: Diagnostic
    op::Symbol
    status::Symbol
    legal::Vector{Symbol}                    # the statuses that admit the operation
end

# `:running` refuses two different operations, and the sentence differs: an
# advance entry is refused *because the loop is already advancing*, while every
# other refusal at this status is a stopped-sim operation meeting a running loop.
_advance_entry(op::Symbol) = op === :run! || op === :step!

# A read with a snapshot form points to the snapshot that serves a running
# simulation (D-488); `state` and `modes` have none. The four reads freeze no
# roster, so their refusal gives the loop owning the stores alone.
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
    d.legal == [:consistent] ?
    "`$(d.op)` on a model whose status is `:$(d.status)` — a model's state is read at " *
    "`:consistent`, after `init!` or a restore and before any throw (§12.6, D-319)" :
    "`$(d.op)` is legal in $(_namelist(d.legal)), and this simulation is `$(d.status)` " *
    "(§12.6, §14)"

"§13.5: an `ignore_stop_requests` path that names no stop requester."
Base.@kwdef struct StopRequestInvalid <: Diagnostic
    path::String                             # the path as given
    site::Symbol                             # :run! | :replay! | :step!, the advance (D-316)
    candidates::Vector{String}               # the roster's requester paths, in roster order
end

message(d::StopRequestInvalid) =
    "`$(d.site)`'s `ignore_stop_requests` names `$(d.path)`, which publishes no stop " *
    "request — the list takes `:all` or the component paths of requesters, and this " *
    "model's are $(_namelist(d.candidates)) (§13.5)"

# --- the grid attribution (§9.2, D-187) -----------------------------------------
# Structure substrate rather than diagnostics: the report is a function of the
# structure's anchors, filled by `structure.jl`'s `_grid_report` and derived
# where it is used, held by no artifact (D-466). They are defined here because
# `DeploymentInvalid`'s payload below names them and this file is included first.

"""
One constraint-pool entry (§9.1, §9.2): an anchor's period or its nonzero offset,
with the scope path and key of the `sample_times` entry that declared the
anchor, its leave-one-out refinement factor `Qₚ = gcd(pool ∖ p) / gcd(pool)`
and, for an offset that drives, the nearest offsets on the grid the rest of
the pool supports.
"""
struct GridEntry
    kind::Symbol                          # :period | :offset
    value::Rational{Int}
    scope::String                         # the anchor's declaring scope path
    key::Symbol                           # the anchor's declaring key
    factor::Int                           # Qₚ ≥ 1
    alternatives::Vector{Rational{Int}}   # a driving offset's nearest non-refining neighbours that fit `Int`; else empty
end

# A cofactor the trial division left whole, which may be composite (§9.2, D-459).
_unfactored(prime::Int) = prime ≥ PRIME_DIVISOR_CAP^2

# The anchor's declaring entry, as every grid consumer names it.
_anchor_label(scope::String, key::Symbol) =
    "`sample_times` at $(_at_path(scope)), key `$key`"

"""
The grid attribution (§9.2, D-187): the pool, the coarsest admissible `Δt_base`
and each prime power of its denominator traced to the entries supplying it. A
pure function of the structure's anchors, printed by `show(::Structure)` and
the refusal path's suggestion alike.
"""
struct GridReport
    pool::Vector{GridEntry}
    admissible::Union{Nothing,Rational{Int}}   # gcd(pool); nothing for an empty pool
    primes::Vector{@NamedTuple{prime::Int, power::Int, suppliers::Vector{Int}}}  # indices into pool
end

"§9.1: a deployment parameter outside its constraint, or a grid that does not close."
Base.@kwdef struct DeploymentInvalid <: Diagnostic
    parameter::Symbol
    reason::Symbol   # :range|:inexact|:not_a_quantity|:missing|:unanchored|:anchor_period|:anchor_offset
    value::Any = nothing
    related::Any = nothing                   # the value it is measured against; `Δt_frame`, on the lattices' `:range`, or the derived `Δt_base` where it is on `Δt_frame`
    paths::Vector{String} = String[]         # the unanchored components
    scope::String = ""                       # the anchor's declaring scope path, on the two anchor arms
    key::Union{Nothing,Symbol} = nothing     # the anchor's declaring key, on the two anchor arms
    grid::Union{Nothing,GridReport} = nothing   # the attribution, on the three grid refusals
end

# The parameter set is Appendix C's row: deployment parameters alone. The
# materialization's keyword and the doors' recording keywords validate under
# `ArgumentInvalid` (D-256, D-261), and their constraint text and section moved
# with them.
_deployment_constraint(parameter::Symbol) =
    parameter === :algorithm           ? "must be an algorithm — `RK4()`, `Heun()` or `BS3()`" :
    parameter === :firing_budget       ? "must be an integer ≥ 1" :
    parameter === :attempt_budget      ? "must be an integer ≥ 1" :
    parameter === :localization_tol    ? "must be a positive and finite real" :
    parameter === :localization_budget ? "must be an integer ≥ 1" :
    (parameter === :h_max || parameter === :h_min || parameter === :Δt_frame ||
     parameter === :Δt_base) ?
                                   "must be positive and finite in `Rational{Int}`" :
                                   "is outside its constraint"
_deployment_section(parameter::Symbol) =
    parameter === :algorithm           ? " (§10.2)" :
    (parameter === :h_min || parameter === :attempt_budget) ? " (§10.2)" :
    parameter === :h_max               ? " (§10.5)" :
    parameter === :firing_budget       ? " (§10.6)" :
    (parameter === :localization_tol || parameter === :localization_budget) ? " (§10.4)" :
    (parameter === :Δt_frame || parameter === :Δt_base) ? " (§9.2)" : ""

# The grid block (§9.2, D-187), appended to the first line of every consumer that
# names the grid, the three grid refusals. `show(::Structure)` sets its lines
# under `grid:` (D-466). Its rows are the admissible set with the
# coarsest value; the pool table, every entry and not only the drivers, since a
# ×1 beside a ×10 tells the reader which entry is innocent, with a driving
# offset's repair on its row's tail; and the prime attribution, one prime power
# per row naming its suppliers. The block indents two spaces, its rows four. An
# empty pool renders no block.
const _SUPERSCRIPTS = collect("⁰¹²³⁴⁵⁶⁷⁸⁹")
_superscript(power::Int) = power == 1 ? "" : join(_SUPERSCRIPTS[c - '0' + 1] for c in string(power))

# A supplier's short label: the anchor's declaring key and the entry's kind.
_grid_label(entry::GridEntry) = "$(entry.key) $(entry.kind)"

function _grid_block(grid::Union{Nothing,GridReport})
    (grid === nothing || grid.admissible === nothing) && return ""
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
    # A whole-second grid has no prime to attribute, so the section is absent.
    # A cofactor the trial division left at or above its cap's square may be
    # composite, so it prints as unfactored, never as a prime.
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

function message(d::DeploymentInvalid)
    # A floor above half the bound: `h_max` resolved in hand (D-460, D-463).
    d.reason === :range && d.related !== nothing && d.parameter === :h_min &&
        return "the step floor h_min = $(d.value) is above half the step bound h_max = " *
               "$(d.related), resolved against the frame — a step at the floor can be " *
               "up to just under 2·h_min long, past the bound (§9.2, §10.2)"
    # A `:range` with a related value is the lattices' refusal, `Δt_frame` in hand:
    # the unit's, on `Δt_base`, or the bound's, on `h_max`.
    d.reason === :range && d.related !== nothing && d.parameter === :h_max &&
        return "the step bound h_max = $(d.value) is too fine to count the steps of one " *
               "frame of Δt_frame = $(d.related) in an `Int` — coarsen `h_max` (§9.2, §10.5)"
    # Under a derived base tick the unit's refusal names the frame, the one
    # keyword that repairs it, with the derived value related (D-486).
    d.reason === :range && d.related !== nothing && d.parameter === :Δt_frame &&
        return "Δt_unit = gcd(Δt_frame, Δt_base) for Δt_frame = $(d.value) and the " *
               "Δt_base = $(d.related) the anchors derive, is too fine to index one frame, " *
               "or to count a component's period, in an `Int` — choose a `Δt_frame` that " *
               "shares a coarser divisor with it (§9.2, §10.5)"
    d.reason === :range && d.related !== nothing &&
        return "Δt_unit = gcd(Δt_frame, Δt_base) for Δt_base = $(d.value) " *
               "and Δt_frame = $(d.related), is too fine to index one frame, or to count " *
               "a component's period, in an `Int` — " *
               "coarsen `Δt_base` or `Δt_frame` (§9.2, §10.5)"
    d.reason === :inexact &&
        return "`$(d.parameter)` must be exact — an integer or a Rational " *
               "(`$(d.parameter) = 1//100`): " *
               (d.parameter in (:h_max, :h_min) ? "a span's step count is exact arithmetic" :
                                         "grid derivation is GCD arithmetic") *
               ", ill-defined over floats (§9.2, §10.5)"
    d.reason === :not_a_quantity &&
        return "`$(d.parameter)` must be an integer or a Rational, got $(d.value)"
    # A proposing method needs a floor (D-460).
    d.reason === :missing && d.parameter === :h_min &&
        return "an adaptive algorithm needs the step floor: `Simulation(…; h_min = 1//10^6)` " *
               "— a domain rate is not a framework default (§9.2, §10.2)"
    d.reason === :missing &&
        return "deployment needs the frame period: `Simulation(…; Δt_frame = 1//100)` — a " *
               "domain rate is not a framework default (§9.2)"
    d.reason === :unanchored &&
        return "deployment needs the base tick: `$(join(d.paths, "`, `"))` is/are unanchored, " *
               "with period `Dₐ·Δt_base`, and a domain rate is not a framework default. " *
               "Pass it, `Simulation(…; Δt_base = …)`, or anchor the scope that holds " *
               "them with `Absolute` (§9.2)" * _grid_block(d.grid)
    d.reason === :anchor_period &&
        return "$(_anchor_label(d.scope, d.key)): period $(d.value) is not an integer " *
               "multiple of Δt_base = $(d.related) (§9.1)" * _grid_block(d.grid)
    d.reason === :anchor_offset &&
        return "$(_anchor_label(d.scope, d.key)): offset $(d.value) does not land on the " *
               "base grid at Δt_base = $(d.related) (§9.1)" * _grid_block(d.grid)
    "`$(d.parameter)` $(_deployment_constraint(d.parameter)), got $(d.value)" *
    _deployment_section(d.parameter)
end

"§11.3: a claim naming no root input face."
Base.@kwdef struct AttachUnknownFace <: Diagnostic
    device::String                           # the device type, admission not yet reached
    binding::String                          # the binding type, as a string
    face::Symbol
    candidates::Vector{Symbol} = Symbol[]    # the root input-face list
end
message(d::AttachUnknownFace) =
    "$(d.device)'s $(d.binding) claims `$(d.face)`, which names no root input face — the " *
    "root faces are $(_faceset(d.candidates)) (§11.3)"

"§11.3: the same device instance offered to `attach!` twice."
Base.@kwdef struct AlreadyAttached <: Diagnostic
    device::String                           # the candidate's type, as a string
    incumbent::String                        # the existing roster entry's device id
    binding::String                          # the incumbent's binding type
end
message(d::AlreadyAttached) =
    "this $(d.device) instance is already rostered as $(d.incumbent) under $(d.binding) — " *
    "rebinding is spelled `detach!` then `attach!` (§11.3)"

"§11.3: one root input face claimed by two devices."
Base.@kwdef struct ClaimConflict <: Diagnostic
    face::Symbol
    device::String
    incumbent::String
end
message(d::ClaimConflict) =
    "`$(d.face)` is claimed by both $(d.device) and $(d.incumbent) — one writer per root " *
    "input at any time (§11.3)"

"§11.3, §11.6: a greedy binding whose computed complement was empty — every face already claimed."
Base.@kwdef struct EmptyGreedyClaim <: Diagnostic
    device::String
    binding::String
end
severity(::EmptyGreedyClaim) = :warning  # COV_EXCL_LINE
message(d::EmptyGreedyClaim) =
    "$(d.device) under $(d.binding) staked the empty remainder — every root input face is " *
    "already claimed (§11.6)"

# --- the runtime channel's kinds (§11.8, §13.2, Appendix C) --------------------
# The members of dataplane.jl's `KINDS` beside `EmptyGreedyClaim` above: what a
# diagnostic cell holds and `report_cell!` admits.

# Design: §10.4, §10.6, §10.7, §11.3, §11.4, §11.6, §11.8, §12.4, §13.2,
# Appendix B, Appendix C, D-203, D-250, D-317.
# The closed kind set for the runtime warning stream (§13.2, Appendix C): each
# kind is a Julia type, its identity, and its payload is plain data — paths and
# names as strings and symbols, never component instances; the declared/observed
# *port* types are the payload exception, and they are small. `EmptyGreedyClaim`,
# declared just above, is raised by `attach!` into the roster entry's own cell
# (§11.3, D-250); the set's one home, `KINDS`, is dataplane.jl's. Writer
# attribution is never a payload field: the channel is per-writer, so the cell
# supplies it (§11.8, §12.4: no call passes a device id). `DeviceJoinTimeout`'s
# `who` is not that attribution — it is the payload's subject per Appendix C,
# the abandoned device; the *writer* is the loop, whose own cell carries it
# (§12.4, D-203).
#
# `MalformedDatum` is the author's kind (§11.6). The rest are the framework's:
# the three staging kinds (§11.4 — the write-surface and entry violations, every
# check at staging), the two budget degradations (§10.4, §10.6, on the model's
# frame cell, which the loop's account folds, D-317), the pacer's forgiveness
# (§10.7, on the loop's own cell), and the device crash (§12.4, from the wrapper
# on the device's task, or from the calling task at the init bracket).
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
reporting device's [`WriterStatus`](@ref) from the next
[frame top](@ref g-frame), or in the
[termination record](@ref g-termination-record)'s residue past the last one.
"""
struct MalformedDatum <: Diagnostic
    cause::Any
end

"§11.4's out-of-schema entry: no position in the writer's compiled surface."
struct OutOfClaimEntry <: Diagnostic
    face::Symbol
    value::Any                      # the discarded value
    surface::Vector{Symbol}         # the writer's claim set, the list-in-hand
    incumbent::Union{Nothing,String} # who claims the face, when someone does
end

"§11.3's harness write to a claimed face, naming the incumbent; `site` is `:staging` or `:renormalization`."
struct ClaimedFaceEntry <: Diagnostic
    face::Symbol
    incumbent::String
    value::Any
    site::Symbol
end

"§11.4's unconvertible value in a device's write, rejected at staging; the harness writer refuses one as `ArgumentInvalid`."
struct EntryTypeMismatch <: Diagnostic
    face::Symbol
    value::Any
    declared::Any                   # the root input's declared type
end

"§10.4's localization-budget exhaustion: further crossings this frame fire at boundary resolution."
struct ChatteringBudget <: Diagnostic
    path::String
    event::Symbol
    t::Float64
    budget::Int
    count::Int
end

"§10.6's firing-budget exhaustion: the event's further edges at this boundary are lost."
struct FiringBudget <: Diagnostic
    path::String
    event::Symbol
    t::Float64
    budget::Int
    count::Int
end

"""
§10.2's floor (D-460): a step an adaptive method took at the floor `h_min`,
accepted although its error test failed (`reason` `:rejected`), or reached once
the step spent its attempt budget (`:budget`). `t` is the step's start, `h` the
floor attempt's length, and `attempts` the attempts the step had made.
Reported into the model's own cell, at most once per frame.
"""
struct StepFloor <: Diagnostic
    t::Float64
    h::Float64
    h_min::Float64
    attempts::Int
    reason::Symbol      # :rejected | :budget
end

"§10.7's forgiveness: debt past `5·h/p` cleared by a re-anchor, on the loop's own cell."
struct DebtReanchor <: Diagnostic
    forgiven::Float64   # seconds of debt cleared
    t::Float64          # the new anchor's boundary time
    τ::Float64          # the new anchor's wall clock
end

"""
§13.5's unbounded run: `run!` with `t_end = Inf` and no honoured stop request,
the interactive shape whose escape is the operator interrupt (§12.4). The model
has no requester, and `ignored` is empty, or the advance ignores them all, and
`ignored` names them. It is raised once per `run!`, into the loop's own cell,
and the ring is the rate limit (D-255, D-316).
"""
struct UnboundedRun <: Diagnostic
    t_end::Float64              # Inf
    ignored::Vector{String}     # the ignored requester paths; empty with no requester
end

"""
§12.2's thread-budget tightness: fewer threads than the roster plus one,
the loop's own task. Raised once per run into the loop's cell, at `run!`
or `replay!`, against the frozen roster. A warning and a sizing rule,
never a hard error (D-027).
"""
struct ThreadBudget <: Diagnostic
    threads::Int        # `Threads.nthreads()` at the run's top
    device_tasks::Int   # the frozen roster's size, one task each
end

"§12.4's device failure — the wrapper's catch, or the init bracket's; `abort` is the attachment's `should_abort`."
struct DeviceCrash <: Diagnostic
    cause::Any
    abort::Bool
end

"""
§12.4(5)'s join-timeout abandonment, written to the loop's own cell at the
tail and collected by the run's-end sweep into the termination record
(D-203). `who` names the abandoned device — Appendix C's payload, beside the
cap and the final snapshot's boundary time and index at shutdown.
"""
struct DeviceJoinTimeout <: Diagnostic
    who::String
    timeout::Float64
    t::Float64
    boundary::Int
end

"""
§12.7's live staging met by a replay: the trace feeds the drain, so a batch
found in a cell is taken and dropped rather than applied. The attribution is
the cell's, as everywhere in this channel — the emitting site knows whose cell
it writes — and the payload is what the drop cost: the faces the batch touched,
and the frame it was staged for. A frame top's take names its own frame; the
take at a replaying advance's halt names the frame after the halt (D-451).
Rate-limited by construction: the drain takes each cell once per frame, the
halt once more per advance, and coalescing makes a batch at most one per writer
per take, which keeps §11.8's per-source limit.
"""
struct ReplayDiscardedStaging <: Diagnostic
    faces::Vector{Symbol}
    frame::Int
end

# The channel *is* the warning stream (§13.2, D-214), so every member is a
# warning by construction. `message(d)` renders what the emitting site
# interpolates today; the sites still print the value itself (§11.8), so
# nothing here changes what the stream shows.
severity(::MalformedDatum) = :warning  # COV_EXCL_LINE
severity(::OutOfClaimEntry) = :warning  # COV_EXCL_LINE
severity(::ClaimedFaceEntry) = :warning  # COV_EXCL_LINE
severity(::EntryTypeMismatch) = :warning  # COV_EXCL_LINE
severity(::ChatteringBudget) = :warning  # COV_EXCL_LINE
severity(::FiringBudget) = :warning  # COV_EXCL_LINE
severity(::StepFloor) = :warning  # COV_EXCL_LINE
severity(::DebtReanchor) = :warning  # COV_EXCL_LINE
severity(::UnboundedRun) = :warning  # COV_EXCL_LINE
severity(::ThreadBudget) = :warning  # COV_EXCL_LINE
severity(::DeviceCrash) = :warning  # COV_EXCL_LINE
severity(::DeviceJoinTimeout) = :warning  # COV_EXCL_LINE
severity(::ReplayDiscardedStaging) = :warning  # COV_EXCL_LINE

path(d::ChatteringBudget) = d.path
path(d::FiringBudget) = d.path

message(d::MalformedDatum) =
    "a datum could not be mapped: $(d.cause) (§11.6)"
message(d::OutOfClaimEntry) =
    "`$(d.face)` has no position in the writer's compiled surface " *
    "$(_faceset(d.surface)) — $(repr(d.value)) discarded" *
    (d.incumbent === nothing ? "" : "; the face is claimed by $(d.incumbent)") * " (§11.4)"
message(d::ClaimedFaceEntry) =
    "`$(d.face)` is claimed by $(d.incumbent) — the harness write $(repr(d.value)) is " *
    "discarded at $(d.site) (§11.3, §11.4)"
message(d::EntryTypeMismatch) =
    "`$(d.face)` is declared $(d.declared), and $(repr(d.value)) does not convert — the " *
    "entry is discarded at staging (§11.4)"
message(d::ChatteringBudget) =
    "`$(d.path)`.$(d.event) exhausted its localization budget $(d.budget) at t = $(d.t) " *
    "after $(d.count) localizations — further crossings this frame fire at boundary " *
    "resolution (§10.4)"
message(d::FiringBudget) =
    "`$(d.path)`.$(d.event) exhausted its firing budget $(d.budget) at t = $(d.t) after " *
    "$(d.count) firings — its further edges at this boundary are lost (§10.6)"
message(d::StepFloor) =
    d.reason === :rejected ?
    "the step from t = $(d.t) was accepted at the floor, $(d.h) s against h_min = " *
    "$(d.h_min) s, though its error test failed in attempt $(d.attempts) — its error is " *
    "not controlled, and the frame's further floor steps are not reported (§10.2)" :
    "the step from t = $(d.t) spent its attempt budget of $(d.attempts), and its next " *
    "attempt is at the floor, $(d.h) s against h_min = $(d.h_min) s — the frame's further " *
    "floor steps are not reported (§10.2)"
message(d::DebtReanchor) =
    "the pacer forgave $(d.forgiven) s of debt past five frames' budget and re-anchored at " *
    "t = $(d.t) (τ = $(d.τ)) rather than catch up in a burst (§10.7)"
message(d::UnboundedRun) =
    "this `run!` declared `t_end = $(d.t_end)` and " *
    (isempty(d.ignored) ? "the model publishes no stop request" :
     "ignores every stop request the model publishes, $(_faceset(d.ignored))") *
    " — nothing in the model or the clock can end it, so it runs until a " *
    "control-plane stop: `stop!(sim)`, a device's stop button, or the operator " *
    "interrupt, which is the sanctioned escape from this configuration. Give " *
    "`run!` a finite `t_end`, or " *
    (isempty(d.ignored) ? "the model a `StopFlag` port, such as a `StopRequest`," :
     "honour a request by leaving its path out of `ignore_stop_requests`,") *
    " to bound it (§13.5, §12.4)"
message(d::ThreadBudget) =
    "the run occupies $(d.device_tasks + 1) tasks, the loop and one per rostered device, " *
    "on $(d.threads) thread$(d.threads == 1 ? "" : "s"), so co-resident tasks share a " *
    "thread and inputs lag — start Julia with `julia -t $(d.device_tasks + 1)` or more (§12.2)"
message(d::DeviceCrash) =
    "the device task failed with $(d.cause)" *
    (d.abort ? " and `should_abort` was set" : ", and the simulation continues without it") *
    " (§12.4)"
message(d::DeviceJoinTimeout) =
    "$(d.who) did not join within $(d.timeout)s at t = $(d.t) (boundary $(d.boundary)) — " *
    "abandoned by name rather than hanging the shutdown tail (§12.4)"
message(d::ReplayDiscardedStaging) =
    "$(_faceset(d.faces)) was staged for frame $(d.frame) and discarded — the trace feeds " *
    "the drain under replay, and mixing live writes into one would destroy the property " *
    "replay exists to provide; a session that wants live input is a continuation, `run!` " *
    "after `replay!` (§12.7)"


"§11.6: a binding whose traits and whose methods disagree, in either direction."
Base.@kwdef struct BindingContractMismatch <: Diagnostic
    binding::String                          # the binding type, by name (§13.2)
    reason::Symbol   # :claims_missing|:reads_missing|:greedy_without_input|:neither_side|
                     # :greedy_with_claims|:claims_without_input|:reads_without_output|
                     # :reads_not_namedtuple|:reads_not_selectors
    observed::Any = nothing                  # what `reads` returned, where that is the fact
end
function message(d::BindingContractMismatch)
    d.reason === :claims_missing &&
        return "$(d.binding) declares `is_input` and defines no `claims` enumeration — " *
               "the enumeration is the interface (§11.6)"
    d.reason === :reads_missing &&
        return "$(d.binding) declares `is_output` and defines no `reads` enumeration — " *
               "the enumeration is the interface (§11.6)"
    d.reason === :greedy_without_input &&
        return "$(d.binding) declares `is_greedy` without `is_input` — greediness is a " *
               "claim source within the input side, and a source without its side is " *
               "meaningless (§11.6)"
    d.reason === :neither_side &&
        return "$(d.binding) declares neither `is_input` nor `is_output` — a binding that " *
               "touches nothing is a configuration mistake, not a degenerate (§11.6)"
    d.reason === :greedy_with_claims &&
        return "$(d.binding) declares `is_greedy` and defines its own `claims` — the two " *
               "claim sources are alternatives, not layers (§11.6)"
    d.reason === :claims_without_input &&
        return "$(d.binding) defines `claims` while `is_input` reads false — a method " *
               "written and never reached is exactly the drift this check catches (§11.6)"
    d.reason === :reads_without_output &&
        return "$(d.binding) defines `reads` while `is_output` reads false — a method " *
               "written and never reached is exactly the drift this check catches (§11.6)"
    d.reason === :reads_not_namedtuple &&
        return "$(d.binding)'s `reads` must return a NamedTuple of labeled selectors — " *
               "(; label = get_output(...), ...) — got $(d.observed) (§11.6, §14.4)"
    "$(d.binding)'s `reads` entries must be read selectors — get_output, get_input_face or " *
    "get_output_face (§14.4) — got $(d.observed)"
end

"§11.6: the device twin of `BindingContractMismatch` — no `loop` method, `gather` against a binding with no output side, or a write through a detached handle (D-244)."
Base.@kwdef struct DeviceContractMismatch <: Diagnostic
    device::String                           # the device type, or the roster id where that is what the site holds
    reason::Symbol                           # :no_loop | :no_output_side | :detached
end
function message(d::DeviceContractMismatch)
    d.reason === :no_loop &&
        return "$(d.device) defines no `loop` method — the task body is the authoring " *
               "contract's one mandatory function (§11.6)"
    d.reason === :detached &&
        return "$(d.device) was detached — its handle's `stage!` and `report!` have no " *
               "roster entry to reach, and rebinding is spelled `attach!` (§11.6, D-244)"
    "$(d.device)'s binding declares no output side — `gather` serves the compiled " *
    "`reads` enumeration (§11.6)"
end

"§14.4: a read selector that does not resolve against this build (D-406), or a value read that does not (D-488)."
Base.@kwdef struct ReadResolution <: Diagnostic
    # The payload Appendix C names for the kind.
    label::Union{Nothing,Symbol} = nothing   # the read's label in the set; `nothing` for a lone read (D-488)
    selector::String                         # the selector as authored, or the value read's call
    mount::String = ""                       # the joined mount path it was authored at (D-277)
    reason::Symbol   # :assembly_path|:undeclared|:discrete_deriv|:input_port_not_output|
                     # :unknown_root_input|:no_input_face|:internally_wired|
                     # :input_face_not_output|:unknown_output_face|
                     # the source rule's (§14.4): :store_selector|:deriv_at_rest|
                     # the leaf address's (§14.4, D-276): :leaf_syntax|:no_such_field|
                     # :opaque_leaf|:not_indexable|:index_arity|:index_bounds|
                     # a headless address against a declaration not bare (D-437, D-438): :port_shape|:store_shape
                     # A missing input face is :unknown_root_input at the root
                     # and :no_input_face at a mount. :input_face_not_output
                     # serves both levels.
    # Both describe the read as authored, at a mount too. `path` is the mount
    # path joined to the selector's own path, the mount itself for a face
    # selector. `field` is a face selector's face and a path selector's
    # head.
    path::String = ""
    field::Union{Nothing,Symbol} = nothing
    leaf::String = ""                        # the leaf address as authored
    step::String = ""                        # the step at fault, as spelled
    declares::Union{Nothing,Symbol} = nothing  # :state_field | :mode_field | :output_port | :signal | :input_face | :assembly_face
    declared::Any = nothing
    candidates::Vector{Symbol} = Symbol[]
    producer::Union{Nothing,Tuple{String,Symbol}} = nothing  # :internally_wired, :input_port_not_output — what feeds the input
end
path(d::ReadResolution) = d.path

# The value read `signal`, told by the call as `signal_addr` spells it (D-488).
_signal_call(d::ReadResolution) = startswith(d.selector, "signal(")

_declares_noun(declares) = declares === :output_port ? "output port" :
                           declares === :mode_field ? "mode" : "state field"

# What feeds an input, a producer's port or a root input (D-488), and the reads
# that reach it.
_feeder(producer) = isempty(first(producer)) ? "the root input `$(last(producer))`" :
                                               _at_port(producer...)
_feeder_reads((path, name)) = isempty(path) ?
    "`get_input_face($(repr(name)))` or `signal(source, \"\", $(repr(name)))`" :
    "`get_output(\"$path\", $(repr(name)))` or `signal(source, \"$path\", $(repr(name)))`"

function message(d::ReadResolution)
    # A mode reaches the log only through an output port that returns it (D-490).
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
                           "integrator stage left, or zeros after `init!`; `trim!` and " *
                           "`linearize` evaluate the model before they read one", "§14.4, D-488")
    # At a primitive root the input port is itself a root input, which is a signal.
    d.reason === :input_port_not_output && isempty(d.path) &&
        return _read_message(d, "`$(d.field)` is a root input of $(_at_path(d.path)), which " *
                           "`get_output` does not read — read it with " *
                           "`get_input_face($(repr(d.field)))` or " *
                           "`signal(source, \"\", $(repr(d.field)))`", "§14.4, D-488")
    d.reason === :input_port_not_output &&
        return _read_message(d, "`$(d.field)` is an *input* of $(_at_path(d.path)), fed by " *
                           "$(_feeder(d.producer)) — an input holds no signal of its own, so read " *
                           "the one it carries there, with $(_feeder_reads(d.producer))", "§14.4, D-488")
    d.reason === :undeclared && d.declares === :signal &&
        return _read_message(d, "the signal table holds no signal `$(d.field)` at " *
                           "$(_at_path(d.path)) — the signals there are " *
                           "$(_namelist(d.candidates))", "§14.4, D-488")
    d.reason === :assembly_path &&
        return _read_message(d, "$(_at_path(d.path)) is an assembly — a path selector addresses " *
                           "a component's own declarations, and a level's exported face is " *
                           "read with `get_output_face`")
    d.reason in LEAF_REASONS && return _read_message(d, _leaf_clause(d), "§14.4, D-276")
    d.reason === :discrete_deriv &&
        return _read_message(d, "$(_at_path(d.path)) is a discrete component — a discrete `s` " *
                           "has no derivative, and `ẋ` exists on the continuous tier alone",
                           "§7.1, §14.4, D-195")
    # A headless address, its head left to a bare declaration's letter, against a
    # declaration that is not bare (D-437, D-438).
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
    # `signal` with the name left out speaks of a name, at a primitive and at an
    # assembly alike, the side read off `declares` (D-437, D-488).
    d.reason === :port_shape && _signal_call(d) &&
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
    d.reason === :port_shape && d.declares === :assembly_face &&
        return _read_message(d, "the address names no face, which only a primitive's bare " *
                           "contract leaves out, and $(_at_path(d.path)) is an assembly, whose " *
                           "faces are named — they are $(_namelist(d.candidates)); name the " *
                           "face at the head of the address", "§14.9, D-437")
    d.reason === :port_shape && isempty(d.candidates) &&
        return _read_message(d, "the address names no " *
                           (d.declares === :input_face ? "input face" : "output port") *
                           ", and $(_at_path(d.path)) declares no " *
                           (d.declares === :input_face ? "input face" : "output port"),
                           "§14.4, D-437")
    d.reason === :port_shape &&
        return _read_message(d, "the address names no " *
                           (d.declares === :input_face ? "input face" : "output port") *
                           ", which only a bare contract leaves out, and " *
                           "$(_at_path(d.path))'s are named, $(_namelist(d.candidates)); name " *
                           "the " * (d.declares === :input_face ? "face" : "port") *
                           " at the head of the address", "§14.4, D-437")
    d.reason === :undeclared &&
        return _read_message(d, "$(_at_path(d.path)) declares no $(_declares_noun(d.declares)) " *
                           "`$(d.field)` — its $(_declares_noun(d.declares)) names are " *
                           "$(_namelist(d.candidates))")
    d.reason === :unknown_root_input &&
        return _read_message(d, "`$(d.field)` is no root input face — the root's inputs are " *
                           "$(_namelist(d.candidates))")
    d.reason === :no_input_face &&
        return _read_message(d, "`$(d.field)` is no input face of $(_at_path(d.mount)) — its " *
                           "input faces are $(_namelist(d.candidates))", "§14.9, D-277")
    d.reason === :internally_wired &&
        return _read_message(d, "`$(d.field)` " *
                           "is fed by $(_at_port(d.producer...)), " *
                           "so no root input holds it — a mounted " *
                           "problem or tap set reads and writes its level's faces through the export " *
                           "chain, and a face the world computes is not free", "§14.9")
    d.reason === :input_face_not_output &&
        return _read_message(d, "`$(d.field)` is an *input* face of $(_at_path(d.mount)) — " *
                           "`get_output_face` reads the output faces a level exports, and an input " *
                           "face is read back with `get_input_face`")
    isempty(d.mount) ||
        return _read_message(d, "`$(d.field)` is no output face of `$(d.mount)` — its " *
                           "output faces are $(_namelist(d.candidates))", "§14.4, D-277")
    _read_message(d, "`$(d.field)` is no root-exported output face — the root exports " *
                "$(_namelist(d.candidates))")
end

"§14.2, §14.3: a condition leaf that does not resolve against this build."
Base.@kwdef struct ConditionResolution <: Diagnostic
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
    role::Union{Nothing,Symbol} = nothing    # :output_port | :input_face | :workspace | :assembly_face
    producer::Union{Nothing,Tuple{String,Symbol}} = nothing
    activation::Any = nothing                # set when this is the seeded activation's refusal
end
path(d::ConditionResolution) = d.path

_cleaf(d) = d.face !== nothing ? "root input `$(d.face)`" :
            d.field === nothing ? "the bare `$(d.store === :input ? :u : d.store)` payload at " *
                                  _at_path(d.path) :
            d.store === :input ? "input face `$(d.field)` of $(_at_path(d.path))" :
                                 "`$(_named(d.store, d.field))` at $(_at_path(d.path))"
_ctail(d) = " (§14.3) [$(d.origin)]"
_role_word(role) = role === :output_port ? "an output port" :
                role === :input_face  ? "an input face" : "a workspace entry"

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

"§14.2: one leaf written by two fragments of a `combine` — collision-intolerant by design."
Base.@kwdef struct DuplicateConditionLeaf <: Diagnostic
    path::String = ""
    store::Symbol = :input
    field::Symbol
    face::Union{Nothing,Symbol} = nothing
    origins::Vector{String} = String[]       # both chains
end
path(d::DuplicateConditionLeaf) = d.path
_origin(d, ordinal) = ordinal ≤ length(d.origins) ?
                         d.origins[ordinal] : "an undetermined declaration"
message(d::DuplicateConditionLeaf) =
    "$(_cleaf(d)) is written twice — by $(_origin(d, 1)), and by " *
    "$(_origin(d, 2)). `combine` " *
    "is collision-intolerant by design — use `override(base, patch)` to layer (§14.2, §14.6)"

"§14.2, D-278: a value handed to a condition combinator that is not a condition node, or an empty `at` prefix."
Base.@kwdef struct ConditionNodeMisuse <: Diagnostic
    observed::Any                            # the offending argument's type
    reason::Symbol = :not_a_node             # :not_a_node | :set_payload | :empty_prefix
    payload::Union{Nothing,Symbol} = nothing # which `set` payload, for :set_payload
    in_hand::Vector{Symbol} = Symbol[]       # the node kinds in hand
end
message(d::ConditionNodeMisuse) =
    d.reason === :empty_prefix ?
    "`at` was given an empty prefix, which names no child — a node meant for the level " *
    "where it is authored stays unwrapped (§14.2)" :
    d.reason === :set_payload ?
    "`set`'s `$(d.payload)` payload is `nothing`, which sets nothing — omit the keyword, " *
    "or give the value it sets (§14.2)" :
    "$(d.observed) is not a condition node" *
    (isempty(d.in_hand) ? "" :
     ", and the node kind(s) in hand are $(_plainlist(d.in_hand))") *
    " — wrap the NamedTuple in `set(…)`, or in `at(prefix, set(…))`, and " *
    "combine nodes with nodes (§14.2)"

"§14.6: an application whose condition leaves a root input with no value — nothing is written."
Base.@kwdef struct UninitializedInputs <: Diagnostic
    op::Symbol
    faces::Vector{Symbol}                    # every uncovered root face, in declaration order
end
message(d::UninitializedInputs) =
    "the condition given to `$(d.op)` covers no value for root input(s) " *
    "$(_namelist(d.faces)) — root inputs are the one initialized datum with no declared " *
    "default (§11.3), so an application establishing a complete world authors every one of " *
    "them; nothing was written (§14.6, D-068)"

"§14.10: a tap the tap set itself refuses, beside the reads' `ReadResolution` values."
Base.@kwdef struct TapResolution <: Diagnostic
    # The payload Appendix C names for the kind.
    label::Symbol                            # the read's label in the set
    selector::String                         # the selector as authored
    mount::String = ""                       # the joined mount path it was authored at (D-277)
    reason::Symbol   # the tap set's (§14.10): :tap_kind|:discrete_state|:vector_tap|:unseedable|
                     # :duplicate_site
    tap::Union{Nothing,Symbol} = nothing     # :x | :u | :y
    # Both describe the read as authored, at a mount too. `path` is the mount
    # path joined to the selector's own path, the mount itself for a face
    # selector. `field` is a face selector's face and a path selector's
    # head; the pinning meet's `:unseedable`, and one for a leaf that does not
    # follow the scalar, name the root input instead.
    path::String = ""
    field::Union{Nothing,Symbol} = nothing
    leaf::String = ""                        # the leaf address as authored
    step::String = ""                        # the steps at fault, as spelled
    declared::Any = nothing
    list::Union{Nothing,Symbol} = nothing          # :tap_kind — the list the selector sat in
    pinning::Vector{Tuple{String,Symbol,Any}} = Tuple{String,Symbol,Any}[]  # :unseedable — (consumer path, its tier, its declared entry)
    duplicate_of::Union{Nothing,Symbol} = nothing  # :duplicate_site — the earlier tap's label
end
path(d::TapResolution) = d.path

# What each tap list admits (§14.10, D-272).
_tap_list_kinds(list) = list === :x ? "`get_state` alone" :
                        list === :u ? "`get_input_face` alone" : "`get_output` and `get_output_face`"

# The message both read kinds share. A mounted read names its mount after the
# selector as authored (D-277). A `TapResolution` carries the tap set, which of
# `x`/`u`/`y` the read addresses, and the prefix shows it (§14.10); a
# `ReadResolution` has none. The citation is the clause's own, one group per message.
_read_message(d, what, citation = "§14.4") =
    "the read " * (d.label === nothing ? "" : "labeled `$(d.label)` ") * "is $(d.selector)" *
    (isempty(d.mount) ? "" : ", mounted at `$(d.mount)`") *
    (d isa TapResolution && d.tap !== nothing ? " (tap `$(d.tap)`)" : "") *
    ", and $what ($citation)"

const LEAF_REASONS = (:leaf_syntax, :no_such_field, :opaque_leaf, :not_indexable,
                      :index_arity, :index_bounds)

# The six leaf-address refusals, one clause each naming the step at fault
# (§14.4, D-276, D-510), for `ReadResolution`; the caller adds its prefix and the
# citation.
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
    d.reason === :opaque_leaf &&
        return "`$(d.step)` steps into `$(d.declared)`, an opaque leaf the walk stops at " *
               "— it is read whole"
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
    _read_message(d, "it resolves to the site the tap labeled `$(d.duplicate_of)` " *
                "already seeds — one site is one column, and a second seed there " *
                "would overwrite the first", "§14.10, D-272")
end

# `:vector_tap`'s remedy. A leaf that holds no `Real` a step reaches, an opaque
# leaf or an enum, has no tap; an `SArray` of `Real`s splits by index steps; any
# other leaf is read or seeded down to a scalar field.
_vector_tap_remedy(d::TapResolution) =
    !any(leaf_type -> leaf_type <: Real, leaf_types(d.declared)) ?
        ", and no step reaches a `Real` inside it, so it has no tap" :
    d.declared <: SArray && eltype(d.declared) <: Real ?
        ", so write one tap per component, each with an index step" :
        ", so step to a scalar field with `.name` and index steps, one tap per scalar"

# `:unseedable`'s clause and citation. A leaf of another real type is its type in
# hand. A leaf that does not follow the scalar names the part that keeps its
# type: the type that fixes it beside the steps from that type to it, or no step
# and the root input's type. A pinning consumer on the continuous tier pins by its
# declared entry, which the author can promote (D-168, D-263); one on the
# discrete tier pins by tier, with nothing to promote (§8.2, D-272, D-510).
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

"§14.7, §14.8: a `TrimProblem` field that does not meet the problem's closed shape."
Base.@kwdef struct TrimProblemInvalid <: Diagnostic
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
        "a tolerance is a `Float64` in its residual's own physical units" :
    field === :check_tolerances ?
        "a check tolerance is a `Float64` in its check's own physical units" :
        "decisions and bounds are `Float64`"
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

"§14.8, D-262: boundary zero fired events at the commit, moving the committed stores off the solved point."
Base.@kwdef struct TrimCommitEvents <: Diagnostic
    events::Vector{Tuple{String,Symbol}}     # component path and event name
end
severity(::TrimCommitEvents) = :warning  # COV_EXCL_LINE
message(d::TrimCommitEvents) =
    "boundary zero fired " *
    join(("`$p`.$n" for (p, n) in d.events), ", ") * " at the commit — a handler that " *
    "fires there moves the committed stores off the solved point, and the committed-state " *
    "residuals are where they actually sit (§14.5, §14.8)"

"§14.8, D-262: a converged solve whose committed-state residuals leave the box."
Base.@kwdef struct TrimCommitResiduals <: Diagnostic
    residuals::Vector{Tuple{Symbol,Float64,Float64}}   # name, committed value, tolerance
end
severity(::TrimCommitResiduals) = :warning  # COV_EXCL_LINE
message(d::TrimCommitResiduals) =
    "this solve converged, and the residuals re-gathered after the commit leave the box: " *
    join(("`$k` = $v against $tolerance" for (k, v, tolerance) in d.residuals), ", ") *
    " — the mover is " *
    "boundary zero's `x_projection` or a commit-fired handler, and the verdict is not " *
    "re-litigated: it gated the commit, at the solved point (§14.5, §14.8)"

"§14.8: a converged solve whose committed-state checks leave their tolerances."
Base.@kwdef struct TrimCommitChecks <: Diagnostic
    checks::Vector{Tuple{Symbol,Float64,Float64}}   # name, committed value, tolerance
end
severity(::TrimCommitChecks) = :warning  # COV_EXCL_LINE
message(d::TrimCommitChecks) =
    "this solve converged to a real equilibrium, and the checks read back after the " *
    "commit leave their tolerances: " *
    join(("`$k` = $v against $tolerance" for (k, v, tolerance) in d.checks), ", ") *
    " — the equilibrium is not the point the problem asked for, which is what a " *
    "params-vs-world mismatch produces under elimination (§14.7, D-262)"

"§14.4: a condition tree whose shape differs from the one its plan was compiled from."
Base.@kwdef struct ConditionShapeDrift <: Diagnostic
    reason::Symbol                           # :tree_type | :prefix
    compiled::Any = nothing                  # the compiled tree type, or the compiled prefix
    observed::Any = nothing
    position::Union{Nothing,Tuple} = nothing # the node position, for :prefix
end

_drift_position(node_position::Tuple) =
    "(" * join(_step_string(step) for step in node_position) * ")"

message(d::ConditionShapeDrift) =
    d.reason === :prefix ?
    "the `at` prefix at tree position $(_drift_position(d.position)) was " *
    "$(repr(d.compiled)) when this plan was compiled and is $(repr(d.observed)) now — " *
    "prefixes are runtime `String` fields the tree type cannot carry, so the specialized " *
    "`apply!` closes the shape with a `===` sweep over them, and a condition function has " *
    "to return one shape for every decision it is evaluated at (§14.4, §9.5, D-066)" :
    "this plan was compiled from a condition tree of type\n    $(d.compiled)\nand the tree " *
    "handed to `apply!` is\n    $(d.observed)\nThe specialized `apply!` proves the shape " *
    "by dispatch, so a condition function has to return one shape for every decision it is " *
    "evaluated at — a branch that authors a different field set, a different nesting or a " *
    "different leaf type is a different shape, and needs its own plan (§14.4, §9.5, D-066)"

"§8.7, §10.5, §11.4, §11.6, §12.4, §12.6, §14.7, D-215: an argument outside its constraint — `DeploymentInvalid`'s twin off the deployment surface."
Base.@kwdef struct ArgumentInvalid <: Diagnostic
    call::Symbol                             # :Model|:Simulation|:init!|:overlay!|:frame!|:apply!|:restore!|:run!|:step!|:stage!|:replay!|:live!|:pace!|:margin!|:trim!|:linearize|:trace|:TableBinding|:Absolute|:Relative|:BS3
    reason::Symbol
    argument::Union{Nothing,Symbol} = nothing
    value::Any = nothing
    entry::Union{Nothing,Symbol} = nothing   # the `TableBinding` entry at fault
    vocabulary::Vector{Symbol} = Symbol[]    # the legal entry keys
    related::Any = nothing                   # the bound a `:range` value passes: `frame!`'s last frame; `stage!`'s declared type
end

function message(d::ArgumentInvalid)
    d.reason === :inexact &&
        return d.argument === :Δt ?
               "a period is an exact Rational in seconds — write `Absolute(1//50)` for 50 Hz, " *
               "not $(repr(d.value)): grid derivation is GCD arithmetic (§8.7)" :
               "an offset is an exact Rational in seconds — write `Absolute(1//50, 1//500)`, " *
               "not $(repr(d.value)): grid derivation is GCD arithmetic (§8.7)"
    # `Relative`'s two refusals: a fraction, which teaches `Absolute`, and a
    # count past `Int` (D-459).
    d.reason === :not_a_count &&
        return "`Relative` counts ticks of the enclosing scope, so `Dₛ` and `Φₛ` are integers — " *
               "got $(repr(d.value)). A child that ticks faster than its scope, or at a " *
               "period in seconds, takes `Absolute`, as in `Absolute(1//100)` (§8.7)"
    d.reason === :range && d.call === :Relative &&
        return "`Relative` holds its counts in `Int`, and $(repr(d.value)) is past it (§8.7)"
    # A declaration door's value that `Rational{Int}` cannot hold finitely (D-459).
    d.reason === :range && d.call === :Absolute &&
        return "`Absolute` holds an exact `Rational{Int}`, and $(repr(d.value)) " *
               "is past `Int` or not finite (§8.7)"
    # The harness writer's two refusals, the checks of a condition's `u` entry
    # (§11.4, §14.3, D-492).
    d.reason === :unknown_root_input &&
        return "`stage!` writes root inputs, and `$(d.argument)` is no root input face — the " *
               "root's inputs are $(_namelist(d.vocabulary)); nothing of the call is staged (§11.4)"
    d.reason === :unconvertible &&
        return "`stage!` writes root input `$(d.argument)`, which takes $(d.related), and the " *
               "value is $(repr(d.value))::$(typeof(d.value)), which does not convert — nothing " *
               "of the call is staged (§11.4)"
    d.reason === :both_given &&
        return d.call === :replay! ?
               "replay! takes `to_boundary` or `to_time`, not both — the boundary index and " *
               "the time are two spellings of one halt (§12.7, D-219)" :
               "step! takes `frames` or `t_plus`, not both — the count and the duration are " *
               "two spellings of one advance (§12.6)"
    d.reason === :not_replaying &&
        return "live! on a simulation whose input mode is already `:live` — there is no " *
               "recording to drop, and a silent no-op would let a caller believe one was " *
               "attached (§12.7, D-219)"
    # A service on a `Model` at another scalar (D-319).
    d.reason === :non_nominal &&
        return "`$(d.call)` needs a nominal `Model{Float64}` and this one is " *
               "$(d.value) — " *
               (d.call === :trim! ?
                "trim commits through the nominal world, and the seeded activation it " *
                "iterates on is the service's own scratch, instantiated per invocation " *
                "(§14.8, §9.4)" :
                "the operating point is a nominal world's, and the seeded activation the " *
                "pass runs on is the service's own scratch, instantiated per invocation " *
                "(§14.10, §9.4)")
    d.reason === :not_a_tap_set &&
        return "`linearize` takes a tap set and was given $(d.value) — the three lists are " *
               "one value: taps(x = (…), u = (…), y = (…)) (§14.10, D-272)"
    d.reason === :t0_without_about &&
        return "`linearize` was given `t0` without `about` — the default operating point is " *
               "`checkpoint(sim)`, which carries its own clock, and `t0` places an " *
               "explicit `about` (§14.10)"
    d.reason === :nonpositive_width &&
        return "`width` must be an integer ≥ 1 — the seeded directions per pass — got " *
               "$(repr(d.value)) (§14.10, D-272)"
    d.reason === :not_a_problem &&
        return "`trim!` takes a `TrimProblem` and was given $(d.value) — the problem is " *
               "one value with a closed field set: TrimProblem(; guess, lower, upper, " *
               "condition, reads, residuals, tolerances, checks = …, " *
               "check_tolerances = …) (§14.7)"
    d.reason === :disabled &&
        return "this simulation was initialized with `trace = false`, so there is no " *
               "recording to hand back — the switch is §11.5's plain kill switch for the " *
               "memory-constrained marathon session, the door's keyword (D-029, D-261)"
    d.reason === :entry_shape &&
        return "TableBinding: entry `$(d.entry)` must be a NamedTuple — " *
               "(face = ..., deadzone = ..., expo = ...) (§11.6)"
    d.reason === :no_face &&
        return "TableBinding: entry `$(d.entry)` names no `face` — the face is what the " *
               "channel writes (§11.6)"
    d.reason === :face_name &&
        return "TableBinding: entry `$(d.entry)`'s face must be a face name, got " *
               "$(repr(d.value)) (§11.6)"
    d.reason === :vocabulary &&
        return "TableBinding: entry `$(d.entry)` carries `$(d.argument)` — the entry " *
               "vocabulary is $(_namelist(d.vocabulary)) (§11.6)"
    d.reason === :deadzone &&
        return "TableBinding: entry `$(d.entry)`'s deadzone must lie in [0, 1), got " *
               "$(d.value) (§11.6)"
    d.reason === :expo &&
        return "TableBinding: entry `$(d.entry)`'s expo must lie in [0, 1], got " *
               "$(d.value) (§11.6)"
    d.reason === :not_built &&
        return "`Simulation` was given a model whose status is $(repr(d.value)), and a " *
               "simulation runs only a model it initializes itself — build a fresh `Model` " *
               "from the same deployment, or call `Simulation(deployment)` (§9.2, D-318)"
    d.reason === :claimed && d.call === :Simulation &&
        return "`Simulation` was given a model that already belongs to a simulation, and a " *
               "model is never shared — build another `Model` from the same deployment " *
               "(§9.2, D-318)"
    if d.reason === :claimed       # a model door's direct call, the frame's door being the advances
        door = d.call === :frame! ? "`step!` or `run!`" : "`$(d.call)`"
        return "`$(d.call)` was called on a model that belongs to a simulation, and its " *
               "doors are the simulation's — call $door on the simulation (§9.2, D-318)"
    end
    d.call === :Model && d.reason === :scalar &&
        return "`Model` at scalar `$(d.value)` — a model admits `Float64`, the nominal " *
               "scalar, or a `ForwardDiff.Dual` over it, into which `Float64` embeds exactly; any " *
               "other scalar would round every pinned value at the wire it crosses " *
               "(§9.2, §9.5, D-320)"
    # `frame!`'s index past the last frame the run may take: the lattices' `Int`
    # range, or the clock's resolution at the origin (§10.5, D-445, D-450).
    d.call === :frame! && d.argument === :k &&
        return "frame $(d.value) is past frame $(d.related), the last a run of this " *
               "deployment from this origin may take: past it the frame's positions, counted " *
               "in Δt_unit, would leave `Int`, or two of its boundaries " *
               "could take clocks out of order (§10.5)"
    # The materialization's `join_timeout` (D-256) and the doors' four recording
    # keywords (D-261): each carries the constraint text and section its
    # `DeploymentInvalid` row carried before the keywords moved off the
    # deployment surface. The advances' `t_end` carries its own too (D-255).
    d.argument === :join_timeout &&
        return "`join_timeout` must be a positive real — the shutdown tail's join cap in " *
               "seconds of wall clock, got $(repr(d.value)) (§12.4)"
    # The `Model`'s own keyword (Appendix C).
    d.argument === :chunk_size &&
        return "`chunk_size` must be an integer ≥ 1 — the executor's unroll width, which " *
               "never moves the trajectory — got $(repr(d.value)) (§9.7)"
    d.argument === :t0 &&
        return "`t0` must be an exact time — an integer, a rational or a finite " *
               "float at its exact value — from which a run may take at least its first " *
               "frame, on clock integers that carry the run — the grid's origin — got " *
               "$(repr(d.value)) (§10.5, §14.5)"
    d.argument === :trace &&
        return "`trace` must be true or false — §11.5's trace kill switch, got $(repr(d.value))"
    d.argument === :log &&
        return "`log` must be true or false — the retention switch, got $(repr(d.value)) (§11.2)"
    d.argument === :log_every &&
        return "`log_every` must be an integer ≥ 1 within `Int`, got $(repr(d.value)) (§11.2)"
    d.argument === :log_max &&
        return "`log_max` must be an integer ≥ 1 within `Int`, or Inf as the explicit opt-out, got " *
               "$(repr(d.value)) (§11.2)"
    d.argument === :pace &&
        return "`pace` must be a positive real — simulated seconds per wall-clock second, " *
               "Inf the pacer-off default — got $(repr(d.value)) (§10.7, §12.1)"
    d.argument === :margin &&
        return "`margin` must be a real ≥ 0 — the wait's spin share in seconds, 0 pure " *
               "sleep and Inf pure spin — got $(repr(d.value)) (§10.7, §12.1)"
    d.argument === :restore &&
        return "`restore` must be true or false — whether `replay!` restores the trace's " *
               "header or feeds the simulation as it stands, got $(repr(d.value)) (§12.7)"
    d.argument === :t_end &&
        return "`t_end` must be a real ≥ 0 whose frame top from `t₀` the run may take — " *
               "the run's clock bound, taken to the nearest frame top, Inf the unbounded " *
               "default — got $(repr(d.value)) (§13.5)"
    d.call === :BS3 &&
        return "`$(d.argument)` must be a positive finite real, a tolerance of `BS3` — got " *
               "$(repr(d.value)) (§10.2, D-461)"
    d.argument === :ignore_stop_requests &&
        return "`ignore_stop_requests` must be `:all` or an iterable of requester paths — " *
               "a bare string or another symbol is neither — got $(repr(d.value)) (§13.5)"
    d.argument === :frames ?
        "frames must be an integer ≥ 1 that keeps the frame index within the last frame " *
        "the run may take, got " *
        "$(d.value) (§12.6)" :
        d.argument === :to_boundary ?
        "to_boundary must be a whole grid boundary the recording covers — from the frame " *
        "the feed starts at through its own length — got $(repr(d.value)) (§12.7, §13.4)" :
        d.argument === :to_time ?
        "to_time must be a finite real at or after the recording's `t₀`, naming a time the " *
        "recording covers — got $(repr(d.value)) (§12.7, D-219)" :
        "t_plus must be a finite real > 0 whose end frame the run may take — the duration " *
        "spelling — got $(d.value) (§12.6)"
end

"§11.2, §14.4, §14.10, D-215, D-272, D-278, D-474: a non-selector in a read set or a tap list, a tap list that is no NamedTuple, a non-`Reads` where one is expected, an empty `at` prefix on a read set, or a read `series` is given under a `Series` field's name — `ConditionNodeMisuse`'s twin."
Base.@kwdef struct ReadSetMisuse <: Diagnostic
    observed::Any                            # the offending argument's type
    reason::Symbol = :not_a_read_set         # :not_a_selector | :not_a_read_set | :tap_set | :not_a_tap_list | :empty_prefix | :reserved_label
    label::Union{Nothing,Symbol} = nothing   # the read's label, or the tap list's (`x`/`u`/`y`)
    in_hand::Vector{Symbol} = Symbol[]       # the selector kinds in hand
end
message(d::ReadSetMisuse) =
    d.reason === :reserved_label ?
    "the read labeled `$(d.label)` takes the name of a `Series` field — `t`, `frame`, " *
    "`boundary` and `columns` are the series' own, so `series` refuses them as labels; " *
    "label the read otherwise (§11.2)" :
    d.reason === :empty_prefix ?
    "`at` was given an empty prefix for a read set, which names no child — a read set " *
    "meant for the level where it is authored stays unwrapped (§14.9)" :
    d.reason === :tap_set ?
    "a tap set is three read sets, not one — `series` takes its `u` or `y` list, as in " *
    "series(sim, tap_set.y), and the log keeps no state for its `x` list (§11.2, §14.10)" :
    d.reason === :not_a_tap_list ?
    "the tap list `$(d.label)` is $(d.observed) — a tap list is a NamedTuple of labeled " *
    "selectors: taps(x = (θ = get_state(\"path\", :θ),), u = (…), y = (…)) (§14.10)" :
    d.reason === :not_a_selector ?
    "the read labeled `$(d.label)` is $(d.observed)" *
    (isempty(d.in_hand) ? "" :
     ", and the selector kind(s) in hand are $(_plainlist(d.in_hand))") *
    " — a read set is labeled *selectors*, " *
    "get_state / get_deriv / get_mode / get_output / get_input_face / get_output_face (§14.4)" :
    "$(d.observed) is not a read set — wrap the labeled selectors in `reads(…)`: " *
    "reads(name = get_output(\"path\", :port), …) (§14.4, §14.7)"

"§11.3, D-215: `detach!` offered a device the roster does not hold — `AlreadyAttached`'s mirror."
Base.@kwdef struct NotAttached <: Diagnostic
    device::String
    roster::Vector{String} = String[]        # the roster's device ids
end
message(d::NotAttached) =
    "this $(d.device) instance is not rostered — `detach!` releases an existing " *
    "attachment, and the roster holds " *
    (isempty(d.roster) ? "no device" : join(("`$(r)`" for r in d.roster), ", ")) * " (§11.3)"

# --- the checkpoint check and replay's entry validation (§12.6, §12.7) ----------
# The fingerprint check `restore!` and replay's entry pass share, before any
# state is touched: the checkpoint against the target `Build` and its deployment
# binding. Replay adds each writer's schema against the target's root-input faces
# and every record's positions against the schema they were written under. The
# line the kinds draw is §12.7's: *structural* mismatch is an error, *parametric*
# difference is the what-if replay and no error at all.

"§11.5, §12.6, §12.7: a checkpoint, a trace's header included, disagrees with the target build, its scalar or its deployment binding."
Base.@kwdef struct CheckpointMismatch <: Diagnostic
    what::Symbol                             # :store | :root_input | :deployment | :scalar | :frame
                                             # | :clock
    path::String = ""                        # the component path: the per-component :store arms,
                                             # a :deployment schedule row and a rate scope (§12.7)
    name::Union{Nothing,Symbol} = nothing    # :sizes|:paths|:events|:s|:m|:x or `port.name`, the
                                             # root-input face, the deployment parameter, a
                                             # schedule or `scope.` column, a list name:
                                             # :schedule, `scope.key`, or :clock's :t₀|:frame
    expected::Any = nothing                  # the checkpoint's value; :clock's, the recording's
    found::Any = nothing                     # the target's
end
path(d::CheckpointMismatch) = d.path

_checkpoint_subject(d::CheckpointMismatch) =
    d.name === :paths ? "component-path list" :
    d.name === :sizes ? "cell-size list" :
    d.name === :events ? "event list, `(path, name)` in the priors' order," :
    startswith(String(d.name), "port.") ?
    "cell of $(_at_path(d.path))'s port `$(chopprefix(String(d.name), "port."))`" :
    d.name === :x ? "$(_at_path(d.path))'s `x` type" :
    "$(_at_path(d.path))'s $(d.name) store type"

# A port's cell as the fingerprint holds it, `(type, offsets)`, or its absence.
_checkpoint_value(d::CheckpointMismatch, value) =
    !startswith(String(d.name), "port.") ? repr(value) :
    value === nothing ? "absent" : "a $(value[1]) cell at offsets $(value[2])"

_checkpoint_paths(paths) = isempty(paths) ? "none" : join((_at_path(p) for p in paths), ", ")

# The `:deployment` arms, one per case `_walk_deployment!` in checkpoint.jl
# emits: the nine parameters and the two lists carry no path, a schedule row and
# a rate scope carry theirs, and a scope column rides in `name` behind its
# prefix. The message's "nine" counts that walk's parameters.
_checkpoint_deployment(d::CheckpointMismatch) =
    isempty(d.path) ?
    (d.name === :schedule ?
     "the checkpoint's schedule covers $(_checkpoint_paths(d.expected)) and " *
     "this deployment's covers $(_checkpoint_paths(d.found)) — the rows are compared " *
     "by component path, so a differing component list is reported whole: past the first " *
     "difference the rows name different components (§12.7)" :
     d.name === Symbol("scope.key") ?
     "the checkpoint's deployment opened the rate scopes $(_namelist(d.expected)) and " *
     "this deployment opens $(_namelist(d.found)) — a scope is identified by its " *
     "path and its key, so a differing scope list is reported whole rather than column by " *
     "column (§12.7)" :
     "the checkpoint was taken at `$(d.name)` = $(d.expected) and this " *
     "simulation is bound at $(d.found) — the nine trajectory-determining " *
     "deployment parameters are compared, the schedule with them, never taken as a " *
     "what-if: a deployment change moves the lattice the state continues on and the times " *
     "a trace's batches apply at, which is different inputs rather than a modified model " *
     "(§12.7)") :
    startswith(String(d.name), "scope.") ?
    "the rate scope at $(_at_path(d.path)) was taken with " *
    "`$(chopprefix(String(d.name), "scope."))` = $(repr(d.expected)) and " *
    "this deployment binds $(repr(d.found)) — a scope is compared with every " *
    "column, the anchor included, because it is what the rates under it were declared " *
    "through (§12.7)" :
    "the schedule row for $(_at_path(d.path)) was taken with " *
    "`$(d.name)` = $(repr(d.expected)) and this deployment binds " *
    "$(repr(d.found)) — the schedule is " *
    "compared with every column, the anchor and rate chain included, so a rate re-declared " *
    "through a different anchor at the same tick table is a different deployment (§12.7)"

message(d::CheckpointMismatch) =
    # A model's checkpoint goes back only at the scalar it was taken at (D-319).
    d.what === :scalar ?
    "the checkpoint was taken on a `Model{$(d.expected)}` and the target is a " *
    "`Model{$(d.found)}` — the scalar is a structural fact of the activation, and a " *
    "model's state goes back into a model at the scalar it was taken at (§9.2, §12.6)" :
    d.what === :deployment ? _checkpoint_deployment(d) :
    d.what === :clock ?
    (d.name === :t₀ ?
     "replay: the recording's origin is t₀ = $(d.expected) and this simulation's is " *
     "$(d.found) — `restore = false` feeds the simulation as it stands, and a record " *
     "applies at its frame on the one grid both share (§12.7)" :
     "replay: this simulation stands at frame $(d.found), outside $(d.expected), the " *
     "frames a `restore = false` feed can start from — the records apply from the frame " *
     "after the simulation's own, and the recording has none past its last (§12.7)") :
    d.what === :frame ?
    "replay: $(d.name)'s record is stamped frame $(d.found), which is outside the " *
    "recording's own $(d.expected) — a batch replays at the frame ordinal it was drained " *
    "at, and the trace's `frames` is how far the recording ran (§11.5, §12.7)" :
    d.what === :root_input ?
    (d.name === nothing ?
     "the checkpoint records the root input-face list $(_faceset(d.expected)) and this " *
     "build's is $(_faceset(d.found)) — the checkpoint's table holds a cell per face, so " *
     "the two lists have to agree (§11.5, §12.7)" :
     "replay: the value $(repr(d.found)) recorded for the root input `$(d.name)` does not " *
     "convert to its declared type $(d.expected) — a record is replayed through the " *
     "target's own compiled scatter (§11.4, §12.7)") :
    "the $(_checkpoint_subject(d)) was $(_checkpoint_value(d, d.expected)) when the " *
    "checkpoint was taken and is $(_checkpoint_value(d, d.found)) here — the store layout " *
    "is compared against the `Build`, structural mismatch being an error and only " *
    "*parametric* difference the what-if replay (§12.7)"

"§12.4, §12.6, §14: `checkpoint` on a simulation or a model, or `restore!` of a state on any of its forms, not at the rest a frame top leaves — the state a stop before a frame top leaves, or a state read off the grid."
Base.@kwdef struct CheckpointMidFrame <: Diagnostic
    t::Float64                               # the clock
    t_frame::Float64                         # the top of the frame it stands in
    frame::Int                               # the frame index
end
message(d::CheckpointMidFrame) =
    "a checkpoint is the state at a frame top, and this clock is " *
    (d.frame == 0 && d.t < d.t_frame ? "at t = $(d.t), before the origin t₀ = $(d.t_frame)" :
     "at t = $(d.t), inside frame $(d.frame) and short of its top at t = $(d.t_frame)") *
    " — a stop at any boundary before the frame top, a `t*` or a step end, abandons the " *
    "frame's remainder. `checkpoint` reads a run stopped at a frame top (`t_end`, a stop " *
    "request read at a frame top, or `stop!`), and `restore!` takes a `ModelState` read " *
    "at one (§12.4, §12.6, D-274, D-319)"

"§11.5, §12.7: a recorded writer schema naming faces the target model does not export as root inputs."
Base.@kwdef struct ReplaySchemaMismatch <: Diagnostic
    writer::String                           # the trace's writer tag (§11.8's own name)
    schema::Vector{Symbol}                   # the recorded face-name → position schema
    unknown::Vector{Symbol}                  # the disagreeing names
    faces::Vector{Symbol}                    # the target's root input-face list
end
message(d::ReplaySchemaMismatch) =
    "replay: $(d.writer)'s recorded schema $(_faceset(d.schema)) names " *
    "$(_namelist(d.unknown)), which this model does not export as a root input — its root " *
    "inputs are $(_faceset(d.faces)). A recorded schema is validated against the target's " *
    "own faces before the first frame, because the positional records mean nothing without " *
    "it (§11.5, §12.7)"

"§12.7: a record position that resolves to no face — no such position in the writer's schema, or no such face here."
Base.@kwdef struct ReplayUnknownFace <: Diagnostic
    face::Union{Symbol,Int}                  # the name when the schema has one, else the bare position
    frame::Int                               # the frame ordinal the record replays at
    writer::String                           # the trace's writer tag
    faces::Vector{Symbol} = Symbol[]         # the target's root input-face list
end
message(d::ReplayUnknownFace) =
    d.face isa Int ?
    "replay: the frame-$(d.frame) record for $(d.writer) touches position $(d.face), which " *
    "its recorded schema does not reach — a sparse record is a position against that " *
    "schema, and nothing else resolves it (§11.5, §12.7)" :
    "replay: the frame-$(d.frame) record for $(d.writer) names `$(d.face)`, which is no " *
    "root input face of this model — its root inputs are $(_faceset(d.faces)) (§12.7)"
