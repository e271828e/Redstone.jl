# The read-selector family, the declared read set and the compiled reader
# (§11.2, §13.1, §14.4, §14.7, D-276). The reader gathers one read set over an
# executor, or over a snapshot's table through dataplane.jl's `gather_reads`.
# It sits before the data plane, which takes these selectors as its vocabulary.

# --- the selector family (§14.4), closed --------------------------------------

# Design: §4.2, §5.2, §8.3, §11.2, §14.4, Appendix B, D-276, D-406, D-517.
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

# Design: §11.2, §14.4, §14.9, Appendix B, D-276, D-277, D-517.
"""
    GetOutput

The [selector](@ref g-selector) that reads one leaf of an output of a
[primitive](@ref g-primitive) or an [assembly](@ref g-assembly).

[`get_output`](@ref) returns it, and [`reads`](@ref) labels it in a
[read set](@ref g-read-set). A selector holds its address as authored. A reader
parses and checks the address when it resolves the selector.

`GetOutput` resolves against the [signal table](@ref g-signal-table) or a
published [snapshot](@ref g-snapshot) alike. With the empty path it is an
[integration read](@ref g-inspection-read), and with any other path an
[inspection read](@ref g-inspection-read). For an input, see
[`GetInput`](@ref).
"""
struct GetOutput
    path::String
    leaf::Union{Symbol,String}
end

# Design: §14.4, §14.9, Appendix B, D-276, D-516, D-517.
"""
    GetInput

The [selector](@ref g-selector) that reads one leaf of an input from the cell
that feeds it.

The input is a [primitive](@ref g-primitive)'s port or an
[assembly](@ref g-assembly)'s face. [`get_input`](@ref) returns the selector,
and [`reads`](@ref) labels it in a [read set](@ref g-read-set). A selector holds
its address as authored. A reader parses and checks the address when it
resolves the selector.

`GetInput` resolves against the [signal table](@ref g-signal-table) or a
published [snapshot](@ref g-snapshot) alike. With the empty path it is an
[integration read](@ref g-inspection-read), and with any other path an
[inspection read](@ref g-inspection-read).
"""
struct GetInput
    path::String
    leaf::Union{Symbol,String}
end

const ReadSelector = Union{GetState,GetDeriv,GetMode,GetInput,GetOutput}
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

# Examples

```jldoctest
julia> import Redstone: Group, Simulation, gather, get_state

julia> import Redstone.Library: Integrator

julia> root = Group((; integrator = Integrator(; x0 = [1.0, 2.0]));
                    input_wires = "rate" => "integrator/u");

julia> sim = Simulation(root; Δt_frame = 1//10);

julia> gather(sim, get_state("integrator", "[2]"))
2.0
```

See also [`get_deriv`](@ref), [`get_mode`](@ref), [`get_input`](@ref),
[`get_output`](@ref).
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

