#!/usr/bin/env python3
"""Apply one named mutant to a scratch copy of the tree: mutants.py <copy_root> <name>.
Each mutant is a list of (file, old, new) edits; every old must occur exactly once."""
import sys, os

DECL = "src/declare.jl"
BUILD = "src/build.jl"
TB = "test/test_build.jl"

M = {
    # The record's M31: the struct arm's P() catch lets only what passes every frame through.
    "M31": [(DECL, """        P()
    catch err
        _passes_chain(err) && rethrow()""", """        P()
    catch err
        _passes_frame(err) && rethrow()""")],
    # The record's M32: `_refusing` rewraps a miss raised inside the call.
    "M32": [(DECL, """        call()
    catch err
        _passes_chain(err) && rethrow()""", """        call()
    catch err
        _passes_frame(err) && rethrow()""")],
    # Fixture reverts: drop one of C1's two fixtures from the loop.
    "noHoldsPositive": [(TB, "for P in (HoldsPositive, Shifted)", "for P in (Shifted,)")],
    "noShifted": [(TB, "for P in (HoldsPositive, Shifted)", "for P in (HoldsPositive,)")],
    # Mine. MA: the chain's catches frame a diagnostic and an interrupt.
    "MA_chain_miss_only": [(DECL, "_passes_chain(err) = err isa ProbeValueMiss || _passes_frame(err)",
                            "_passes_chain(err) = err isa ProbeValueMiss")],
    # MB: no type check on a framework arm's value (a real's zero).
    "MB_no_check_on_real": [(DECL, "value isa P || throw(ProbeValueMiss(:wrong_type, P, nothing, typeof(value)))",
                             "value isa P || P <: Real || throw(ProbeValueMiss(:wrong_type, P, nothing, typeof(value)))")],
    # MC: at_component drops the probe frame's face and inner.
    "MC_at_component_no_copy": [(DECL, """                                                  face = framing.face, inner = framing.inner,
""", "")],
    # MD: the lift is retype_value, the alternative D-501 rejects.
    "MD_lift_retype_value": [(BUILD, "push!(root_inputs, (face, _embed(cell_type, value, T)))",
                              "push!(root_inputs, (face, retype_value(T, value)))")],
    # ME: the face fill drops the inner-type guard.
    "ME_fill_any_framing": [(BUILD, "elseif err isa DiagnosticError{UserCodeFraming} && err.carried.inner !== nothing",
                             "elseif err isa DiagnosticError{UserCodeFraming}")],
    # MF: the struct arm consults P() only for a struct, never for a Tuple or NamedTuple.
    "MF_no_P_for_tuples": [(DECL, "    hasmethod(P, Tuple{}) ||\n",
                            "    (hasmethod(P, Tuple{}) && !(P <: Union{Tuple,NamedTuple})) ||\n")],
    # MG: the static arm takes one element's value for every element (equivalent unless impure).
    "MG_static_one_value": [(DECL, "_construct(P, Any[synthesize_probe_value(eltype(P)) for _ in 1:length(P)])",
                             "(v = synthesize_probe_value(eltype(P)); _construct(P, Any[v for _ in 1:length(P)]))")],
    # MH: the miss's collected diagnostic loses its declared type (the inner type in its place).
    "MH_declared_is_inner": [(BUILD, "push!(diags, MissingProbeValue(face = face, declared = declared,",
                              "push!(diags, MissingProbeValue(face = face, declared = err.inner,")],
    # MI: the miss is fail-fast instead of collected.
    "MI_miss_fail_fast": [(BUILD, """                                               cause = err.cause, observed = err.observed))
                continue""", """                                               cause = err.cause, observed = err.observed))
                throw(DiagnosticError(diags))""")],
    # MK: no lift (the record's M29).
    "MK_no_lift": [(BUILD, "push!(root_inputs, (face, _embed(cell_type, value, T)))",
                    "push!(root_inputs, (face, value))")],
    "control": [],
    # Delta mutants on the fixed tree.
    "MN_lift_unframed": [(BUILD, """        lifted = try
            _embed(cell_type, value, T)
        catch err""", """        lifted = try
            _embed(cell_type, value, T)
        catch err
            rethrow()""")],
    "MO_lift_no_inputs": [(BUILD, "                                                  inputs = _value_spelling(value),\n", "")],
    "MP_frame_ignores_path": [("src/diagnostics.jl", 'where_ran = d.face === nothing ? "$(_at_path(d.path)): " : "root input `$(d.face)`: "',
                               'where_ran = "root input `$(d.face)`: "')],
    "MQ_no_tuple_clause": [("src/diagnostics.jl", """        d.inner <: Union{Tuple,NamedTuple} ?
        "`$(d.inner)` refuses no values of its own, so a part of it cannot be rebuilt " *
        "from its leaves" :
""", "")],
    "MR_wrong_type_one_sentence": [("src/diagnostics.jl", 'source = d.inner <: Real ? "a `probe_value` method or `zero` returned it, and each" :',
                                    'source = false ? "a `probe_value` method or `zero` returned it, and each" :')],
    # MJ: the real arm consults P() first where one exists.
    "MJ_real_consults_P": [(DECL, "probe_value(::Type{P}) where {P<:Real} = _refusing(() -> zero(P), P)",
                            "probe_value(::Type{P}) where {P<:Real} = hasmethod(P, Tuple{}) ? P() : _refusing(() -> zero(P), P)")],
}

def apply(root, name):
    for (f, old, new) in M[name]:
        p = os.path.join(root, f)
        s = open(p).read()
        n = s.count(old)
        if n != 1:
            sys.exit(f"{name}: {f}: old text occurs {n} times")
        open(p, "w").write(s.replace(old, new))

if __name__ == "__main__":
    if sys.argv[2] == "--list":
        print(" ".join(M))
    else:
        for name in sys.argv[2].split("+"):
            apply(sys.argv[1], name)
