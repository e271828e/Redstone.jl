# Each mutant: what it changes, its edits (path, old, new, expected match count), the routed tests.
C = "src/conditions.jl"
D = "src/diagnostics.jl"
L = "src/linearize.jl"
R = ["readers", "conditions", "trim", "linearize"]

MUTANTS = {
    # --- the four gaps section 17 names -------------------------------------------
    "G1a_assert_resolution": dict(what="drop U2's ::L at resolution", tests=R, edits=[
        (C, "        (true, convert(L, entry.value)::L)", "        (true, convert(L, entry.value))", 1)]),
    "G1b_assert_hot": dict(what="drop U2's ::L in Authored's call", tests=R, edits=[
        (C, "        convert(L, value)::L", "        convert(L, value)", 1)]),
    "G2a_carries_self": dict(what="_carries without its V <: S arm", tests=R, edits=[
        (C, "    V <: S || any(p -> p isa DataType && _carries(p, S), V.parameters) ||",
            "    any(p -> p isa DataType && _carries(p, S), V.parameters) ||", 1)]),
    "G2b_carries_params": dict(what="_carries without its parameter arm", tests=R, edits=[
        (C, "    V <: S || any(p -> p isa DataType && _carries(p, S), V.parameters) ||",
            "    V <: S ||", 1)]),
    "G2c_carries_bits": dict(what="_carries without its bits-leaf arm", tests=R, edits=[
        (C, "    isbitstype(V) && any(L -> L <: S, leaf_types(V))", "    false", 1)]),
    "G3a_pinned_after": dict(what="the pinned refusal moved after the conversion, into the catch", tests=R, edits=[
        (C, "    _seeded_into_pinned(typeof(entry.value), L, T) && return (false, nothing)\n    try\n"
            "        (true, convert(L, entry.value)::L)\n    catch err\n",
            "    try\n        (true, convert(L, entry.value)::L)\n    catch err\n"
            "        _seeded_into_pinned(typeof(entry.value), L, T) && return (false, nothing)\n", 1)]),
    "G3b_pinned_dropped": dict(what="the pinned refusal dropped", tests=R, edits=[
        (C, "    _seeded_into_pinned(typeof(entry.value), L, T) && return (false, nothing)\n", "", 1)]),
    "G4_frame_collected": dict(what="the conversion's frame collected with the violations", tests=R, edits=[
        (C, "(ok, v) = _converted(target, entry, T)",
            "(ok, v) = try _converted(target, entry, T) catch err; (err isa DiagnosticError && "
            "diagnostic(err) isa UserCodeFraming) || rethrow(); push!(diags, diagnostic(err)); continue end", 2)]),
    # --- the reviewer's own ---------------------------------------------------------
    "R1_any_convert_methoderror": dict(what="any MethodError of convert is :unconvertible, args unchecked", tests=R, edits=[
        (C, "        err isa MethodError && err.f === convert && err.args === (L, entry.value) &&",
            "        err isa MethodError && err.f === convert &&", 1)]),
    "R2_passes_resolution": dict(what="no pass-through of the three exceptions at resolution", tests=R, edits=[
        (C, "        _passes_frame(err) && rethrow()\n        throw(_conversion_framing(err, L, entry.path",
            "        throw(_conversion_framing(err, L, entry.path", 1)]),
    "R3_passes_hot": dict(what="no pass-through of the three exceptions in Authored's call", tests=R, edits=[
        (C, "        _passes_frame(err) && rethrow()\n        throw(_conversion_framing(err, L, authored.path",
            "        throw(_conversion_framing(err, L, authored.path", 1)]),
    "R4_hot_unframed": dict(what="Authored's call rethrows raw", tests=R, edits=[
        (C, "        throw(_conversion_framing(err, L, authored.path, authored.store, authored.field,\n"
            "                                  authored.face))", "        rethrow()", 1)]),
    "R5_carries_T_only": dict(what="step 3 tests for the activation's Dual only", tests=R, edits=[
        (C, "_accepts(P, V, T) ? nothing : _carries(V, ForwardDiff.Dual) ? P : D",
            "_accepts(P, V, T) ? nothing : _carries(V, T) ? P : D", 1)]),
    "R6_seeded_leaf_types": dict(what="_seeded_into_pinned back on leaf_types(V)", tests=R, edits=[
        (C, "    T !== Float64 && _carries(V, T) && !(T in leaf_types(P))",
            "    T !== Float64 && T in leaf_types(V) && !(T in leaf_types(P))", 1)]),
    "R7_embed_restored": dict(what="_embed restored before the operating point's write", tests=R, edits=[
        (L, '            scatter_cell!(seeded_exec.store, act.layout.addr[("", face)], value)',
            '            scatter_cell!(seeded_exec.store, act.layout.addr[("", face)], '
            '_embed(_port_type(act.layout.addr[("", face)]), value, T))', 1)]),
    "R8_clause_any_dual": dict(what="the clause fires on any Dual argument, held or not", tests=["diagnostics", "conditions"], edits=[
        (D, "any(a -> a isa ForwardDiff.Dual && !(typeof(a) in held), d.cause.args)",
            "any(a -> a isa ForwardDiff.Dual, d.cause.args)", 1)]),
    "B1_no_step1": dict(what="builder's M1: drop step 1", tests=R, edits=[
        (C, "_accepts(P, V, T) ? nothing : _carries(V, ForwardDiff.Dual) ? P : D",
            "_carries(V, ForwardDiff.Dual) ? P : D", 1)]),
    "B4_bake_nothing": dict(what="builder's M4: the specialized plan bakes step 1 always", tests=R, edits=[
        (C, "Authored{entry.position,survivor.target}(entry)", "Authored{entry.position,nothing}(entry)", 2),
        (C, "Authored{r.entry.position,r.target}(r.entry)", "Authored{r.entry.position,nothing}(r.entry)", 1)]),
}

MUTANTS.update({
    "C2a_union_arm": dict(what="C2's Union arm reads no member", tests=R, edits=[
        (C, "    any(member -> _parameter_carries(member, S), Base.uniontypes(p))", "    false", 1)]),
    "C2b_unionall_arm": dict(what="C2's UnionAll arm holds nothing", tests=R, edits=[
        (C, "_parameter_carries(p::UnionAll, ::Type{S}) where {S} = p <: S",
            "_parameter_carries(p::UnionAll, ::Type{S}) where {S} = false", 1)]),
})
