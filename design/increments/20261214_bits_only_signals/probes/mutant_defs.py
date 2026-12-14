# Mutants of the D-518 prototype: name -> ([(file, old, new)], test files).
CORE = ["leaves", "build", "diagnostics", "descriptor"]

MUTANTS = {
    # The order of the causes: `:mutable` ahead of `:big_real` names a `BigInt` mutable.
    "mutable_before_big_real": ([("src/leaves.jl",
        "    P <: Real && isconcretetype(P) && !isbitstype(P) && return :big_real\n"
        "    ismutabletype(P) && return :mutable\n",
        "    ismutabletype(P) && return :mutable\n"
        "    P <: Real && isconcretetype(P) && !isbitstype(P) && return :big_real\n")], CORE),
    # `:function` dropped: a closure is opened as a struct.
    "no_function_cause": ([("src/leaves.jl",
        "    P <: Function && return :function\n", "")], CORE),
    # `:function` after `:mutable`: a mutable callable is named mutable.
    "function_after_mutable": ([("src/leaves.jl",
        "    P <: Function && return :function\n    P === Symbol && return :symbol\n",
        "    P === Symbol && return :symbol\n"),
        ("src/leaves.jl",
        "    ismutabletype(P) && return :mutable\n",
        "    ismutabletype(P) && return :mutable\n    P <: Function && return :function\n")], CORE),
    # `:symbol` dropped: a `Symbol` is a mutable type to Julia.
    "no_symbol_cause": ([("src/leaves.jl",
        "    P === Symbol && return :symbol\n", "")], CORE),
    # `:big_real` without the concreteness test: the abstract `Real` reads `:big_real`.
    "big_real_abstract": ([("src/leaves.jl",
        "P <: Real && isconcretetype(P) && !isbitstype(P) && return :big_real",
        "P <: Real && !isbitstype(P) && return :big_real")], CORE),
    # `:not_concrete` dropped: an abstract or `Union` type passes the walk.
    "no_not_concrete": ([("src/leaves.jl",
        "    isconcretetype(P) || return :not_concrete\n", "")], CORE),
    # The refusal reports the old two reasons alone.
    "reason_collapsed": ([("src/build.jl",
        "reason = cause, position = position))",
        "reason = cause in (:mutable, :big_real, :symbol) ? :mutable : cause, position = position))")],
        ["build"]),
    # An enum's block starts uninitialized.
    "enum_block_undef": ([("src/build.jl",
        "L <: Enum ? fill(first(instances(L)), n) : zeros(L, n)",
        "L <: Enum ? Vector{L}(undef, n) : zeros(L, n)")], ["table"]),
    # An enum's block starts at its last instance.
    "enum_block_last": ([("src/build.jl",
        "L <: Enum ? fill(first(instances(L)), n) : zeros(L, n)",
        "L <: Enum ? fill(last(instances(L)), n) : zeros(L, n)")], ["table"]),
    # A real's block starts uninitialized.
    "real_block_undef": ([("src/build.jl",
        "L <: Enum ? fill(first(instances(L)), n) : zeros(L, n)",
        "L <: Enum ? fill(first(instances(L)), n) : Vector{L}(undef, n)")], ["table"]),
    # The kind marker's `refused` row after the numeric rows: `BigFloat` reads `float`.
    "kind_refused_late": ([("src/descriptor.jl",
        "    (face_type <: Function || isconcretetype(face_type) && !isbitstype(face_type)) &&\n"
        "        return (kind = \"refused\",)\n",
        ""),
        ("src/descriptor.jl",
         "    face_type <: Real && return (kind = \"number\",)\n",
         "    face_type <: Real && return (kind = \"number\",)\n"
         "    (face_type <: Function || isconcretetype(face_type) && !isbitstype(face_type)) &&\n"
         "        return (kind = \"refused\",)\n")], ["descriptor"]),
    # The function type left to the later rows: an isbits closure reads `struct`.
    "kind_no_function_row": ([("src/descriptor.jl",
        "(face_type <: Function || isconcretetype(face_type) && !isbitstype(face_type))",
        "(isconcretetype(face_type) && !isbitstype(face_type))")], ["descriptor"]),
    # The last row `abstract` alone: a `Char` reads `abstract`.
    "kind_trailing_abstract": ([("src/descriptor.jl",
        "isconcretetype(face_type) ? (kind = \"refused\",) : (kind = \"abstract\",)",
        "(kind = \"abstract\",)")], ["descriptor"]),
    # The last row `refused` alone: an abstract entry reads `refused`.
    "kind_trailing_refused": ([("src/descriptor.jl",
        "isconcretetype(face_type) ? (kind = \"refused\",) : (kind = \"abstract\",)",
        "(kind = \"refused\",)")], ["descriptor"]),
    # The format left at 4.0.
    "format_4": ([("src/descriptor.jl",
        "const DESCRIPTOR_FORMAT = (major = 5, minor = 0)",
        "const DESCRIPTOR_FORMAT = (major = 4, minor = 0)")], ["descriptor"]),
    # A port-type refusal that drops the structure, as a refusal ahead of the
    # structure step would.
    "refusal_before_structure": ([("src/build.jl",
        "            throw(DiagnosticError(err.carried, raised_warnings, structure))",
        "            throw(DiagnosticError(err.carried, raised_warnings,\n"
        "                any(d -> d isa IllegalPortType, err.carried) ? nothing : structure))")],
        ["descriptor"]),
    # D-237's identity at a store restored for a struct: a struct built from
    # literals is not lifted.
    "struct_identity": ([("src/leaves.jl",
        "    V === Float64 && P === T && return true          # the one embedding\n",
        "    V === Float64 && P === T && return true          # the one embedding\n"
        "    P isa DataType && isstructtype(P) && !(P <: Tuple) && !(P <: NamedTuple) &&\n"
        "        !(P <: StaticArray) && return false\n")], ["leaves", "build"]),
    # `Symbol` admitted back into a store.
    "store_symbol": ([("src/assembly.jl",
        "            isbits(value) ||\n",
        "            isbits(value) || value isa Symbol ||\n")], ["build", "diagnostics"]),
    # A root input whose type is a struct refused, as a handle at a root was.
    "root_struct_refused": ([("src/build.jl",
        "        place!(\"\", :root_input, face, cell_type) || continue\n",
        "        if cell_type isa DataType && isstructtype(cell_type) && !(cell_type <: Tuple) &&\n"
        "           !(cell_type <: NamedTuple) && !(cell_type <: Real)\n"
        "            push!(diags, IllegalPortType(path = \"\", site = :root_input, name = face,\n"
        "                                         declared = cell_type, reason = :handle_at_root))\n"
        "            continue\n"
        "        end\n"
        "        place!(\"\", :root_input, face, cell_type) || continue\n")], ["build"]),
    # The message's remedy swapped between two causes.
    "message_remedy_swap": ([("src/diagnostics.jl",
        "(\"a `Symbol`\", \"an enum is the label that replaces it (§4.3)\")",
        "(\"a `Symbol`\", \"use an isbits number type (§4.3)\")")], ["diagnostics"]),
    # `_walking_leaf`'s second arm dropped: only a `Marker` against a `Float64` is named.
    "walking_leaf_first_arm": ([("src/build.jl",
        "    offending === nothing &&\n"
        "        (offending = findfirst(k -> entry_leaves[k] !== producer_leaves[k],\n"
        "                               eachindex(entry_leaves)))\n",
        "")], ["build"]),
    # The walk clause's guard dropped: a type with a field that is not concrete
    # reaches the leaf walk at the structure step.
    "walking_leaf_no_guard": ([("src/build.jl",
        "    refused_position(P) === nothing && refused_position(V) === nothing || return nothing\n",
        "")], ["build"]),
}
