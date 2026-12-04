# Applies the reviewer's proposed root-input check to src/build.jl as a
# throwaway edit, with a stderr line at each firing. Undone by git checkout.
p = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix/src/build.jl"
s = open(p).read()
old1 = """    consumers_by_face = Dict(face => (String[], Symbol[], Any[]) for face in draft.root_inputs)
    for (ci, consumer_conns) in enumerate(conns), (consumer_face, producer) in consumer_conns
        isempty(first(producer)) || continue
        paths, faces, consumer_types = consumers_by_face[last(producer)]
        push!(paths, draft.paths[ci]); push!(faces, consumer_face)
        push!(consumer_types, ins_F[ci][consumer_face])
    end"""
new1 = """    consumers_by_face = Dict(face => (String[], Symbol[], Any[], Int[]) for face in draft.root_inputs)
    for (ci, consumer_conns) in enumerate(conns), (consumer_face, producer) in consumer_conns
        isempty(first(producer)) || continue
        paths, faces, consumer_types, cis = consumers_by_face[last(producer)]
        push!(paths, draft.paths[ci]); push!(faces, consumer_face)
        push!(consumer_types, ins_F[ci][consumer_face]); push!(cis, ci)
    end"""
old2 = """        paths, faces, consumer_types = consumers_by_face[face]"""
new2 = """        paths, faces, consumer_types, cis = consumers_by_face[face]"""
old3 = """            _accepts_wire(consumer_types[k], P_F, Float64) ||
                push!(diags, WireTypeMismatch(path = paths[k], face = faces[k],
                                              declared = consumer_types[k], producer_path = "",
                                              producer_port = face, observed = P_F))
        end"""
new3 = """            if !_accepts_wire(consumer_types[k], P_F, Float64)
                push!(diags, WireTypeMismatch(path = paths[k], face = faces[k],
                                              declared = consumer_types[k], producer_path = "",
                                              producer_port = face, observed = P_F))
            elseif draft.tiers[cis[k]] === CONTINUOUS
                P_M = ins_M[cis[k]][faces[k]]
                if !_accepts_wire(P_M, P_F, Marker)
                    println(stderr, "F1CHECK fires: consumer=", repr(paths[k]), " face=", faces[k],
                            " entry_at_marker=", P_M, " root_type=", P_F,
                            " walked=", _walked_type(Marker, P_F) !== nothing)
                    push!(diags, WalkingFaceAtFrozenEntry(path = paths[k], face = faces[k],
                                                          producer_path = "", producer_port = face,
                                                          leaf = nothing, declared = P_M,
                                                          observed = P_F))
                end
            end
        end"""
for o, n in ((old1, new1), (old2, new2), (old3, new3)):
    assert s.count(o) == 1, o[:60]
    s = s.replace(o, n)
open(p, "w").write(s)
print("applied")
