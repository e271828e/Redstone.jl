import re,sys
def sub(path, pairs):
    s=open(path).read()
    for a,b in pairs:
        assert s.count(a)==1,(path,s.count(a),a[:80])
        s=s.replace(a,b)
    open(path,'w').write(s)

sub('src/dataplane.jl',[
('''"""The position of `key`'s face, or 0 off the surface or for a `value_type` not its face's."""
''','''# This test and `_stage_findings!`' own are all that keeps a value of another
# type out of the raw store in `_store_values!`.
"""The position of `key`'s face, or 0 off the surface or for a `value_type` not its face's."""
'''),
('''# Design: §11.3, §11.4, §11.8, §14.3, Appendix C, D-044, D-492, D-494, D-498.
# `device` is `nothing` for the harness writer, which alone reads `layout`. Its
# caller holds the roster's lock, so a root input off its surface has an
# incumbent in the index. Every `convert` runs here, before the word is taken.
"""
Stage each standing entry of `writes`, converted, throwing every `ArgumentInvalid`
together before it reports the other findings into `diag_cell`.
"""''','''# Design: §11.3, §11.4, §11.8, Appendix C, D-044, D-492, D-494, D-498.
# `device` is `nothing` for the harness writer, which alone reads `layout`. Its
# caller holds the roster's lock, so a root input off its surface has an
# incumbent in the index.
"""
Stage each standing entry of `writes`, throwing every `ArgumentInvalid` together
before it reports the other findings into `diag_cell`.
"""'''),
('''        # The assert keeps a `convert` that returns another type out of the raw store.
        converted = try
            convert(declared, value)::declared
        catch
            push!(findings, device !== nothing ? EntryTypeMismatch(face, value, declared) :
                            ArgumentInvalid(call = :stage!, reason = :unconvertible,
                                            argument = face, value = value, related = declared))
            continue
        end
        if face_position''','''        if typeof(value) !== declared
            push!(findings, device !== nothing ? EntryTypeMismatch(face, value, declared) :
                            ArgumentInvalid(call = :stage!, reason = :type_mismatch,
                                            argument = face, value = value, related = declared))
            continue
        end
        if face_position'''),
('push!(standing, face => converted)','push!(standing, face => value)'),
])

sub('src/diagnostics.jl',[
('''Unconvertible value in a device's write, rejected at staging; the harness writer
refuses one as `ArgumentInvalid`.
"""''','''A value in a device's write that is not of its root input's declared type, rejected
at staging; the harness writer refuses one as `ArgumentInvalid`.
"""'''),
('''    "`$(d.face)` is declared $(d.declared), and $(repr(d.value)) does not convert — the " *
    "entry is discarded at staging (§11.4)"
''','''    "`$(d.face)` is declared $(d.declared), and the value is $(repr(d.value))::" *
    "$(typeof(d.value))$(_staging_cast(d.declared, d.value)); the entry is discarded (§11.4)"
'''),
('''message(d::MalformedDatum) =
''','''# Design: §11.4.
"""The clause of a staging mismatch that says what to write, naming the cast where one exists."""
function _staging_cast(declared::Type, value)
    hasmethod(convert, Tuple{Type{declared},typeof(value)}) ||
        return " — `stage!` never converts: write a value of the declared type"
    cast = declared <: Number && value isa Number ? "$declared($(repr(value)))" :
                                                    "convert($declared, value)"
    (value isa Integer && declared <: AbstractFloat ?
     " — an integer where a real is declared, and `stage!` never converts: " :
     " — `stage!` never converts: ") * "write the cast, `$cast`"
end

message(d::MalformedDatum) =
'''),
('''    d.reason === :unconvertible &&
        return "`stage!` writes root input `$(d.argument)`, which takes $(d.related), and the " *
               "value is $(repr(d.value))::$(typeof(d.value)), which does not convert — nothing " *
               "of the call is staged (§11.4)"
''','''    d.reason === :type_mismatch &&
        return "`stage!` writes root input `$(d.argument)`, declared $(d.related), and the " *
               "value is $(repr(d.value))::$(typeof(d.value))$(_staging_cast(d.related, d.value)); " *
               "nothing of the call is staged (§11.4)"
'''),
('    # The harness writer\'s two refusals (§11.4, §14.3, D-492).','    # The harness writer\'s two refusals (§11.4, D-492).'),
])
