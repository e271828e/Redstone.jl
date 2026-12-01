# Applies the recommended cure to src/tracer.jl of the scratch worktree. The resulting diff is
# `g04_cure_tracer.patch`.
p = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_inv/src/tracer.jl'
s = open(p).read()

def swap(old, new):
    global s
    assert s.count(old) == 1, old
    s = s.replace(old, new)

# 1. the selectors, before the per-member trace
swap('''# --- the per-member trace ------------------------------------------------------
''', '''# --- the selectors -------------------------------------------------------------

"""
A selector is a `Bool` or an enum leaf among a member's inputs or in its mode
store (§13.8). No tag rides it and a stage may route by it, so one evaluation
speaks for one of its values. The classifier evaluates the member under every
combination of its selectors' values and unites the maps.
"""
_is_selector(leaf) = leaf isa Bool || leaf isa Enum
_selector_values(leaf::Bool) = (false, true)
_selector_values(leaf::Enum) = instances(typeof(leaf))

"`value` with each selector leaf replaced by the next value of `choice`, in the walk's order."
_choose(value, choice::Vector{Any}) = any(_is_selector, _leaf_values(value)) ?
    reconstruct(typeof(value), Any[_is_selector(leaf) ? popfirst!(choice) : leaf
                                   for leaf in _leaf_values(value)], 0) : value

"The count of combinations over `selectors`, saturating at 65."
_combinations(selectors::Vector{Any}) =
    foldl((total, leaf) -> min(total * length(_selector_values(leaf)), 65), selectors; init = 1)

# --- the per-member trace ------------------------------------------------------

"""
A member's inputs and mode store as its trace reads them: each face seeded by
`_seed_face`, the mode store the probe point's.
"""
function _member_inputs(ci::Int, faces::Vector{Symbol}, face_traceable::Vector{Bool},
                        structure::Structure, decls::Vector{Decls}, mstores::Vector,
                        products::Vector{NamedTuple}, cluster_set::Set{Int}, ::Type{T},
                        rng) where {T}
    u = NamedTuple{tuple(keys(keyed_ins(decls[ci]))...)}(tuple(
        (_seed_face(ci, face, faces, face_traceable, structure, products, cluster_set, T, rng)
         for face in keys(keyed_ins(decls[ci])))...))
    (u, mstores[ci] === nothing ? nothing : mstores[ci][])
end
''')

# 2. `_trace_direct` takes a choice
swap('''`port => the union of the tags the port's leaves carry`, over `ports`.

With an `rng`''', '''`port => the union of the tags the port's leaves carry`, over `ports`. `choice`
holds the values the selectors take in this evaluation, in the walk's order.

With an `rng`''')
swap('''                       products::Vector{NamedTuple}, cluster_set::Set{Int}, ::Type{T};
                       rng = nothing) where {T}
    comp, decl = structure.components[ci].instance, decls[ci]
    u = NamedTuple{tuple(keys(keyed_ins(decl))...)}(tuple(
        (_seed_face(ci, face, faces, face_traceable, structure, products, cluster_set, T, rng)
         for face in keys(keyed_ins(decl)))...))
''', '''                       products::Vector{NamedTuple}, cluster_set::Set{Int}, ::Type{T},
                       choice::Vector{Any}; rng = nothing) where {T}
    comp, decl = structure.components[ci].instance, decls[ci]
    u, m = _member_inputs(ci, faces, face_traceable, structure, decls, mstores, products,
                          cluster_set, T, rng)
    remaining = copy(choice)
    u = map(value -> _choose(value, remaining), u)
    m = _choose(m, remaining)
''')
swap('''                                                                 ws = workspace, m = mstores[ci],
                                                                 Δt = 1.0)))''',
     '''                                                                 ws = workspace,
                                                                 m = m === nothing ? nothing : Ref(m),
                                                                 Δt = 1.0)))''')

# 3. `_trace_sampled` passes it on
swap('''                        stage1::Vector, mstores::Vector, products::Vector{NamedTuple},
                        cluster_set::Set{Int})
    T = Tracer{false}''', '''                        stage1::Vector, mstores::Vector, products::Vector{NamedTuple},
                        cluster_set::Set{Int}, choice::Vector{Any})
    T = Tracer{false}''')
swap('''                                      structure, decls, stage1, mstores, products,
                                      cluster_set, T; rng = rng)''',
     '''                                      structure, decls, stage1, mstores, products,
                                      cluster_set, T, choice; rng = rng)''')

# 4. the classifier enumerates
swap('''            if !any(face_traceable) || !any(port_traceable)   # no traceable hop: structure alone
                push!(trace_modes, :structural)''',
     '''            # A selector carries no tag, so the member is traced once per combination
            # of its selectors' values. Past 64 combinations, structure alone.
            traceable = any(face_traceable) && any(port_traceable)
            selectors = Any[]
            if traceable
                u, m = _member_inputs(ci, faces, face_traceable, structure, decls, mstores,
                                      products, cluster_set, T, nothing)
                selectors = Any[leaf for value in (values(u)..., m)
                                for leaf in _leaf_values(value) if _is_selector(leaf)]
            end
            if !traceable || _combinations(selectors) > 64   # no traceable hop: structure alone
                push!(trace_modes, :structural)''')
swap('''            # The global tracer is exact in one evaluation and refuses an
            # input-tainted branch; the local one then decides on its primal
            # over sampled states, missing only an untaken branch (§13.8, D-012).
            routes, trace_mode = try
                _trace_direct(ci, traced_decl, faces, face_traceable, ports, structure, decls,
                              stage1, mstores, products, cluster_set, T), :global
            catch err
                err isa Undecidable || rethrow()
                _trace_sampled(ci, faces, face_traceable, ports, structure, decls, stage1,
                               mstores, products, cluster_set), :sampled
            end
            push!(trace_modes, trace_mode)''',
     '''            # The global tracer is exact in one evaluation and refuses an
            # input-tainted branch; the local one then decides on its primal
            # over sampled states, missing only an untaken branch (§13.8, D-012).
            routes = Dict{Symbol,UInt64}(q => UInt64(0) for q in ports)
            trace_mode = :global
            for values_chosen in Iterators.product(map(_selector_values, selectors)...)
                choice = Any[values_chosen...]
                mergewith!(|, routes, try
                    _trace_direct(ci, traced_decl, faces, face_traceable, ports, structure,
                                  decls, stage1, mstores, products, cluster_set, T, choice)
                catch err
                    err isa Undecidable || rethrow()
                    trace_mode = :sampled
                    _trace_sampled(ci, faces, face_traceable, ports, structure, decls, stage1,
                                   mstores, products, cluster_set, choice)
                end)
            end
            push!(trace_modes, trace_mode)''')
open(p, 'w').write(s)
print('applied')
