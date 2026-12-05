# The read-selector family and the compiled reader (§14.4, §14.7): the closed
# set of deferred reads every reader of the model addresses through, the
# declared read set they are labeled in, and the compiled gather that runs one
# such set against an executor, or over a snapshot's store through
# dataplane.jl's `gather_reads`.
#
# The reader is `apply!`'s **gather twin** (§14.4): one primitive family run in
# both directions over the same layout tables. What the condition algebra
# resolves to a plan of baked destinations, a read set resolves to a tuple of
# baked sources — the same resolve-once/execute-many shape, the same §13.1
# collecting form on the way in, and the same rule that all string work is
# a function of the *shape* and none of it survives into the read.
#
# This file sits above the data plane because the selectors are its vocabulary
# too: an output binding's `reads` (§11.2, bindings.jl) names the three table
# members of the family declared here. Every member takes a leaf address
# (§14.4, D-276): a linearization tap on a vector leaf needs it (linearize.jl),
# and a binding read takes it as every reader does. What it needs from the
# condition algebra — the `x`-offset walk and the "is this path a level of the
# build at all" predicate — it calls at resolution time, which is long after
# conditions.jl has been read.

# --- the selector family (§14.4), closed --------------------------------------

# Design: §5.2, §8.3, §11.2, §14.4, Appendix B, D-276, D-406.
# The family is closed (§14.4). The names carry a deliberate `get_` prefix. A
# selector is a value describing the read the compiled gather will perform. The
# prefix names that action, and it keeps six short common nouns out of the
# namespace user declarations share with domain code.
#
# The family splits by **source**, not by client (§14.4's source rule). The
# store selectors resolve only against live stores, which here means an
# `Executor`, the only live-store holder there is; the table selectors resolve
# against a table source, an executor's own signal table or a published
# snapshot. The resolver takes the source it resolves for, and under a table
# source a store selector is refused as `ReadResolution`'s `:store_selector`,
# by source rather than by client (D-406). The output face is the integration
# read of §11.2. Only cells and stores are addressable (§4.2, §8.3).
# The address is the component's path and a leaf address into its state. A bare
# `Symbol` is the short form of a plain name.
"""
    GetState

The [selector](@ref g-selector) that reads one leaf of a
[component](@ref g-component)'s state.

[`get_state`](@ref) returns it, and [`reads`](@ref) labels it in a
[read set](@ref g-read-set). A selector holds its address as authored. A reader
parses the address and checks each step against the declared type when it
resolves the selector.

`GetState` reads the live [stores](@ref g-store), so a service that evaluates
the model resolves it. A reader over published [snapshots](@ref g-snapshot)
refuses it as `ReadResolution`. [`GetDeriv`](@ref) and [`GetMode`](@ref) are
the other selectors that read the live stores.
"""
struct GetState
    path::String
    leaf::Union{Symbol,String}
end

# Design: §14.4, Appendix B, D-276, D-406.
# The address is the component's path and a leaf address into its continuous
# state, with `[k]` or `[k,l]` steps only.
"""
    GetDeriv

The [selector](@ref g-selector) that reads one leaf of a
[continuous component](@ref g-continuous-component)'s state derivative.

[`get_deriv`](@ref) returns it, and [`reads`](@ref) labels it in a
[read set](@ref g-read-set). A selector holds its address as authored. A reader
parses and checks the address when it resolves the selector.

`GetDeriv` reads the live [stores](@ref g-store), like [`GetState`](@ref). A
reader over published [snapshots](@ref g-snapshot) refuses it as
`ReadResolution`.
"""
struct GetDeriv
    path::String
    leaf::Union{Symbol,String}
end

# Design: §14.4, Appendix B, D-276, D-406, D-490.
# The address is the component's path and a leaf address into its `m` store,
# read as `get_state` reads a discrete `s`.
"""
    GetMode

The [selector](@ref g-selector) that reads one leaf of a
[component](@ref g-component)'s modes.

[`get_mode`](@ref) returns it, and [`reads`](@ref) labels it in a
[read set](@ref g-read-set). A selector holds its address as authored. A reader
parses and checks the address when it resolves the selector.

`GetMode` reads the live [stores](@ref g-store), like [`GetState`](@ref). A
reader over published [snapshots](@ref g-snapshot) refuses it as
`ReadResolution`.
"""
struct GetMode
    path::String
    leaf::Union{Symbol,String}
end

# Design: §11.2, §14.4, Appendix B, D-276.
# The address is the component's path and a leaf address that starts with the
# port name, or headless for a bare port.
"""
    GetOutput

The [selector](@ref g-selector) that reads one leaf of a
[component](@ref g-component)'s declared output [port](@ref g-port).

[`get_output`](@ref) returns it, and [`reads`](@ref) labels it in a
[read set](@ref g-read-set). A selector holds its address as authored. A reader
parses and checks the address when it resolves the selector.

`GetOutput` resolves against the [signal table](@ref g-signal-table) or a
published [snapshot](@ref g-snapshot) alike. It is an
[inspection read](@ref g-inspection-read). For an output [face](@ref g-face) the
root exports, see [`GetOutputFace`](@ref).
"""
struct GetOutput
    path::String
    leaf::Union{Symbol,String}
end

# Design: §14.4, Appendix B, D-276.
# The address is a leaf address that starts with the face name, or headless for
# a primitive's bare face. It reads back the value of a root input, the source
# cell the input is.
"""
    GetInputFace

The [selector](@ref g-selector) that reads one leaf of a
[root input](@ref g-root-input)'s value back.

[`get_input_face`](@ref) returns it, and [`reads`](@ref) labels it in a
[read set](@ref g-read-set). A selector holds its address as authored. A reader
parses and checks the address when it resolves the selector.

`GetInputFace` resolves against the [signal table](@ref g-signal-table) or a
published [snapshot](@ref g-snapshot) alike.
"""
struct GetInputFace
    leaf::Union{Symbol,String}
end

# Design: §11.2, §14.4, Appendix B, D-276.
# The address is a leaf address that starts with the face name, or headless for
# a primitive's bare port.
"""
    GetOutputFace

The [selector](@ref g-selector) that reads one leaf of an exported output
[face](@ref g-face).

[`get_output_face`](@ref) returns it, and [`reads`](@ref) labels it in a
[read set](@ref g-read-set). A selector holds its address as authored. A reader
parses and checks the address when it resolves the selector.

`GetOutputFace` resolves against the [signal table](@ref g-signal-table) or a
published [snapshot](@ref g-snapshot) alike. It is an
[integration read](@ref g-inspection-read). For a
[component](@ref g-component)'s own [port](@ref g-port), see
[`GetOutput`](@ref).
"""
struct GetOutputFace
    leaf::Union{Symbol,String}
end

const ReadSelector = Union{GetState,GetDeriv,GetMode,GetOutput,GetInputFace,GetOutputFace}
const StoreSelector = Union{GetState,GetDeriv,GetMode}

_authored_leaf(leaf::Symbol) = leaf
_authored_leaf(leaf::AbstractString) = String(leaf)