See also [`get_input`](@ref), [`get_output`](@ref).
"""
get_deriv(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") =
    GetDeriv(String(path), _authored_leaf(leaf))

# Design: §7.3, §14.4, §14.7, §14.10, D-276, D-406, D-438, D-490.
"""
    get_mode(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") -> GetMode

Return a [selector](@ref g-selector) that reads one leaf of a
[component](@ref g-component)'s modes.

`path` names the component, and `leaf` is a [leaf address](@ref g-leaf-address)
that starts with the mode's name, as in `get_mode("engine", :phase)`. A bare
`Symbol` is the short form of a plain name. A mode is an isbits value, so the
address takes `.name` and index steps into it. A selector is labeled in a
[read set](@ref g-read-set) built with [`reads`](@ref).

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

# Design: §11.2, §14.4, §14.9, D-276, D-277, D-437, D-517.
"""
    get_output(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") -> GetOutput

Return a [selector](@ref g-selector) that reads one leaf of an output of a
[primitive](@ref g-primitive) or an [assembly](@ref g-assembly).

`path` names the level, and the empty path names the level the
[read set](@ref g-read-set) stands at, the root or the level [`at`](@ref) mounts
it at. At a primitive the outputs are its [ports](@ref g-port). At an assembly
they are its output [faces](@ref g-face), each read at the port that produces
it. `leaf` is a [leaf address](@ref g-leaf-address) that starts with the
output's name, as in `get_output("plant", "pose.q[2]")`. A selector is labeled
in a read set built with [`reads`](@ref).

A [port declared bare](@ref g-bare-contract) is the port `y`, which an address
may leave out. `get_output("integrator")` reads it whole, and
`get_output("integrator", "[2]")` reads one component of an `SVector` port.

`get_output` resolves against the [signal table](@ref g-signal-table) or a
published [snapshot](@ref g-snapshot) alike. With the empty path it is an
[integration read](@ref g-inspection-read). The name it reads keeps its meaning
when the component behind it is replaced. With any other path it is an
[inspection read](@ref g-inspection-read).

A name that is no output of the level, or a step the output's type cannot take,
is refused as `ReadResolution`. So is an address that leaves the name out at an
assembly or where the ports are named. A name that is an input of the level is
refused with the [`get_input`](@ref) that reads it.

See also [`get_input`](@ref), [`get_state`](@ref).
"""
get_output(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") =
    GetOutput(String(path), _authored_leaf(leaf))

# Design: §14.4, §14.9, §14.10, D-276, D-277, D-437, D-516, D-517.
"""
    get_input(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") -> GetInput

Return a [selector](@ref g-selector) that reads one leaf of an input from the
cell that feeds it.

`path` names the level, a [primitive](@ref g-primitive) or an
[assembly](@ref g-assembly), and the empty path names the level the
[read set](@ref g-read-set) stands at. Unmounted, that level is the root, and
its inputs are [root inputs](@ref g-root-input). In a read set mounted with
[`at`](@ref), it is the mount level. At a primitive the inputs are its input
[ports](@ref g-port), and at an assembly its input [faces](@ref g-face). `leaf`
is a [leaf address](@ref g-leaf-address) that starts with the input's name. A
selector is labeled in a read set built with [`reads`](@ref).

The read follows the [export chain](@ref g-export-chain) to the cell it lands
on. That cell is the root input the input surfaces as, or the port of the
[component](@ref g-component) that feeds it. For an aircraft mounted at `wing`
whose `throttle` face the root exports as `wing_throttle`,
`at("wing", reads(t = get_input("", :throttle)))` reads `wing_throttle`, as
`get_input("wing", :throttle)` does.

At a primitive whose `u_types` is [bare](@ref g-bare-contract), the input `u`
may be left out. At such a root, `get_input("")` reads the whole input, and
`get_input("", ".field")` one field of it.

`get_input` resolves against the [signal table](@ref g-signal-table) or a
published [snapshot](@ref g-snapshot) alike. With the empty path it is an
[integration read](@ref g-inspection-read). The name it reads keeps its meaning
when the component behind it is replaced. With any other path it is an
[inspection read](@ref g-inspection-read).

A name that is no input of the level is refused as `ReadResolution`. So is a
name that is an output of the level, with the [`get_output`](@ref) that reads
it. In the `u` list of a
[tap set](@ref g-taps), which seeds the cell, an input a component feeds is
refused as `TapResolution`, since a seed goes into a root input alone.

See also [`get_output`](@ref), [`taps`](@ref).
"""
get_input(path::AbstractString, leaf::Union{Symbol,AbstractString} = "") =
    GetInput(String(path), _authored_leaf(leaf))

"""The call that builds `selector`, spelled as its author wrote it."""
_spell(selector::GetState) = "get_state(\"$(selector.path)\"$(_spell_leaf(selector.leaf)))"
_spell(selector::GetDeriv) = "get_deriv(\"$(selector.path)\"$(_spell_leaf(selector.leaf)))"
_spell(selector::GetMode) = "get_mode(\"$(selector.path)\"$(_spell_leaf(selector.leaf)))"
_spell_leaf(leaf) = isempty(String(leaf)) ? "" : ", $(repr(leaf))"
_spell(selector::GetInput) = "get_input(\"$(selector.path)\"$(_spell_leaf(selector.leaf)))"
_spell(selector::GetOutput) = "get_output(\"$(selector.path)\"$(_spell_leaf(selector.leaf)))"

_leaf_string(selector) = String(selector.leaf)

# --- the leaf address (§14.4, D-276) --------------------------------------------

# A step is a `Symbol` or an `Int` tuple so a resolved chain is a legal type
# parameter. A condition's tree position takes the same steps (conditions.jl).
const AccessStep = Union{Symbol,Tuple{Vararg{Int}}}

# Design: §14.4, D-276.
"""
One step a leaf address cannot take, with the type and the field names in hand
at that step.
"""
struct LeafRefusal
    reason::Symbol   # :leaf_syntax|:no_such_field|:not_indexable|
                     # :index_arity|:index_bounds
    step::String
    declared::Any
    candidates::Vector{Symbol}
end

LeafRefusal(reason::Symbol, step::AbstractString, declared = nothing) =
    LeafRefusal(reason, String(step), declared, Symbol[])

_step_string(name::Symbol) = ".$name"
_step_string(index::Tuple{Vararg{Int}}) = "[" * join(index, ",") * "]"

_name_end(leaf::String, start::Int) =
    something(findnext(c -> c == '.' || c == '[', leaf, start), ncodeunits(leaf) + 1)

# Design: D-437, D-438.
"""
Split a leaf address such as `"pose.q[2,3]"` into `(:pose, [:q, (2, 3)])`, the
head `nothing` where headless, or return the `:leaf_syntax` refusal.
"""
parse_leaf(leaf::Symbol) = parse_leaf(String(leaf))

function parse_leaf(leaf::String)
    stop = _name_end(leaf, 1)
    head = leaf[1:prevind(leaf, stop)]
    isempty(head) || is_identifier(head) || return LeafRefusal(:leaf_syntax, head)
    steps = parse_steps(leaf, stop)
    steps isa LeafRefusal ? steps : (isempty(head) ? nothing : Symbol(head), steps)
end

"""The steps from `start` on, or the refusal of the first that does not parse."""
function parse_steps(leaf::String, start::Int)
    steps = AccessStep[]
    while start <= ncodeunits(leaf)
        if leaf[start] == '.'
            stop = _name_end(leaf, start + 1)
            name = leaf[start+1:prevind(leaf, stop)]
            is_identifier(name) ||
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

# Design: D-437, D-438.
# Bare by `is_bare`, never by a count of names
# (code_rules.md, "Declarations and shapes").
_supplied_head(declared, letter::Symbol) = is_bare(declared) ? letter : nothing

# Design: §14.4, D-276, D-507, D-510.
# Its index steps cut `SArray` as the descriptor's `vector` row does (see `_kind_marker`).
"""
Return the steps as a tuple and the type they reach in `P`, or the refusal of
the first that fails.
"""
function resolve_leaf(::Type{P}, steps) where {P}
    in_hand = P
    for step in steps
        if step isa Symbol
            if in_hand <: Union{Real,Enum,SArray} || !(in_hand isa DataType) ||
               isabstracttype(in_hand)
                return LeafRefusal(:no_such_field, _step_string(step), in_hand)
            end
            field_names = Symbol[name for name in fieldnames(in_hand) if name isa Symbol]
            step in field_names ||
                return LeafRefusal(:no_such_field, _step_string(step), in_hand, field_names)
            in_hand = fieldtype(in_hand, step)
        elseif in_hand isa DataType && in_hand <: Tuple && isconcretetype(in_hand)
            length(step) == 1 || return LeafRefusal(:index_arity, _step_string(step), in_hand)
            only(step) ≤ fieldcount(in_hand) ||
                return LeafRefusal(:index_bounds, _step_string(step), in_hand)
            in_hand = fieldtype(in_hand, only(step))
        else
            in_hand <: SArray ||
                return LeafRefusal(:not_indexable, _step_string(step), in_hand)
            length(step) == 1 || length(step) == ndims(in_hand) ||
                return LeafRefusal(:index_arity, _step_string(step), in_hand)
            checkbounds(Bool, LinearIndices(size(in_hand)), step...) ||
                return LeafRefusal(:index_bounds, _step_string(step), in_hand)
            in_hand = eltype(in_hand)
        end
    end
    (Tuple(steps), in_hand)
end

# Design: §14.4, D-510.
# A read gathers and a linearization seed writes at this location. The flat
# method counts every leaf before, so it holds only for a one-eltype buffer.
"""
Where the sub-value a resolved chain lands on lives, as its own `CellAddr` in a
cell or as its type and offset in a flat buffer holding a `P` at `offset`.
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

"""
The type a resolved chain lands on under `P`, and the eltype of each leaf the
walk lays out before it, in walk order.
"""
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

# Design: §14.4.
"""Run the resolved chain `C` on `value`, unrolled so the read has no loop or branch."""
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
# `prefixes` is the mount chain, outermost first and empty at the root.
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

Every selector comes from a closed family of five, one address space for every
reader of the model. The five are [`get_state`](@ref), [`get_deriv`](@ref),
[`get_mode`](@ref), [`get_input`](@ref) and [`get_output`](@ref). Only
declared state, modes and [ports](@ref g-port) are addressable. A value a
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

# An entry carries its leaf type in its type, so the gather is a tuple walk the
# compiler unrolls and infers.
struct StateRead{P}
    offset::Int
end

struct DerivRead{P}
    offset::Int
end

"""
A read of component `ci`'s store `K`, `:s` or `:m`, of type `S`, its field `F`
or the whole store where bare, walked by the chain `C`.
"""
struct StoreRead{K,S,F,C}
    ci::Int
end

struct CellRead{A}
    addr::A
end

@inline _read(entry::StateRead{P}, exec::Executor) where {P} = reconstruct(P, exec.xbuf, entry.offset)
@inline _read(entry::DerivRead{P}, exec::Executor) where {P} = reconstruct(P, exec.ẋbuf, entry.offset)
# The stores sit in a `Vector{Any}`. Assert the type on the `Ref`, never after
# `[]`, which boxes (code_rules.md).
@inline _read(entry::StoreRead{K,S,F,C}, exec::Executor) where {K,S<:NamedTuple,F,C} =
    walk_steps(getfield((_stores(exec, K)[entry.ci]::Base.RefValue{S})[], F), Val(C))
# A bare store, its field `F` the letter, is read whole before the chain (D-438).
@inline _read(entry::StoreRead{K,S,F,C}, exec::Executor) where {K,S,F,C} =
    walk_steps((_stores(exec, K)[entry.ci]::Base.RefValue{S})[], Val(C))
@inline _stores(exec::Executor, K::Symbol) = K === :s ? exec.sstores : exec.mstores
@inline _read(entry::CellRead, table::SignalTable) = gather_cell(table, entry.addr)
@inline _read(entry::CellRead, exec::Executor) = _read(entry, exec.table)

# Design: §14.4.
# The entries bake one activation's offsets and store types, so `T` must match
# the executor's. A mismatch is refused, never read from another cell's slot.
"""A compiled read set for the activation `T`, its labels `L` and its typed entries."""
struct Reader{T,L,E<:Tuple}
    entries::E
end

Reader{T,L}(entries::E) where {T,L,E<:Tuple} = Reader{T,L,E}(entries)

@inline gather_reads(reader::Reader{T,L}, exec::Executor{T}) where {T,L} =
    NamedTuple{L}(_read_entries(reader.entries, exec))

gather_reads(::Reader{T}, ::Executor{S}) where {T,S} = _activation_mismatch("reader", T, S)

# A read set can pass 32 labels, where a `map` allocates (code_rules.md).
# `source` is an executor or, from dataplane.jl's `gather_reads`, a table.
@generated _read_entries(entries::Tuple, source) =
    _unrolled_tuple(i -> :(_read(entries[$i], source)), fieldcount(entries))

# --- resolution (§14.4, §13.1) --------------------------------------------------

# Design: §11.2, §13.1, §13.2, §14.4, §14.8, §14.10, Appendix C, D-406, D-407.
"""
Compile `read_set` against `build` for a reader over `source`, `:executor` or
`:table`, and throw every refusal in one `DiagnosticError`.
"""
function _compile_reads(@nospecialize(read_set::Reads), build::Build, ::Type{T} = Float64;
                        source::Symbol = :executor) where {T}
    reader, diags = _resolve_reads(read_set, build, T; source)
    isempty(diags) || throw(DiagnosticError(diags))
    reader
end

# Design: §14.2.
_compile_reads(other, ::Build, ::Type = Float64) = throw(DiagnosticError(
    ReadSetMisuse(observed = typeof(other), reason = :not_a_read_set)))

# Design: §14.8, §14.9, D-277.
"""
Return the compiled reader and the collected refusals, the reader `nothing`
when any read was refused.
"""
function _resolve_reads(@nospecialize(read_set::Reads), build::Build, ::Type{T};
                        source::Symbol = :executor) where {T}
    entries, diags = _resolve_entries(_labeled(read_set.selectors), read_set.prefixes, build, T, source)
    (isempty(diags) ? Reader{T,keys(read_set.selectors)}(Tuple(entries)) : nothing, diags)
end

# Design: D-407.
# Iterating the `NamedTuple`'s `pairs` would compile once per label set.
"""The `(label, selector)` pairs of `selectors`, in a plain vector."""
_labeled(@nospecialize(selectors::NamedTuple)) =
    Any[(label, getfield(selectors, label)) for label in keys(selectors)]

# Design: §13.1, D-488.
# Each read is resolved before the next is rebased, so the refusals keep the
# authored order.
"""
Resolve the `(label, selector)` pairs in `labeled` for `source`, `:executor`,
`:table` or `:model`, and return the entries and the collected refusals.
"""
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
        # A table source holds no stores (§11.2, §14.4).
        if source === :table && read.selector isa StoreSelector
            push!(diags, _reader_violation(read, :store_selector;
                                           declares = _store_family(read.selector)))
            continue
        end
        entry = _resolve_selector(read.selector, read, build, act, diags)
        entry === nothing && continue
        # Checked after resolving, so a wrong address keeps its reason (D-488).
        if source === :model && read.selector isa GetDeriv
            push!(diags, _reader_violation(read, :deriv_at_rest))
            continue
        end
        push!(entries, entry)
    end
    (entries, diags)
end

# --- the mount step (§14.3, §14.9, D-277) -------------------------------------

# Design: §14.3, D-277.
"""One read rebased to the root, beside the selector and the mount its author wrote."""
struct MountedRead
    label::Union{Nothing,Symbol}  # `nothing` for a lone selector (D-488)
    authored::ReadSelector   # as written
    mount::String            # the joined mount path; "" at the root
    selector::ReadSelector   # root-authored: the path joined, a table read's cell resolved
    face::Union{Nothing,Symbol}  # the name a table selector asks at its level; `nothing` for a store selector
    head::Union{Nothing,Symbol}  # the field, port or root input the read lands on; `nothing` headless
    steps::Vector{AccessStep}  # the leaf's steps after the head
end

# Design: §13.1, §13.3.
"""
Walk the mount chain from the root and return the joined mount path and the
level it reaches, or `nothing` with the chain's one refusal collected.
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

_mounted_path(mount::String, path::String) = isempty(path) ? mount : _join(mount, path)

# Design: §13.3, §14.4, D-276.
"""
Walk a selector's path from the mount level and parse its leaf, returning the
joined path, the head and the steps, or `nothing` with the refusal collected.
"""
function _walked_address(authored::ReadSelector, label::Union{Nothing,Symbol}, mount::String,
                         level, build::Build, diags::Vector{Diagnostic})
    description = (label === nothing ? "the read " : "the read labeled `$label`, ") * _spell(authored) *
                  (isempty(mount) ? "" : ", mounted at `$mount`")
    resolve_authored(description, mount, level, authored.path, build.structure, diags) === nothing &&
        return nothing
    parsed = parse_leaf(authored.leaf)
    parsed isa LeafRefusal &&
        return (push!(diags, _leaf_violation(label, authored, mount, parsed)); nothing)
    (_mounted_path(mount, authored.path), parsed...)
end

# Design: D-438.
# A headless address takes its head here, since every later step reads a name.
"""The read rebased to the root, or `nothing` with the refusal collected."""
function _rebase(authored::StoreSelector, label::Union{Nothing,Symbol},
                 mount::String, level, build::Build, diags::Vector{Diagnostic})
    walked = _walked_address(authored, label, mount, level, build, diags)
    walked === nothing && return nothing
    path, head, steps = walked
    selector = typeof(authored)(path, authored.leaf)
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

# Design: D-438.
"""
The store a headless selector reads, its letter, the refusal's reason and
family and the names in hand, or `nothing` where the resolver refuses first.
"""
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

# Design: D-438, D-490.
function _read_shape(selector::GetMode, build::Build)
    ci = findfirst(component -> component.path == selector.path, build.structure.components)
    ci === nothing && return nothing
    declared = m_init(build.structure.components[ci].instance)
    letter = default_name(m_init)
    (declared, letter, :store_shape, :mode_field, _store_names(declared, letter))
end

# Design: §14.4, §14.9, D-277, D-437, D-516, D-517.
function _rebase(authored::Union{GetInput,GetOutput}, label::Union{Nothing,Symbol},
                 mount::String, level, build::Build, diags::Vector{Diagnostic})
    walked = _walked_address(authored, label, mount, level, build, diags)
    walked === nothing && return nothing
    path, head, steps = walked
    structure, decls = build.structure, activation(build, Float64).decls
    ci = findfirst(component -> component.path == path, structure.components)
    inputs = _input_faces_at(structure, decls, path)
    outputs = ci === nothing ? _exported_faces(structure, path) : _ports(build.outputs.components[ci])
    reads_input = authored isa GetInput
    names, other_names = reads_input ? (inputs, outputs) : (outputs, inputs)
    side = ci === nothing ? (reads_input ? :input_face : :output_face) :
                            (reads_input ? :input_port : :output_port)
    if head === nothing
        contract = ci === nothing ? nothing : reads_input ? decls[ci].ins : decls[ci].outs
        head = contract === nothing ? nothing :
               _supplied_head(contract, default_name(reads_input ? u_types : y_types))
        head === nothing &&
            return (push!(diags, _reader_violation(label, authored, mount, :port_shape;
                                                   declares = side, candidates = names)); nothing)
    end
    if !(head in names)
        wrong_side = head in other_names
        reason = wrong_side ? (reads_input ? :output_not_input : :input_not_output) : :undeclared
        push!(diags, _reader_violation(label, authored, mount, reason; field = head,
                                       declares = wrong_side ? nothing : side,
                                       candidates = wrong_side ? Symbol[] : names))
        return nothing
    end
    producer = !reads_input && ci !== nothing ? (path, head) : terminal_producer(structure, (path, head))
    # A root input stays a `get_input`, since linearization's `u` list seeds it.
    selector = reads_input && isempty(first(producer)) ? GetInput(producer...) : GetOutput(producer...)
    MountedRead(label, authored, mount, selector, head, last(producer), steps)
end

function _exported_faces(structure::Structure, path::String)
    row = _level_index(structure, path)
    row === nothing ? Symbol[] : _boundary_outputs(structure.levels[row])
end

function _input_faces_at(structure::Structure, decls::Vector{Decls}, path::String)
    isempty(path) && return structure.root_inputs
    ci = findfirst(entry -> entry.path == path, structure.components)
    ci === nothing || return Symbol[keys(keyed_ins(decls[ci]))...]
    row = _level_index(structure, path)
    row === nothing ? Symbol[] : _boundary_inputs(structure.levels[row])
end

# Design: §9.2, D-207, D-277, D-315.
# Shared with conditions.jl's `u` entry, so it collects nothing and each
# caller refuses with its own kind.
"""
The producer the input `face` of the level at `path` lands on, `("", name)` at
a root input, or `nothing` when the level has no such face.
"""
_face_producer(structure::Structure, decls::Vector{Decls}, path::String, face::Symbol) =
    face in _input_faces_at(structure, decls, path) ? terminal_producer(structure, (path, face)) :
                                                      nothing

# --- the resolvers (§14.4) ------------------------------------------------------

# Design: §13.3, D-277.
"""The index of the component `read` names, or `nothing` with `:assembly_path` collected."""
function _read_component(read::MountedRead, structure::Structure, diags::Vector{Diagnostic})
    ci = findfirst(component -> component.path == read.selector.path, structure.components)
    ci === nothing || return ci
    push!(diags, _reader_violation(read, :assembly_path))
    nothing
end

# Design: D-277.
"""The `ReadResolution` that refuses a read, spelled as its author wrote it."""
_reader_violation(read::MountedRead, reason::Symbol; kw...) =
    _reader_violation(read.label, read.authored, read.mount, reason;
                      field = read.face === nothing ? read.head : read.face, kw...)

_reader_violation(label::Union{Nothing,Symbol}, authored, mount::String, reason::Symbol; kw...) =
    ReadResolution(; label = label, selector = _spell(authored), reason = reason,
                   mount = mount, path = _mounted_path(mount, authored.path),
                   leaf = _leaf_string(authored), kw...)

# Design: §14.4, D-276.
_leaf_violation(label::Union{Nothing,Symbol}, authored, mount::String, refusal::LeafRefusal) =
    _reader_violation(label, authored, mount, refusal.reason; step = refusal.step,
                      declared = refusal.declared, candidates = refusal.candidates)

_leaf_violation(read::MountedRead, refusal::LeafRefusal) =
    _reader_violation(read, refusal.reason; step = refusal.step,
                      declared = refusal.declared, candidates = refusal.candidates)

_store_family(::Union{GetState,GetDeriv}) = :state_field
_store_family(::GetMode) = :mode_field

# Design: §14.4.
"""The chain `read`'s steps reach under `P`, or `nothing` with the refusal collected."""
function _leaf_chain(read::MountedRead, ::Type{P}, diags::Vector{Diagnostic}) where {P}
    resolved = resolve_leaf(P, read.steps)
    resolved isa LeafRefusal || return first(resolved)
    push!(diags, _leaf_violation(read, resolved))
    nothing
end

# Design: D-438.
"""The names a store declares, its letter where it is bare and none for `nothing`."""
_store_names(declared, letter::Symbol) = Symbol[keys(_keyed(declared, letter))...]


"""The declared type of the store's field `head`, or `nothing` where it has none."""
function _store_field_type(declared, head::Symbol, letter::Symbol)
    fields = _keyed(declared, letter)
    haskey(fields, head) ? typeof(fields[head]) : nothing
end

# Design: D-253.
# The payload holds `declared`, so it must be a fresh vector.
_undeclared_violation(read::MountedRead, declares::Symbol, declared::Vector{Symbol}) =
    _reader_violation(read, :undeclared; declares = declares, candidates = declared)

"""
Look up `read`'s head in the store `declared` and resolve its steps, returning
the field's type and the chain, or `nothing` with the refusal collected.
"""
function _store_leaf(read::MountedRead, declared, letter::Symbol, declares::Symbol,
                     diags::Vector{Diagnostic})
    field_type = _store_field_type(declared, read.head, letter)
    field_type === nothing &&
        return (push!(diags, _undeclared_violation(read, declares, _store_names(declared, letter)));
                nothing)
    chain = _leaf_chain(read, field_type, diags)
    chain === nothing ? nothing : (field_type, chain)
end

# Design: §7.1, §14.4, D-276.
function _resolve_selector(selector::GetState, read::MountedRead, build::Build,
                           act::Activation, diags::Vector{Diagnostic})
    ci = _read_component(read, build.structure, diags)
    ci === nothing && return nothing
    decl, tier = act.decls[ci], build.structure.components[ci].tier
    letter = tier === CONTINUOUS ? default_name(x_init) : default_name(s_init)
    resolved = _store_leaf(read, state_decls(decl, tier), letter, :state_field, diags)
    resolved === nothing && return nothing
    tier === CONTINUOUS || return StoreRead{:s,typeof(decl.s),read.head,last(resolved)}(ci)
    sub_type, offset = _state_location(decl, act.layout, ci, (read.head, last(resolved)...))
    StateRead{sub_type}(offset)
end

# Design: §7.1, D-438.
# `DerivRead` reads `ẋbuf` at this offset, since `ẋ` has `x`'s shape.
"""
The type and the `xbuf` offset of the sub-value `chain` reaches in component
`ci`'s state.
"""
_state_location(decl::Decls, layout::Layout, ci::Int, chain::Tuple) =
    _location(first(layout.xblocks[ci]) - 1, typeof(_keyed(decl.x, default_name(x_init))), chain)

# Design: §7.3, D-490.
# The `m` store's type is `m_init`'s on every activation.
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

# `_rebase` resolved the name to a cell, so the head names one.
function _resolve_selector(selector::Union{GetInput,GetOutput}, read::MountedRead, build::Build,
                           act::Activation, diags::Vector{Diagnostic})
    addr = act.layout.addr[(selector.path, read.head)]
    chain = _leaf_chain(read, _port_type(addr), diags)
    chain === nothing && return nothing
    CellRead(_location(addr, chain))
end

# --- reads evaluated by hand (§14.4, D-488) -----------------------------------

# These build no `Reader` and walk a store's chain as data, so a new address
# compiles nothing.
_home_value(@nospecialize(entry::StateRead), exec::Executor) =
    reconstruct(first(typeof(entry).parameters), exec.xbuf, entry.offset)
function _home_value(@nospecialize(entry::StoreRead), exec::Executor)
    K, S, F, C = typeof(entry).parameters
    stored = _stores(exec, K)[entry.ci][]
    _walk_data(S <: NamedTuple ? getfield(stored, F) : stored, C)
end
_home_value(@nospecialize(entry::CellRead), exec::Executor) = gather_cell(exec.table, entry.addr)
_home_value(@nospecialize(entry::CellRead), table::SignalTable) = gather_cell(table, entry.addr)

function _walk_data(@nospecialize(value), chain::Tuple)
    for step in chain
        value = step isa Symbol ? getfield(value, step) : value[step...]
    end
    value
end

# Design: D-488.
"""
Read the labeled selectors on `holder`, an executor or a snapshot's table, and
return their values in authored order, empty on any refusal, and the refusals.
"""
Base.@nospecializeinfer function gather_labeled(@nospecialize(labeled), prefixes::Tuple{Vararg{String}},
                                                build::Build, ::Type{T}, source::Symbol, holder) where {T}
    entries, diags = _resolve_entries(labeled, prefixes, build, T, source)
    isempty(diags) || return (Any[], diags)
    (Any[_home_value(entry, holder) for entry in entries], diags)
end

# Design: D-488.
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

# Design: D-407.
_not_a_read_set(@nospecialize(other)) = throw(DiagnosticError(
    ReadSetMisuse(observed = typeof(other), reason = :not_a_read_set)))

# Design: §11.2, D-437, D-488, D-516.
# A value read takes no leaf address, so `name` is never parsed.
"""Return the cell address `signal` reads at `path` under `name`, or throw its refusal."""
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
    decls = activation(build, Float64).decls
    producer = _face_producer(build.structure, decls, path, signal_name)
    producer === nothing &&
        refusal(:undeclared; declares = :signal,
                candidates = sort!(union(signal_names, _input_faces_at(build.structure, decls, path))))
    layout.addr[producer]
end
