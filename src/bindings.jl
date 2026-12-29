# The binding's runtime half (§11.4, §11.6, D-406). It holds the shipped
# `TableBinding` with its `map_input` and conditioning, and the contract check
# on an attachment's `reads`. The declared half, with `claims`, `reads` and the
# conformance check, lives in roster.jl, and the read resolver in readers.jl.

# Design: §11.6.
"""
    TableBinding(; entries...) -> TableBinding

The shipped data-driven [binding](@ref g-binding), a table from channel names to
the [root-input](@ref g-root-input) [faces](@ref g-face) they write.

Build one binding per pairing of [device](@ref g-device) and deployment, where
configurations are made. Each keyword is a channel, the name a device's datum
uses. Its value is a `NamedTuple` entry with these fields.

- `face`: the root input the channel writes, a required string or symbol.
- `deadzone`: the band around zero that reads as zero, in `[0, 1)`, with the
  rest of the range rescaled so that `±1` stays fixed.
- `expo`: the blend from a linear toward a cubic response, in `[0, 1]`, with
  `±1` again fixed.

A channel that declares `deadzone` or `expo` has its value clamped to `[-1, 1]`
and conditioned. A channel that declares neither passes its value through
untouched.

The binding declares the input side ([`is_input`](@ref)). Its
[claim](@ref g-claim) is the table's face set, which [`claims`](@ref) derives.
The binding may write exactly what its entries name. Its [`map_input`](@ref)
maps a datum through the table.

An entry that is not a `NamedTuple`, has no `face`, names its face by anything
but a string or a symbol, carries any other field, or sets a numeric `deadzone`
or `expo` out of range is refused at construction as `ArgumentInvalid`. One
throw reports every such entry, and a non-numeric value raises a `MethodError`.
"""
struct TableBinding{T<:NamedTuple} <: AbstractBinding
    table::T
    TableBinding(table::T) where {T<:NamedTuple} = (_check_table(table); new{T}(table))
end
TableBinding(; entries...) = TableBinding(NamedTuple(entries))

const _TABLE_ENTRY_VOCABULARY = Symbol[:face, :deadzone, :expo]

function _check_table(@nospecialize(table::NamedTuple))
    diags = Diagnostic[]
    for (channel, entry) in pairs(table)
        invalid(reason, fault; kw...) = push!(diags, ArgumentInvalid(; call = :TableBinding,
            reason, argument = channel, text = "TableBinding: entry `$channel`$fault (§11.6)", kw...))
        if !(entry isa NamedTuple)
            invalid(:entry_shape, " must be a NamedTuple — (face = ..., deadzone = ..., expo = ...)")
            continue
        end
        if !haskey(entry, :face)
            invalid(:no_face, " names no `face` — the face is what the channel writes")
        elseif !(entry.face isa Union{AbstractString,Symbol})
            invalid(:face_name, "'s face must be a face name, got $(repr(entry.face))";
                    value = entry.face)
        end
        for key in keys(entry)
            key in _TABLE_ENTRY_VOCABULARY ||
                invalid(:vocabulary, " carries `$key` — the entry vocabulary is " *
                        _namelist(_TABLE_ENTRY_VOCABULARY); value = key,
                        related = _TABLE_ENTRY_VOCABULARY)
        end
        deadzone, expo = get(entry, :deadzone, nothing), get(entry, :expo, nothing)
        deadzone === nothing || 0 <= deadzone < 1 ||
            invalid(:deadzone, "'s deadzone must lie in [0, 1), got $deadzone"; value = deadzone)
        expo === nothing || 0 <= expo <= 1 ||
            invalid(:expo, "'s expo must lie in [0, 1], got $expo"; value = expo)
    end
    refuse_any(diags)
end

is_input(::TableBinding) = true  # COV_EXCL_LINE
claims(b::TableBinding) = String[String(e.face) for e in values(b.table)]