# Design: §14.4, D-276, D-406.
"""
    get_state(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") -> GetState

Return a [selector](@ref g-selector) that reads one leaf of a
[component](@ref g-component)'s state.

`path` names the component, and `leaf` is a [leaf address](@ref g-leaf-address)
that starts with the field name, as in `get_state("plant", "q[2]")`. A bare
`Symbol` is the short form of a plain field name. The field is read from a
[continuous component](@ref g-continuous-component)'s continuous state, or from
a discrete component's discrete state. A selector is labeled in a
[read set](@ref g-read-set) built with [`reads`](@ref).

A [bare store](@ref g-bare-store) has the field `x` or `s`, which an address may
leave out.
`get_state("integrator")` reads it whole, as `get_state("integrator", "x")`
does, and `get_state("integrator", "[2]")` reads one component of an `SVector`
state.

`get_state` reads the live [stores](@ref g-store), so a service that evaluates
the model, such as [`trim!`](@ref), resolves it. A reader over published
[snapshots](@ref g-snapshot), such as [`series`](@ref) or a
[binding](@ref g-binding)'s [`reads`](@ref), refuses it as `ReadResolution`. A
path that names an [assembly](@ref g-assembly), a field the component does not
declare, or a step the field's type cannot take is refused as `ReadResolution`
when the read set is resolved.

See also [`get_deriv`](@ref), [`get_mode`](@ref), [`get_output`](@ref),
[`get_input_face`](@ref), [`get_output_face`](@ref).
"""
get_state(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") =
    GetState(String(path), _authored_leaf(leaf))

# Design: §14.4, D-276, D-406.
"""
    get_deriv(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") -> GetDeriv

Return a [selector](@ref g-selector) that reads one leaf of a
[continuous component](@ref g-continuous-component)'s state derivative.

`path` names the [component](@ref g-component), and `leaf` is a
[leaf address](@ref g-leaf-address) into its continuous state. The address takes
`[k]` or `[k,l]` steps only, as [`get_state`](@ref) does on a continuous state,
and may be headless for a [bare state](@ref g-bare-store). The value read is the
derivative of that leaf, which has the state's own shape. A selector is labeled
in a [read set](@ref g-read-set) built with [`reads`](@ref).

Like `get_state`, `get_deriv` reads the live [stores](@ref g-store). A reader
over published [snapshots](@ref g-snapshot) refuses it as `ReadResolution`. A
discrete component has no derivative, so a path that names one is refused as
`ReadResolution`, as are an undeclared field and a step the field's type cannot
take.

See also [`get_output`](@ref), [`get_input_face`](@ref), [`get_output_face`](@ref).
"""
get_deriv(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") =
    GetDeriv(String(path), _authored_leaf(leaf))

# Design: §7.3, §14.4, §14.7, §14.10, D-276, D-406, D-438, D-490.
# A trim problem's read set takes it, validated against `m_init`; `linearize`
# refuses it in a tap list, since a mode has no derivative, and `gather` on a
# tap set checks no list's membership. A snapshot's refusal names an output port
# as the way to a mode's history in the log.
"""
    get_mode(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") -> GetMode

Return a [selector](@ref g-selector) that reads one leaf of a
[component](@ref g-component)'s modes.

`path` names the component, and `leaf` is a [leaf address](@ref g-leaf-address)
that starts with the mode's name, as in `get_mode("engine", :phase)`. A bare
`Symbol` is the short form of a plain name. A mode is an isbits value or a
`Symbol`, so the address takes `.name` and index steps into an isbits one. A
selector is labeled in a [read set](@ref g-read-set) built with [`reads`](@ref).

A [bare store](@ref g-bare-store) of modes has the field `m`, which an address
may leave out. `get_mode("latch")` reads it whole, as `get_mode("latch", "m")`
does.

`get_mode` reads the live [stores](@ref g-store), so [`gather`](@ref) on a
model and a trim problem's read set resolve it. A reader over published
[snapshots](@ref g-snapshot), such as [`series`](@ref) or a
[binding](@ref g-binding)'s [`reads`](@ref), refuses it as `ReadResolution`. A
mode reaches the log only through an output port that returns it.
[`linearize`](@ref) refuses it in a [tap set](@ref g-taps)'s list, since a
mode has no derivative, while `gather` on a tap set checks no list's
membership. A path that names an [assembly](@ref g-assembly), a mode the component does not
declare, or a step the mode's type cannot take is refused as `ReadResolution`
when the read set is resolved.

See also [`modes`](@ref), [`get_state`](@ref).
"""
get_mode(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") =
    GetMode(String(path), _authored_leaf(leaf))

# Design: §11.2, §14.4, D-276.
"""
    get_output(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") -> GetOutput

Return a [selector](@ref g-selector) that reads one leaf of a
[component](@ref g-component)'s declared output [port](@ref g-port).

`path` names the component, and `leaf` is a
[leaf address](@ref g-leaf-address) that starts with the port name, as in
`get_output("plant", "pose.q[2]")`. A
[port declared bare](@ref g-bare-contract) is the port `y`, which an address may
leave out. `get_output("integrator")` reads it whole, and
`get_output("integrator", "[2]")` reads one component of an `SVector` port. A
selector is labeled in a [read set](@ref g-read-set) built with [`reads`](@ref).

`get_output` is an [inspection read](@ref g-inspection-read). It resolves
against the [signal table](@ref g-signal-table) or a published
[snapshot](@ref g-snapshot) alike. For a named output the root exports, which
keeps its meaning when the component behind it is replaced, use
[`get_output_face`](@ref).

A path that names an [assembly](@ref g-assembly), a port the component does not
declare, or a step the port's type cannot take is refused as `ReadResolution`,
and so is an address that leaves the port out where the ports are named. An
input port's name is refused with the port or root input that feeds it.

See also [`get_state`](@ref), [`get_input_face`](@ref).
"""
get_output(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") =
    GetOutput(String(path), _authored_leaf(leaf))

# Design: §14.4, §14.9, D-276, D-277.
"""
    get_input_face(leaf::Union{Symbol,AbstractString} = "") -> GetInputFace

Return a [selector](@ref g-selector) that reads one leaf of a
[root input](@ref g-root-input)'s value back.

`leaf` is a [leaf address](@ref g-leaf-address) that starts with a
[face](@ref g-face) name. At the root, the face is a root input. In a
[read set](@ref g-read-set) mounted below the root with [`at`](@ref), it is an
input face of the mounted level that reaches a root input. Where that level is a
[primitive](@ref g-primitive) whose `u_types` is [bare](@ref g-bare-contract),
the face `u` may be left out. `get_input_face()` reads it whole, and
`get_input_face(".field")` reads one field of it. A selector is labeled in a read set
built with [`reads`](@ref).

`get_input_face` resolves against the [signal table](@ref g-signal-table) or a
published [snapshot](@ref g-snapshot) alike. A face that names no input there is
refused as `ReadResolution`, and so is an input face a
[component](@ref g-component) feeds, since only a root input is read back.

See also [`get_output_face`](@ref), [`get_output`](@ref).
"""
get_input_face(leaf::Union{Symbol,AbstractString} = "") = GetInputFace(_authored_leaf(leaf))

# Design: §11.2, §14.4, §14.9, D-276, D-277.
"""
    get_output_face(leaf::Union{Symbol,AbstractString} = "") -> GetOutputFace

Return a [selector](@ref g-selector) that reads one leaf of an exported output
[face](@ref g-face).

`leaf` is a [leaf address](@ref g-leaf-address) that starts with a face name. At
the root, the face is one the root exports. In a [read set](@ref g-read-set)
mounted below the root with [`at`](@ref), it is an output face of the mounted
level. At a [primitive](@ref g-primitive) root the faces are its own
[ports](@ref g-port), and a [bare](@ref g-bare-contract) one, the port `y`, may
be left out, as in `get_output_face()` or `get_output_face("[1,2]")`. A selector is labeled in
a read set built with [`reads`](@ref).

`get_output_face` is an [integration read](@ref g-inspection-read). It resolves against
the [signal table](@ref g-signal-table) or a published
[snapshot](@ref g-snapshot) alike. A name that is no output face there,
including an input face, is refused as `ReadResolution`.

See also [`get_output`](@ref), [`get_input_face`](@ref).
"""
get_output_face(leaf::Union{Symbol,AbstractString} = "") = GetOutputFace(_authored_leaf(leaf))

# The selector as authored, for the diagnostics: a refusal names the read the
# way its author wrote it, which is what makes a collected list readable. A
# `Symbol` leaf prints as `:θ`, a string one in quotes, and the headless one is
# left out, as its author wrote it.
_spell(selector::GetState) = "get_state(\"$(selector.path)\"$(_spell_leaf(selector.leaf)))"
_spell(selector::GetDeriv) = "get_deriv(\"$(selector.path)\"$(_spell_leaf(selector.leaf)))"
_spell(selector::GetMode) = "get_mode(\"$(selector.path)\"$(_spell_leaf(selector.leaf)))"
_spell_leaf(leaf) = isempty(String(leaf)) ? "" : ", $(repr(leaf))"
_spell(selector::GetOutput) = "get_output(\"$(selector.path)\"$(_spell_leaf(selector.leaf)))"
_spell(selector::GetInputFace) = "get_input_face($(_spell_face_leaf(selector.leaf)))"
_spell(selector::GetOutputFace) = "get_output_face($(_spell_face_leaf(selector.leaf)))"
_spell_face_leaf(leaf) = isempty(String(leaf)) ? "" : repr(leaf)

# The address as authored, without the quotes: the payloads' `leaf`.
_leaf_string(selector) = String(selector.leaf)

# --- the leaf address (§14.4, D-276) --------------------------------------------
# Parsed and resolved once, in the collecting form; nothing here runs per read.
# A step is a `Symbol` for `.name` and an `Int` tuple for `[k]` or `[k,l]`, so a
# resolved chain of steps is a legal type parameter. A condition's tree position
# is a tuple of the same steps (conditions.jl).

const AccessStep = Union{Symbol,Tuple{Vararg{Int}}}

"""
One step a leaf address cannot take (§14.4, D-276): the reason, the step as
spelled (`".q"`, `"[2,3]"`), the type in hand at that step, and the field
names in hand where a `.name` step missed. Not a diagnostic: each caller wraps
it in its own kind.
"""
struct LeafRefusal
    reason::Symbol   # :leaf_syntax|:no_such_field|:opaque_leaf|:not_indexable|
                     # :index_arity|:index_bounds
    step::String
    declared::Any
    candidates::Vector{Symbol}
end

LeafRefusal(reason::Symbol, step::AbstractString, declared = nothing) =
    LeafRefusal(reason, String(step), declared, Symbol[])

_step_string(name::Symbol) = ".$name"
_step_string(index::Tuple{Vararg{Int}}) = "[" * join(index, ",") * "]"

# Where a name run starting at `start` ends: the first `.` or `[`, or past the end.
_name_end(leaf::String, start::Int) =
    something(findnext(c -> c == '.' || c == '[', leaf, start), ncodeunits(leaf) + 1)

"""
    parse_leaf(leaf) → (head, steps) | LeafRefusal

Split a leaf address into its head name and its steps, `"pose.q[2,3]"` into
`(:pose, [:q, (2, 3)])`. A `Symbol` is its string. A name is a Julia
identifier; an index step is one or more decimal integers of at least one,
separated by `,`. A headless address has no head, `nothing`: `""` is
`(nothing, [])` and `"[2]"` is `(nothing, [(2,)])`, the head supplied at
resolution where the store or port is bare (D-437, D-438). Anything else is
`:leaf_syntax` with the fragment it stopped at.
"""
parse_leaf(leaf::Symbol) = parse_leaf(String(leaf))

function parse_leaf(leaf::String)
    stop = _name_end(leaf, 1)
    head = leaf[1:prevind(leaf, stop)]
    isempty(head) || Base.isidentifier(head) || return LeafRefusal(:leaf_syntax, head)
    steps = parse_steps(leaf, stop)
    steps isa LeafRefusal ? steps : (isempty(head) ? nothing : Symbol(head), steps)
end

# The steps from `start` to the end of the address, as `parse_leaf` reads them
# after the head, or the refusal of the first that does not parse.
function parse_steps(leaf::String, start::Int)
    steps = AccessStep[]
    while start <= ncodeunits(leaf)
        if leaf[start] == '.'
            stop = _name_end(leaf, start + 1)
            name = leaf[start+1:prevind(leaf, stop)]
            Base.isidentifier(name) ||
                return LeafRefusal(:leaf_syntax, leaf[start:prevind(leaf, stop)])
            push!(steps, Symbol(name))
        elseif leaf[start] == '['
            closing = findnext(==(']'), leaf, start)
            closing === nothing && return LeafRefusal(:leaf_syntax, leaf[start:end])
            index = map(split(leaf[start+1:prevind(leaf, closing)], ',')) do digits
                all(isdigit, digits) ? something(tryparse(Int, digits), 0) : 0
            end
            all(≥(1), index) || return LeafRefusal(:leaf_syntax, leaf[start:closing])
            push!(steps, Tuple(index))
            stop = closing + 1
        else
            return LeafRefusal(:leaf_syntax,
                               leaf[start:prevind(leaf, _name_end(leaf, start))])
        end
        start = stop
    end
    steps
end

"""
    match_leaf(leaf, faces) → (head, steps) | LeafRefusal | nothing

Match a face selector's address against the faces it may name (§14.4, D-276). A
face name is an arbitrary string and may hold a dot (§8.6), so the head is not
parsed: it is the longest name in `faces` the address starts with, followed by
the end, a `.` or a `[`, and the steps after it parse as `parse_leaf`'s. A
`Symbol` names a face whole, with no steps. `nothing` where no face matches.
"""
function match_leaf(leaf::Union{Symbol,String}, faces)
    head = match_face(leaf, faces)
    head === nothing && return nothing
    leaf isa Symbol && return (head, AccessStep[])
    steps = parse_steps(leaf, ncodeunits(String(head)) + 1)
    steps isa LeafRefusal ? steps : (head, steps)
end

# The face `match_leaf` takes for the head, or `nothing`.
match_face(leaf::Symbol, faces) = leaf in faces ? leaf : nothing
function match_face(leaf::String, faces)
    matched = ""
    for face in faces
        name = String(face)
        stop = ncodeunits(name) + 1
        ncodeunits(name) > ncodeunits(matched) && startswith(leaf, name) &&
            (stop > ncodeunits(leaf) || leaf[stop] in ('.', '[')) && (matched = name)
    end
    isempty(matched) ? nothing : Symbol(matched)
end

# Does the address start at its first step, naming no field, face or port
# (D-437, D-438)?
_headless(leaf::Symbol) = _headless(String(leaf))
_headless(leaf::String) = isempty(leaf) || first(leaf) in ('.', '[')

# The head a headless address takes where the declaration it addresses is bare,
# by the declared shape and never by the count of its names (D-437, D-438): the
# declaration's letter, or `nothing` where the declaration is named.
_supplied_head(declared, letter::Symbol) = is_bare(declared) ? letter : nothing

"""
    resolve_leaf(P, steps) → (chain, leaf_type) | LeafRefusal

Walk the declared type `P` through the steps (§14.4, D-276, D-507). A `.name`
step needs an isbits struct or a `NamedTuple` with that field, any static array
but an `SArray` included, and never enters an opaque leaf; an index step needs
an `SArray` the walk opens, one index or one per dimension, or a tuple, one
index, within its size or length.
The chain is the steps as a tuple, which `_location` turns into the place the
sub-value lives; nothing is checked against a value.
"""
function resolve_leaf(::Type{P}, steps) where {P}
    in_hand = P
    for step in steps
        if step isa Symbol
            if in_hand <: Union{Real,Enum,SArray} || !(in_hand isa DataType) ||
               isabstracttype(in_hand)
                return LeafRefusal(:no_such_field, _step_string(step), in_hand)
            end
            _opaque(in_hand) && return LeafRefusal(:opaque_leaf, _step_string(step), in_hand)
            field_names = Symbol[name for name in fieldnames(in_hand) if name isa Symbol]
            step in field_names ||
                return LeafRefusal(:no_such_field, _step_string(step), in_hand, field_names)
            in_hand = fieldtype(in_hand, step)
        elseif in_hand isa DataType && in_hand <: Tuple && isconcretetype(in_hand)
            _opaque(in_hand) && return LeafRefusal(:opaque_leaf, _step_string(step), in_hand)
            length(step) == 1 || return LeafRefusal(:index_arity, _step_string(step), in_hand)
            only(step) ≤ fieldcount(in_hand) ||
                return LeafRefusal(:index_bounds, _step_string(step), in_hand)
            in_hand = fieldtype(in_hand, only(step))
        else
            in_hand <: SArray ||
                return LeafRefusal(:not_indexable, _step_string(step), in_hand)
            _opaque(in_hand) && return LeafRefusal(:opaque_leaf, _step_string(step), in_hand)
            length(step) == 1 || length(step) == ndims(in_hand) ||
                return LeafRefusal(:index_arity, _step_string(step), in_hand)
            checkbounds(Bool, LinearIndices(size(in_hand)), step...) ||
                return LeafRefusal(:index_bounds, _step_string(step), in_hand)
            in_hand = eltype(in_hand)
        end
    end
    (Tuple(steps), in_hand)
end

"""
    _location(addr::CellAddr, chain) → CellAddr
    _location(offset, P, chain) → (Q, offset)

Where the sub-value a resolved chain lands on lives (§14.4). The build fixes a
cell's address and the cell's type fixes the slot of each of its leaves, so
the sub-value of type `Q` has an address of its own in the table: for each leaf
eltype of `Q`, the cell's offset for it plus the leaves of that eltype the walk
lays out before the sub-value. In a flat buffer of one eltype, the state's, it
sits at the offset plus every leaf before it. Resolution computes it once, and
a read gathers there and a seed writes there, so no chain is left to walk.
"""
function _location(@nospecialize(addr::CellAddr), @nospecialize(chain::Tuple))
    P = typeof(addr).parameters[1]
    sub_type, before = _leaves_before(P, chain)
    cell_eltypes = leaf_eltypes(P)
    offsets = Tuple(addr.offsets[findfirst(==(L), cell_eltypes)] + count(==(L), before)
                    for L in leaf_eltypes(sub_type))
    CellAddr{sub_type,length(offsets)}(offsets)
end

function _location(offset::Int, @nospecialize(P::Type), @nospecialize(chain::Tuple))
    sub_type, before = _leaves_before(P, chain)
    (sub_type, offset + length(before))
end

# The type a resolved chain lands on under `P`, and the eltype of each leaf the
# walk lays out before it, in walk order. Each step picks one part of the type
# in hand: a `.name` step a field, a tuple's index step a position, and an
# `SArray`'s index step an element of its one tuple field, in linear order.
function _leaves_before(@nospecialize(P::Type), @nospecialize(chain::Tuple))
    in_hand, before = P, Type[]
    for step in chain
        if in_hand <: SArray
            k = LinearIndices(size(in_hand))[step...]
            for _ in 1:k-1
                append!(before, leaf_types(eltype(in_hand)))
            end
            in_hand = eltype(in_hand)
        else
            k = step isa Symbol ? Base.fieldindex(in_hand, step) : only(step)
            for field_type in fieldtypes(in_hand)[1:k-1]
                append!(before, leaf_types(field_type))
            end
            in_hand = fieldtype(in_hand, k)
        end
    end
    (in_hand, before)
end

"""
    walk_steps(value, Val(chain))

Run a resolved chain on a value: a `Symbol` step is `getfield`, an index step
`getindex`, unrolled at generation so the read carries no loop and no branch.
The empty chain is the value itself. A discrete store's read runs through it,
since a store is a value held by reference and laid out as no slots, and the
specialized `apply!` runs a condition entry's tree position through it too
(conditions.jl, §14.4).
"""
@generated function walk_steps(value, ::Val{C}) where {C}
    expr = :value
    for step in C
        expr = step isa Symbol ? :(getfield($expr, $(QuoteNode(step)))) :
                                 :(getindex($expr, $(step...)))
    end
    quote
        $(Expr(:meta, :inline))
        $expr
    end
end

# --- the declared read set (§14.7) ---------------------------------------------

# Design: §5.2, §8.3, §14.2, §14.4, §14.7, §14.9, Appendix B, D-277.
# The labeled selectors sit in one type so that a bare NamedTuple of selectors
# reaching a service is refused with a directive rather than a `MethodError`,
# exactly as `combine` refuses one in the condition algebra (§14.2). Nothing is
# joined until the mount step walks the chain (§14.9, D-277). The chain is
# outermost first and empty at the root. A service that takes the set walks the
# chain from the root and resolves each selector there.
"""
    Reads

The [read set](@ref g-read-set) that holds labeled
[selectors](@ref g-selector) in one value, with the
[mount chain](@ref g-mounting) they resolve under.

[`reads`](@ref) returns it, [`at`](@ref) mounts it below a prefix, and
[`series`](@ref) takes it, as does a [`TrimProblem`](@ref)'s `reads` keyword,
and [`taps`](@ref) builds one from each list it is given. A read set holds the
labeled selectors as a `NamedTuple` in the order written. It also holds the
mount chain `at` builds.

Every selector comes from a closed family of six, one address space for every
reader of the model. The six are [`get_state`](@ref), [`get_deriv`](@ref),
[`get_mode`](@ref), [`get_output`](@ref), [`get_input_face`](@ref) and
[`get_output_face`](@ref). Only declared state, modes and [ports](@ref g-port)
are addressable. A value a
[component](@ref g-component) computes without declaring it has no selector. The
remedy is always for the component to export it.

A bare `NamedTuple` of selectors is refused as `ReadSetMisuse` by `series`, as
`TrimProblemInvalid` by `trim!`, and as `ConditionNodeMisuse` by `at`.
"""
struct Reads{NT<:NamedTuple}
    prefixes::Tuple{Vararg{String}}
    selectors::NT
end

# Design: §9.5, §14.7.
# `series` takes a read set, a trim problem holds one, and `at` mounts one below
# the root.
"""
    reads(; selectors...) -> Reads

Return the [read set](@ref g-read-set) of the labeled
[selectors](@ref g-selector) given, which a service such as [`series`](@ref)
gathers.

A read set names each selector under a label, as in
`reads(speed = get_output("plant", :v))`. The labels are the names the gathered
`NamedTuple` carries, and the names a trim problem's residual function
destructures. The order is the one written here, as everywhere a `NamedTuple`
passes between the author and the framework.

See [`Reads`](@ref) for what takes a read set. A value that is not a selector is
refused as `ReadSetMisuse`. The service that takes the set resolves each
selector, and refuses a selector whose path names no
[component](@ref g-component) as `PathResolution`, and any other selector that
does not resolve as `ReadResolution`. For the read set of a
[device](@ref g-device)'s output side, see the [binding](@ref g-binding) method
of `reads`.
"""
reads(; selectors...) = _reads(NamedTuple(selectors))

function _reads(selectors::NamedTuple)
    for (label, selector) in pairs(selectors)
        selector isa ReadSelector || throw(DiagnosticError(ReadSetMisuse(
            observed = typeof(selector), reason = :not_a_selector, label = label,
            in_hand = Symbol[nameof(typeof(v)) for v in values(selectors)
                             if v isa ReadSelector])))
    end
    Reads((), selectors)
end

# --- the compiled reader (§14.4) ------------------------------------------------
# One entry per selector, its leaf type in the entry's *type*, so the gather is
# a tuple walk the compiler unrolls: no dictionary, no address arithmetic and no
# branch survives resolution. The four entry kinds are the four homes a read can
# come from — the flat state buffer, the derivative buffer beside it, a
# component's own `s` or `m` store, and the signal table. A buffer or table
# entry holds the location its address resolved to (`_location`): `P` and the
# offset of the sub-value read there, or its own cell address, so the read
# gathers that sub-value's leaves alone. A store entry keeps its chain `C`,
# which `walk_steps` runs on the store's field, the empty chain reading it whole.

struct StateRead{P}
    offset::Int
end

struct DerivRead{P}
    offset::Int
end

# `K` is the store's letter, `:s` or `:m`, as on conditions.jl's `StoreWrite`.
struct StoreRead{K,S,F,C}
    ci::Int
end

struct CellRead{A}
    addr::A
end

@inline _read(entry::StateRead{P}, exec::Executor) where {P} = reconstruct(P, exec.xbuf, entry.offset)
@inline _read(entry::DerivRead{P}, exec::Executor) where {P} = reconstruct(P, exec.ẋbuf, entry.offset)
# The `s` and `m` stores are held by component index in a `Vector{Any}` — one
# store type per component type, not per model — so the baked store type is what
# keeps the read inferable. The assertion goes on the *reference*: asserting
# the dereferenced value instead leaves the `[]` a dynamic call, which boxes.
@inline _read(entry::StoreRead{K,S,F,C}, exec::Executor) where {K,S<:NamedTuple,F,C} =
    walk_steps(getfield((_stores(exec, K)[entry.ci]::Base.RefValue{S})[], F), Val(C))
# A bare store, its field `F` the letter, is read whole before the chain (D-438).
@inline _read(entry::StoreRead{K,S,F,C}, exec::Executor) where {K,S,F,C} =
    walk_steps((_stores(exec, K)[entry.ci]::Base.RefValue{S})[], Val(C))
# The executor's stores of the letter `K`, a constant once `K` is in the type.
@inline _stores(exec::Executor, K::Symbol) = K === :s ? exec.sstores : exec.mstores
# The signal table's read is store-level, so every gather over a table shares it.
@inline _read(entry::CellRead, store::StoreBundle) = gather_cell(store, entry.addr)
@inline _read(entry::CellRead, exec::Executor) = _read(entry, exec.store)

"""
One compiled read set (§14.4): the labels as a type parameter, the resolved
entries as a tuple carrying their leaf types. `gather_reads(reader, executor)` is the
gather twin of `apply!` — a stack-only NamedTuple per evaluation, type-stable
and allocation-free for scalar and `SVector` leaves, which is what lets a
service's per-iteration read cost nothing beyond the sweep it follows.

A reader is compiled at one activation and resolves against an executor at that
activation: store selectors reach live stores (§14.4's source rule), and the
executor is the only live-store holder here. That activation is `T`, the first
type parameter — the entries bake offsets, store types and cell addresses that
are one activation's, so the pairing is dispatch and a mismatch is the
internal-invariant refusal build.jl raises (§14.4) rather than a silent read of
another cell's slot.
"""
struct Reader{T,L,E<:Tuple}
    entries::E
end

Reader{T,L}(entries::E) where {T,L,E<:Tuple} = Reader{T,L,E}(entries)

@inline gather_reads(reader::Reader{T,L}, exec::Executor{T}) where {T,L} =
    NamedTuple{L}(_read_entries(reader.entries, exec))

gather_reads(::Reader{T}, ::Executor{S}) where {T,S} = _activation_mismatch("reader", T, S)

# One `_read` per entry over an executor or a snapshot's store, shared with
# dataplane.jl's `gather_reads` over a snapshot. A read set can name 32 or more
# labels, so the walk is an unrolled tuple rather than a `map` (store.jl's
# `_unrolled_tuple`).
@generated _read_entries(entries::Tuple, source) =
    _unrolled_tuple(i -> :(_read(entries[$i], source)), fieldcount(entries))

# --- resolution (§14.4, §13.1) --------------------------------------------------

"""
    _compile_reads(read_set::Reads, build::Build, T = Float64; source = :executor) → Reader

Resolve a declared read set against a build and compile it, validating every
selector in §13.1's collecting form — full list, violations collected, one
`DiagnosticError`. Schema is the authority on *may you read this, at what type*, and
the activation's layout supplies the source: an `xbuf` offset for a continuous
state field, the `ẋbuf` offset beside it for its derivative, a component index
for a discrete `s`, a cell address for a port, a root input or a root-exported
face. `source` is what the reader will run over: `:executor`, live stores, or
`:table`, a signal table alone, under which a store selector is refused
(§14.4's source rule).

The standalone entry point is internal, because a read set is only ever
compiled inside a client. The sites are trim, linearization, attach and the
series, each surfacing the collected list its own way: `trim!` splices it into
its own throw beside the problem's `TrimProblemInvalid` values (§14.8),
`linearize` beside the tap set's own `TapResolution` values (§14.10), and
`attach!` throws it whole, for a table source (§11.2), as `series` does, a table
source over the log (§11.2, D-407). That is why the collecting
pass is factored apart from the throw. The violations are `ReadResolution`
values at every site — the kind is the read's own, and it is the *site* that
decides where they surface (§13.2, Appendix C, D-406).
"""
function _compile_reads(@nospecialize(read_set::Reads), build::Build, ::Type{T} = Float64;
                        source::Symbol = :executor) where {T}
    reader, diags = _resolve_reads(read_set, build, T; source)
    isempty(diags) || throw(DiagnosticError(diags))
    reader
end

# A bare NamedTuple of selectors is the §14.2 misuse in the read side: the
# same slip, the same directive, and not a `MethodError`.
_compile_reads(other, ::Build, ::Type = Float64) = throw(DiagnosticError(
    ReadSetMisuse(observed = typeof(other), reason = :not_a_read_set)))

"""
The collecting half of `_compile_reads`, shared with the services that own their
own setup diagnostic (§14.8): returns the compiled reader and the violation
list, the reader being `nothing` when anything failed. It takes the same
`source`. The mount step runs first, and the resolvers read what it rebased
(§14.9, D-277).
"""
function _resolve_reads(@nospecialize(read_set::Reads), build::Build, ::Type{T};
                        source::Symbol = :executor) where {T}
    entries, diags = _resolve_entries(_labeled(read_set.selectors), read_set.prefixes, build, T, source)
    (isempty(diags) ? Reader{T,keys(read_set.selectors)}(Tuple(entries)) : nothing, diags)
end

# A read set's labeled selectors as `(label, selector)` pairs in a plain vector:
# iterating `pairs` of the `NamedTuple` would compile once per label set (D-407).
_labeled(@nospecialize(selectors::NamedTuple)) =
    Any[(label, getfield(selectors, label)) for label in keys(selectors)]

# The loop every reader of the family shares, the compiled reader's and the
# evaluation by hand's (D-488): the mount chain walked once, then each labeled
# selector rebased, held to the source rule and resolved, in the authored order.
# `labeled` yields `(label, selector)` pairs, a lone selector's label `nothing`.
# `source` is what the entries will be read from: `:executor`, a service's live
# stores; `:table`, a signal table alone, which refuses a store selector; or
# `:model`, a model at rest, whose `ẋ` buffer holds no derivative of its state.
Base.@nospecializeinfer function _resolve_entries(@nospecialize(labeled), prefixes::Tuple{Vararg{String}}, build::Build,
                          ::Type{T}, source::Symbol) where {T}
    act = activation(build, T)
    diags = Diagnostic[]
    entries = Any[]
    mount_point = _mount(prefixes, build, diags)
    mount_point === nothing && return (entries, diags)
    for (label, authored) in labeled
        read = _rebase(authored, label, mount_point..., build, diags)
        read === nothing && continue
        # §14.4's source rule: a table source holds no stores (§11.2), so a
        # store selector is refused before any state resolution.
        if source === :table && read.selector isa StoreSelector
            push!(diags, _reader_violation(read, :store_selector;
                                           declares = _store_family(read.selector)))
            continue
        end
        entry = _resolve_selector(read.selector, read, build, act, diags)
        entry === nothing && continue
        # A model at rest refuses the derivative it does not hold, once the read
        # resolved, so a wrong address keeps its own reason (D-488).
        if source === :model && read.selector isa GetDeriv
            push!(diags, _reader_violation(read, :deriv_at_rest))
            continue
        end
        push!(entries, entry)
    end
    (entries, diags)
end

# --- the mount step (§14.9, D-277) ----------------------------------------------
# §14.3's flattening on the read side. The chain a read set carries is walked
# here, and every selector is rebased into the root-authored selector it
# denotes, so the resolvers and linearization's seeding see root-authored
# selectors only. The mount step answers where a selector reads and owns the
# face-level checks; the resolvers answer what is declared there.

"""
One read after §14.3's flattening on the read side: the selector rebased to
the root with its leaf parsed or matched, beside the selector as authored
and the mount it was authored at, which is what a refusal spells (D-277).
"""
struct MountedRead
    label::Union{Nothing,Symbol}  # `nothing` for a lone selector (D-488)
    authored::ReadSelector   # as written
    mount::String            # the joined mount path; "" at the root
    selector::ReadSelector   # root-authored: the path joined, the face resolved
    face::Union{Nothing,Symbol}  # the face a face selector matched; `nothing` for a path selector
    head::Union{Nothing,Symbol}  # the field, port or root input the read names; `nothing` headless
    steps::Vector{AccessStep}  # the leaf's steps after the head
end

"""
    _mount(prefixes, build, diags) → (mount, level) | nothing

Walk a read set's mount chain from the root, each prefix from the level the
previous one reached (§13.3): the joined mount path and the component at it,
or `nothing` when the chain fails, the chain being the one offender, reported
once. `_rebase` then rebases each selector there, the one place a leaf address
is parsed or matched. Its callers run it read by read, each read resolved
before the next is rebased, so the collected list keeps the authored order
(§13.1); a selector that fails is skipped and the others go on.
"""
function _mount(prefixes::Tuple{Vararg{String}}, build::Build, diags::Vector{Diagnostic})
    mount, level, description = "", first(build.structure.levels).instance, ""
    for (i, prefix) in enumerate(prefixes)
        description = (i == 1 ? "the read set" : description * " →") * " at(\"$prefix\")"
        level = resolve_authored(description, mount, level, prefix, build.structure, diags)
        level === nothing && return nothing
        mount = _join(mount, prefix)
    end
    (mount, level)
end

# A path below the mount; the empty path names the mount level itself.
_mounted_path(mount::String, path::String) = isempty(path) ? mount : _join(mount, path)

# A path selector: its path is walked from the mount level (§13.3), the walk
# owning the unknown-segment refusal, and its address is parsed. The rebased selector is the same kind at the joined path, the leaf
# address as authored. A headless address takes its head here where the
# declaration it reads is bare (D-437, D-438), so every later step reads a name.
function _rebase(authored::Union{GetState,GetDeriv,GetMode,GetOutput}, label::Union{Nothing,Symbol},
                 mount::String, level, build::Build, diags::Vector{Diagnostic})
    description = (label === nothing ? "the read " : "the read labeled `$label`, ") * _spell(authored) *
                  (isempty(mount) ? "" : ", mounted at `$mount`")
    resolve_authored(description, mount, level, authored.path, build.structure, diags) === nothing &&
        return nothing
    parsed = parse_leaf(authored.leaf)
    parsed isa LeafRefusal &&
        return (push!(diags, _leaf_violation(label, authored, mount, parsed)); nothing)
    head, steps = parsed
    selector = typeof(authored)(_mounted_path(mount, authored.path), authored.leaf)
    shape = head === nothing ? _read_shape(selector, build) : nothing
    if shape !== nothing
        declared, letter, reason, declares, candidates = shape
        head = _supplied_head(declared, letter)
        head === nothing &&
            return (push!(diags, _reader_violation(label, authored, mount, reason;
                                                   declares = declares, candidates = candidates));
                    nothing)
    end
    MountedRead(label, authored, mount, selector, nothing, head, steps)
end

# What a headless path selector's head depends on (D-437, D-438): the declaration
# it reads, its letter, and the shape refusal with the names in hand. `nothing`
# where the resolver refuses the read first, at an assembly or for a discrete
# component's derivative.
function _read_shape(selector::GetState, build::Build)
    ci = findfirst(component -> component.path == selector.path, build.structure.components)
    ci === nothing && return nothing
    tier = build.structure.components[ci].tier
    declared = state_decls(activation(build, Float64).decls[ci], tier)
    letter = tier === CONTINUOUS ? default_name(x_init) : default_name(s_init)
    (declared, letter, :store_shape, :state_field, _store_names(declared, letter))
end

function _read_shape(selector::GetDeriv, build::Build)
    ci = findfirst(component -> component.path == selector.path, build.structure.components)
    (ci === nothing || build.structure.components[ci].tier !== CONTINUOUS) && return nothing
    declared = activation(build, Float64).decls[ci].x
    letter = default_name(x_init)
    (declared, letter, :store_shape, :state_field, _store_names(declared, letter))
end

# A component with no modes has `nothing` declared, so a headless address there
# is the shape's refusal with no names (D-438, D-490).
function _read_shape(selector::GetMode, build::Build)
    ci = findfirst(component -> component.path == selector.path, build.structure.components)
    ci === nothing && return nothing
    declared = m_init(build.structure.components[ci].instance)
    letter = default_name(m_init)
    (declared, letter, :store_shape, :mode_field, _store_names(declared, letter))
end

function _read_shape(selector::GetOutput, build::Build)
    ci = findfirst(component -> component.path == selector.path, build.structure.components)
    ci === nothing && return nothing
    (activation(build, Float64).decls[ci].outs, default_name(y_types), :port_shape, :output_port,
     _ports(build.outputs.components[ci]))
end

# `get_input_face` names an input face of the mount level and follows the export
# chain to the root input it lands on, the matched steps after that input's
# name (§14.9, D-277). A face fed by a component is refused with the producer,
# as a condition's `u` entry is (§14.2).
function _rebase(authored::GetInputFace, label::Union{Nothing,Symbol}, mount::String, level,
                 build::Build, diags::Vector{Diagnostic})
    structure, decls = build.structure, activation(build, Float64).decls
    faces = _input_faces_at(structure, decls, mount)
    ci = findfirst(component -> component.path == mount, structure.components)
    leaf = _face_leaf(authored, label, mount, ci === nothing ? nothing : decls[ci].ins,
                      default_name(u_types), :input_face, faces, diags)
    leaf === nothing && return nothing
    matched = match_leaf(leaf, faces)
    if matched isa LeafRefusal
        push!(diags, _leaf_violation(label, authored, mount, matched;
                                     field = _field(authored, faces)))
        return nothing
    elseif matched === nothing
        push!(diags, _reader_violation(label, authored, mount,
                                       isempty(mount) ? :unknown_root_input : :no_input_face;
                                       field = _field(authored, faces), candidates = faces))
        return nothing
    end
    face, steps = matched
    producer = _face_producer(structure, decls, mount, face)
    isempty(first(producer)) ||
        return (push!(diags, _reader_violation(label, authored, mount, :internally_wired;
                                               field = face, producer = producer)); nothing)
    MountedRead(label, authored, mount, GetInputFace(last(producer)), face, last(producer), steps)
end

# `get_output_face` names an output face of the mount level and reads its producer's
# port (§14.9, D-277): an assembly's face through `terminal_producer`, whose
# answer is a primitive's port, and a primitive's own port directly. At an
# assembly root the faces are the root-exported ones, and at a primitive root
# its own ports, a bare one the port `y` (§8.6, D-437).
function _rebase(authored::GetOutputFace, label::Union{Nothing,Symbol}, mount::String, level,
                 build::Build, diags::Vector{Diagnostic})
    structure = build.structure
    ci = findfirst(component -> component.path == mount, structure.components)
    faces = ci === nothing ? _exported_faces(structure, mount) :
                             _ports(build.outputs.components[ci])
    leaf = _face_leaf(authored, label, mount,
                      ci === nothing ? nothing : activation(build, Float64).decls[ci].outs,
                      default_name(y_types), :output_port, faces, diags)
    leaf === nothing && return nothing
    matched = match_leaf(leaf, faces)
    if matched isa LeafRefusal
        push!(diags, _leaf_violation(label, authored, mount, matched;
                                     field = _field(authored, faces)))
        return nothing
    elseif matched === nothing
        inputs = _input_faces_at(structure, activation(build, Float64).decls, mount)
        push!(diags, match_face(authored.leaf, inputs) === nothing ?
                     _reader_violation(label, authored, mount, :unknown_output_face;
                                       field = _field(authored, faces), candidates = faces) :
                     _reader_violation(label, authored, mount, :input_face_not_output;
                                       field = _field(authored, inputs)))
        return nothing
    end
    face, steps = matched
    producer = ci === nothing ? terminal_producer(structure, (mount, face)) : (mount, face)
    MountedRead(label, authored, mount, GetOutput(first(producer), last(producer)), face,
                last(producer), steps)
end

# A face selector's address with its head: as authored where it has one, and
# where it is headless the default face `letter` of the primitive level's bare
# `contract` (D-437). A headless address at a named contract, or at an assembly,
# whose `contract` is `nothing`, is the shape's refusal, the faces in hand.
function _face_leaf(authored::Union{GetInputFace,GetOutputFace}, label::Union{Nothing,Symbol}, mount::String, contract,
                    letter::Symbol, declares::Symbol, faces, diags::Vector{Diagnostic})
    _headless(authored.leaf) || return authored.leaf
    head = contract === nothing ? nothing : _supplied_head(contract, letter)
    head === nothing || return string(head, authored.leaf)
    push!(diags, _reader_violation(label, authored, mount, :port_shape;
                                   declares = contract === nothing ? :assembly_face : declares,
                                   candidates = faces))
    nothing
end

# The output faces the assembly at `path` exports, the names a `get_output_face` may
# take there, off its row's wires; at the root, the root-exported faces.
function _exported_faces(structure::Structure, path::String)
    row = _level_index(structure, path)
    row === nothing ? Symbol[] : _boundary_outputs(structure.levels[row])
end

# The export chain's lookup, shared by the mount step's `get_input_face` rebase and a
# condition's `u` entry (conditions.jl, D-277), each side pushing its own kind.
# The chain is `terminal_producer` over the declared wires, total at every
# level (§9.2, D-207, D-315).

# The input faces of the level at `path`: the root inputs at the root, a
# primitive's declared ones, and an assembly's the boundary inputs of its row.
function _input_faces_at(structure::Structure, decls::Vector{Decls}, path::String)
    isempty(path) && return structure.root_inputs
    ci = findfirst(entry -> entry.path == path, structure.components)
    ci === nothing || return Symbol[keys(keyed_ins(decls[ci]))...]
    row = _level_index(structure, path)
    row === nothing ? Symbol[] : _boundary_inputs(structure.levels[row])
end

# The producer the input face `face` of the level at `path` lands on, `("", root
# input)` when the chain reaches the root, or `nothing` when the level has no
# such face.
_face_producer(structure::Structure, decls::Vector{Decls}, path::String, face::Symbol) =
    face in _input_faces_at(structure, decls, path) ? terminal_producer(structure, (path, face)) :
                                                      nothing

# --- the resolvers (§14.4) ------------------------------------------------------

# The component a path-addressed read names. The mount step walked its path from
# the mount level (§13.3, D-277), and the walk owns the unknown-segment refusal
# and its candidates. What stays here is
# `_component`'s residue, one case over — a level the walk admitted that owns
# no state of its own.
function _read_component(read::MountedRead, structure::Structure, diags::Vector{Diagnostic})
    ci = findfirst(component -> component.path == read.selector.path, structure.components)
    ci === nothing || return ci
    push!(diags, _reader_violation(read, :assembly_path))
    nothing
end

# One `ReadResolution` off a read, describing the read as authored (D-277): the
# label, the selector and its mount make a collected list readable, and the path
# below the mount and the leaf address are the authored selector's. `field` is a
# face selector's matched face and a path selector's head; each arm adds what it
# observed.
_reader_violation(read::MountedRead, reason::Symbol; kw...) =
    _reader_violation(read.label, read.authored, read.mount, reason;
                      field = read.face === nothing ? read.head : read.face, kw...)

# The mount step's form, before the selector is rebased: a path selector's path
# below the mount, a face selector's the mount level itself.
_reader_violation(label::Union{Nothing,Symbol}, authored, mount::String, reason::Symbol; kw...) =
    ReadResolution(; label = label, selector = _spell(authored), reason = reason,
                   mount = mount, path = _mounted_path(mount, _selpath(authored)),
                   leaf = _leaf_string(authored), kw...)

# A step the leaf address cannot take, with what `resolve_leaf` or `parse_leaf`
# had in hand (§14.4, D-276). A face selector passes its matched face.
_leaf_violation(label::Union{Nothing,Symbol}, authored, mount::String, refusal::LeafRefusal; kw...) =
    _reader_violation(label, authored, mount, refusal.reason; step = refusal.step,
                      declared = refusal.declared, candidates = refusal.candidates, kw...)

_leaf_violation(read::MountedRead, refusal::LeafRefusal) =
    _reader_violation(read, refusal.reason; step = refusal.step,
                      declared = refusal.declared, candidates = refusal.candidates)

_selpath(selector::Union{GetState,GetDeriv,GetMode,GetOutput}) = selector.path

# The family a store selector reads, a refusal's `declares`.
_store_family(::Union{GetState,GetDeriv}) = :state_field
_store_family(::GetMode) = :mode_field
_selpath(::Union{GetInputFace,GetOutputFace}) = ""  # COV_EXCL_LINE

# A face selector's head is matched against the faces it may name (§14.4,
# D-276): the face its address names, or the whole address where none matches.
_field(selector::Union{GetInputFace,GetOutputFace}, faces) =
    something(match_face(selector.leaf, faces), Symbol(selector.leaf))

# The chain the read's steps resolve to under the declared type `P`, or
# `nothing` with the refusal collected. The schema's types decide everything (§14.4).
function _leaf_chain(read::MountedRead, ::Type{P}, diags::Vector{Diagnostic}) where {P}
    resolved = resolve_leaf(P, read.steps)
    resolved isa LeafRefusal || return first(resolved)
    push!(diags, _leaf_violation(read, resolved))
    nothing
end

# A store's names in hand: a named store's fields, its letter for a bare one,
# none for `nothing` (D-438).
_store_names(declared, letter::Symbol) = Symbol[keys(_keyed(declared, letter))...]


# The declared type a store read's head lands on, or `nothing` where the store
# has no such field.
function _store_field_type(declared, head::Symbol, letter::Symbol)
    fields = _keyed(declared, letter)
    haskey(fields, head) ? typeof(fields[head]) : nothing
end

# The names in hand are a fresh vector the payload is free to hold, the
# `Outputs`' row concatenated by `_ports` or a store's names (D-253).
_undeclared_violation(read::MountedRead, declares::Symbol, declared::Vector{Symbol}) =
    _reader_violation(read, :undeclared; declares = declares, candidates = declared)

# A store read's head looked up in `declared`, the store of the letter `letter`,
# and its steps resolved, for `get_state`, `get_deriv` and `get_mode` alike: the
# field's type and the chain, or `nothing` with the refusal collected, an unknown
# head `:undeclared` under the family `declares`.
function _store_leaf(read::MountedRead, declared, letter::Symbol, declares::Symbol,
                     diags::Vector{Diagnostic})
    field_type = _store_field_type(declared, read.head, letter)
    field_type === nothing &&
        return (push!(diags, _undeclared_violation(read, declares, _store_names(declared, letter)));
                nothing)
    chain = _leaf_chain(read, field_type, diags)
    chain === nothing ? nothing : (field_type, chain)
end

function _resolve_selector(selector::GetState, read::MountedRead, build::Build,
                           act::Activation, diags::Vector{Diagnostic})
    ci = _read_component(read, build.structure, diags)
    ci === nothing && return nothing
    decl, tier = act.decls[ci], build.structure.components[ci].tier
    letter = tier === CONTINUOUS ? default_name(x_init) : default_name(s_init)
    # A continuous field is flat, a scalar or an `SArray` (§7.1), so a `.name`
    # step falls out of the walk as `:no_such_field`. A discrete `s` field is any
    # isbits value and takes the full chain (§14.4, D-276).
    resolved = _store_leaf(read, state_decls(decl, tier), letter, :state_field, diags)
    resolved === nothing && return nothing
    tier === CONTINUOUS || return StoreRead{:s,typeof(decl.s),read.head,last(resolved)}(ci)
    sub_type, offset = _state_location(decl, act.layout, ci, (read.head, last(resolved)...))
    StateRead{sub_type}(offset)
end

# A state leaf's location in the flat buffer: the component's block, then the
# leaves its `x` lays out before the sub-value, a bare `x` keyed by its letter
# (§7.1, D-438). `ẋ` has `x`'s shape (§7.1), so a derivative sits at the same
# offset in the other buffer.
_state_location(decl::Decls, layout::Layout, ci::Int, chain::Tuple) =
    _location(first(layout.xblocks[ci]) - 1, typeof(_keyed(decl.x, default_name(x_init))), chain)

# A mode is read as a discrete `s` field is, from its component's own store,
# whose type is `m_init`'s on every activation (§7.3, D-490). A component with no
# modes declares `nothing`, so any head is `:undeclared` with no candidates.
function _resolve_selector(selector::GetMode, read::MountedRead, build::Build,
                           act::Activation, diags::Vector{Diagnostic})
    ci = _read_component(read, build.structure, diags)
    ci === nothing && return nothing
    declared = m_init(build.structure.components[ci].instance)
    resolved = _store_leaf(read, declared, default_name(m_init), :mode_field, diags)
    resolved === nothing && return nothing
    StoreRead{:m,typeof(declared),read.head,last(resolved)}(ci)
end

function _resolve_selector(selector::GetDeriv, read::MountedRead, build::Build,
                           act::Activation, diags::Vector{Diagnostic})
    ci = _read_component(read, build.structure, diags)
    ci === nothing && return nothing
    decl, tier = act.decls[ci], build.structure.components[ci].tier
    if tier !== CONTINUOUS
        push!(diags, _reader_violation(read, :discrete_deriv))
        return nothing
    end
    resolved = _store_leaf(read, decl.x, default_name(x_init), :state_field, diags)
    resolved === nothing && return nothing
    sub_type, offset = _state_location(decl, act.layout, ci, (read.head, last(resolved)...))
    DerivRead{sub_type}(offset)
end

function _resolve_selector(selector::GetOutput, read::MountedRead, build::Build,
                           act::Activation, diags::Vector{Diagnostic})
    ci = _read_component(read, build.structure, diags)
    ci === nothing && return nothing
    decl = act.decls[ci]
    ports = _ports(build.outputs.components[ci])
    head = read.head
    if !(head in ports)
        # An input port holds no cell, so the refusal names what feeds it (D-488).
        producer = _face_producer(build.structure, act.decls, selector.path, head)
        push!(diags, producer === nothing ? _undeclared_violation(read, :output_port, ports) :
                     _reader_violation(read, :input_port_not_output; producer = producer))
        return nothing
    end
    # The port's *type* is the activation's, a type being no name list (D-253).
    chain = _leaf_chain(read, keyed_outs(decl)[head], diags)
    chain === nothing && return nothing
    CellRead(_location(act.layout.addr[(selector.path, head)], chain))
end

# The mount step matched the face and followed its chain, so the head is a root
# input and what is left is the address's steps against its cell.
function _resolve_selector(::GetInputFace, read::MountedRead, build::Build,
                           act::Activation, diags::Vector{Diagnostic})
    addr = act.layout.addr[("", read.head)]
    chain = _leaf_chain(read, _port_type(addr), diags)
    chain === nothing && return nothing
    CellRead(_location(addr, chain))
end

# --- reads evaluated by hand (§14.4, D-488) -----------------------------------
# `gather` on a source evaluates its reads now. It resolves them through the
# loop above and builds no `Reader`: each entry's value is read at its home, at
# the location its address resolved to, and a store's chain is walked as data,
# so a new address compiles no reader.

# The value an entry reads at its home: the sub-value at its location in the
# state buffer or a cell, or an `s` or `m` store's field with its chain walked.
# A snapshot's holder is its store, which serves cells alone.
_home_value(@nospecialize(entry::StateRead), exec::Executor) =
    reconstruct(first(typeof(entry).parameters), exec.xbuf, entry.offset)
function _home_value(@nospecialize(entry::StoreRead), exec::Executor)
    K, S, F, C = typeof(entry).parameters
    stored = _stores(exec, K)[entry.ci][]
    _walk_data(S <: NamedTuple ? getfield(stored, F) : stored, C)
end
_home_value(@nospecialize(entry::CellRead), exec::Executor) = gather_cell(exec.store, entry.addr)
_home_value(@nospecialize(entry::CellRead), store::StoreBundle) = gather_cell(store, entry.addr)

# A resolved chain run on a value as data, the dynamic twin of `walk_steps`.
function _walk_data(@nospecialize(value), chain::Tuple)
    for step in chain
        value = step isa Symbol ? getfield(value, step) : value[step...]
    end
    value
end

"""
    gather_labeled(labeled, prefixes, build, T, source, holder) → (read_values, diags)

Evaluate labeled selectors now on `holder`, an executor or a snapshot's store,
through `_resolve_entries` for `source` (D-488). The values come in the authored
order, and are empty when anything was refused.
"""
Base.@nospecializeinfer function gather_labeled(@nospecialize(labeled), prefixes::Tuple{Vararg{String}},
                                                build::Build, ::Type{T}, source::Symbol, holder) where {T}
    entries, diags = _resolve_entries(labeled, prefixes, build, T, source)
    isempty(diags) || return (Any[], diags)
    (Any[_home_value(entry, holder) for entry in entries], diags)
end

# One selector, refused alone; a read set, its refusals collected and its values
# labeled as it labels them (D-488).
function gather_selector(selector::ReadSelector, build::Build, ::Type{T}, source::Symbol, holder) where {T}
    read_values, diags = gather_labeled(((nothing, selector),), (), build, T, source, holder)
    isempty(diags) || throw(DiagnosticError(only(diags)))
    only(read_values)
end
Base.@nospecializeinfer function gather_read_set(@nospecialize(read_set::Reads), build::Build, ::Type{T},
                                                 source::Symbol, holder) where {T}
    read_values, diags = gather_labeled(_labeled(read_set.selectors), read_set.prefixes, build, T, source, holder)
    isempty(diags) || throw(DiagnosticError(diags))
    NamedTuple{keys(read_set.selectors)}(Tuple(read_values))
end

# What `gather` on a source refuses as no selector and no read set, a bare
# `NamedTuple` of selectors among them, as `series` does (D-407).
_not_a_read_set(@nospecialize(other)) = throw(DiagnosticError(
    ReadSetMisuse(observed = typeof(other), reason = :not_a_read_set)))

# The value read `signal` (§11.2, D-488): the cell the table holds at `path`
# under `name`, looked up exactly among the layout's names there, or a bare
# output's face `y` where the name is left out (D-437). A value read takes no
# leaf address, so a name holding a dot is one name, and a string is that name,
# never parsed; the refusal spells the call with the name as given. A path
# naming no component is `PathResolution`; every other miss is a
# `ReadResolution` with no label, an input's name refused with what feeds it.
function signal_addr(build::Build, layout::Layout, path::String, name::Union{Nothing,Symbol,AbstractString})
    refuse_path(:signal, layout.component_paths, path)
    signal_names = sort!(Symbol[last(key) for key in keys(layout.addr) if first(key) == path])
    signal_name = name === nothing ? nothing : Symbol(name)
    refusal(reason; kw...) = throw(DiagnosticError(ReadResolution(;
        selector = "signal(\"$path\"$(name === nothing ? "" : ", $(repr(name))"))", reason = reason,
        path = path, field = signal_name, kw...)))
    if name === nothing
        is_primitive = any(entry -> entry.path == path, build.structure.components)
        path in layout.bare_outputs ||
            refusal(:port_shape; declares = is_primitive ? :signal : :assembly_face,
                    candidates = signal_names)
        return layout.addr[(path, default_name(y_types))]
    end
    signal_name in signal_names && return layout.addr[(path, signal_name)]
    producer = _face_producer(build.structure, activation(build, Float64).decls, path, signal_name)
    producer === nothing && refusal(:undeclared; declares = :signal, candidates = signal_names)
    refusal(:input_port_not_output; producer = producer)
end
