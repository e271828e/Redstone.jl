# Mutants of D-519's hunks: name -> ([(file, old, new)], test files).
MUTANTS = {
    # R5: input entries not tested at all.
    "r5_no_face_test": ([("src/build.jl",
        "        if refused !== nothing\n            cause, position, _ = refused\n            push!(diags, IllegalPortType(path = entry.path, site = :face, name = consumer_face,",
        "        if false\n            cause, position, _ = refused\n            push!(diags, IllegalPortType(path = entry.path, site = :face, name = consumer_face,")],
        ["build", "descriptor"]),
    # R5: an abstract entry answers to every cause (every bound refused as not concrete).
    "r5_abstract_all_causes": ([("src/build.jl",
        "        refused = isconcretetype(input_type) ? refused_position(input_type) :\n"
        "                  input_type <: Function ? (:function, \"\", input_type) : nothing\n",
        "        refused = refused_position(input_type)\n")], ["build"]),
    # R5: an abstract entry never refused, a `Function` bound included.
    "r5_abstract_none": ([("src/build.jl",
        "                  input_type <: Function ? (:function, \"\", input_type) : nothing\n",
        "                  nothing\n")], ["build"]),
    # R5: the root input refuses its cell too, beside its consumers' entries.
    "r5_root_double": ([("src/build.jl",
        "        refused_position(cell_type) === nothing || continue\n", "")], ["build"]),
    # R6: the store check back to `isbits` alone.
    "r6_store_isbits": ([("src/assembly.jl",
        "            refused = refused_position(typeof(value))\n            refused === nothing && continue\n",
        "            refused = isbits(value) ? nothing : something(refused_position(typeof(value)), (:mutable, \"\", typeof(value)))\n            refused === nothing && continue\n")],
        ["build", "diagnostics"]),
    # R6: the store message keeps the old fixed text.
    "r6_message_fixed": ([("src/diagnostics.jl",
        "    \"$(_at_path(d.path)): `$(d.store)` field `$(d.name)::$(d.declared)` $clause, which a store \" *\n"
        "        \"refuses as a port does (§7.3) — $remedy\"",
        "    \"$(_at_path(d.path)): `$(d.store)` field `$(d.name)::$(d.declared)` is not a store value — \" *\n"
        "        \"store values are isbits (§7.3)\"")], ["diagnostics"]),
    # R8: the path guard dropped (stack overflow).
    "r8_no_guard": ([("src/leaves.jl",
        "    any(T -> T === P, enclosing) && return (:recursive, prefix, P)\n", "")],
        ["leaves", "build", "diagnostics"]),
    # R8: a recursive type named `:mutable`.
    "r8_as_mutable": ([("src/leaves.jl",
        "    any(T -> T === P, enclosing) && return (:recursive, prefix, P)\n",
        "    any(T -> T === P, enclosing) && return (:mutable, prefix, P)\n")],
        ["leaves", "build", "diagnostics"]),
    # R8: the walk passes the path of the field, not the enclosing types (no guard on indirect recursion).
    "r8_direct_only": ([("src/leaves.jl",
        "        found = _refused_position(field_type, _joined(prefix, step), (enclosing..., P))\n",
        "        found = _refused_position(field_type, _joined(prefix, step), (P,))\n")],
        ["leaves", "build"]),
    # D-520: the bound check no longer defers to the causes.
    "d520_no_deferral": ([("src/assembly.jl",
        "                refused = _entry_refusal(site, P)       # a cause outranks the bound (D-520)\n",
        "                refused = nothing\n")], ["build"]),
}