# Design: §11.4, §11.6.
"""
    map_input(datum::NamedTuple, b::TableBinding) -> Tuple

Return the `"face" => value` writes a datum maps to through the table, one per
datum field.

The datum is whatever the [device](@ref g-device)'s loop assembled, one field
per channel it touched. `map_input` returns a pair for exactly those, as a tuple
in the datum's field order, each value conditioned by its channel's `deadzone`
and `expo`. A sparse datum therefore stages a sparse [batch](@ref g-batch),
which [merges](@ref g-coalescing) with what is already pending.

A value under `deadzone` or `expo` takes the type `float` gives its datum
field, so an integer becomes a `Float64` and a `Float32` stays one. A value
under neither keeps its field's type. [`stage!`](@ref) discards a value of
another type than its [face](@ref g-face)'s, so the loop builds the datum at the
faces' declared types, as in `(roll = Float64(axis),)`.

The loop idiom is `stage!(handle, map_input(datum, binding(handle))...)`, on the
device's own task. Building the tuple allocates nothing when the table's faces
are `String`s, however many fields the datum carries.

Staged values are [levels](@ref g-levels-doctrine), never deltas. The device
struct holds state across data, such as press counters or edge detection. The
loop maintains that state and passes it inside the datum, so `map_input` stays
pure.

A datum field naming no channel of the table throws an `ErrorException`, which
reaches the framework from the device's loop as the `DeviceCrash` it is.
"""
@generated map_input(datum::NamedTuple{K}, b::TableBinding) where {K} =
    _unrolled_tuple(i -> :(_map_channel(datum, b, $(QuoteNode(K[i])))), length(K))

# `map_input` unrolls a call per field, never a `map`, which allocates from 32
# fields (code_rules.md, "Source"). Inlined, so each call sees its channel as a
# constant and reads the table and the datum by a fixed field.
"""The `"face" => value` pair `map_input` returns for one datum field."""
@inline function _map_channel(datum::NamedTuple, b::TableBinding, channel::Symbol)
    haskey(b.table, channel) || error(
        "map_input: the datum carries `$channel`, which names no channel of this " *
        "TableBinding — its channels are $(_faceset(keys(b.table))) (§11.6)")
    entry = b.table[channel]
    String(entry.face) => _condition(datum[channel], entry)
end

# --- the output side's contract check (§11.2, §11.6, §14.4, D-406, D-517) ---

# Design: §11.2, §11.6, §14.4.
"""Compile one attachment's `reads`, throwing at a contract violation."""
function _compile_binding_reads(selectors, binding_type::Type, build::Build)
    selectors isa NamedTuple || _refuse_binding(binding_type, :reads_not_namedtuple,
        "'s `reads` must return a NamedTuple of labeled selectors — " *
        "(; label = get_output(...), ...) — got $(typeof(selectors)) (§11.6, §14.4)",
        typeof(selectors))
    for selector in values(selectors)
        selector isa ReadSelector || _refuse_binding(binding_type, :reads_not_selectors,
            "'s `reads` entries must be read selectors — get_input or get_output " *
            "(§14.4) — got $(typeof(selector))", typeof(selector))
    end
    BindingReader(_compile_reads(_reads(selectors), build, Float64; source = :table))
end

# Design: §11.6.
"""
    map_output(nt, b) -> Any

Return the datum an output [binding](@ref g-binding) sends for one gathered
`NamedTuple`, by the binding's own method.

An output-side binding defines `map_output` for its type. The method receives
exactly the labeled `NamedTuple` that [`gather`](@ref) returns, keyed by the
labels of the binding's [`reads`](@ref). What it returns for the wire is the
peer's business. A binding that sends the values as they are returns `nt`
itself.

The loop idiom is
`send(dev.socket, map_output(gather(handle, snapshot), binding(handle)))`, on
the [device](@ref g-device)'s own task. The framework never calls `map_output`
and ships no method.
"""
function map_output end

# Design: §11.4.
# A conditioned result has `float(value)`'s type whatever the parameters' own,
# since `stage!` refuses another type than the face's.
function _condition(value, entry)
    deadzone = get(entry, :deadzone, nothing)
    expo = get(entry, :expo, nothing)
    deadzone === nothing && expo === nothing && return value
    clamped = clamp(float(value), -1, 1)
    magnitude = abs(clamped)
    deadzone === nothing ||
        (magnitude = magnitude <= deadzone ?
            zero(magnitude) : (magnitude - deadzone) / (1 - deadzone))
    expo === nothing || (magnitude = (1 - expo) * magnitude + expo * magnitude^3)
    oftype(clamped, flipsign(magnitude, clamped))
end
