# Successor's mutant driver: each mutant is a set of exact replacements in `src/`,
# applied alone, run on the routed runner that holds its pin under the gate's
# flags, then restored. Run from the worktree root:
#   julia --startup-file=no ../input_mark_probes/mutants/driver.jl M01 M02 ...
const ROOT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_review_probes/mut"
const OUT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/input_mark_review_probes/mutants"
const MUTANTS = Dict(
    "M01" => ("_outputs iterates every declared face", ["build"],
              [("src/build.jl", "for face in feedthrough_faces(entry.instance, entry.tier)", "for face in keys(keyed_ins(decls[ci]))")]),
    "M02" => ("bundle_names gives y_feedthrough the full u", ["build"],
              [("src/declare.jl", "!isempty(feedthrough_faces(comp, tier)) && push!(bundle_fields, :u)",
                "!isempty(declared_at(u_types, comp, tier)) && push!(bundle_fields, :u)")]),
    "M03" => ("compile gathers the full u group", ["build"],
              [("src/build.jl", ":u in bundle_fields ? in_group(ci, decl, received) : NamedTuple()",
                ":u in bundle_fields ? in_group(ci, decl) : NamedTuple()")]),
    "M04" => ("invoke_probed loses the face arm", ["build"],
              [("src/declare.jl", "if err isa FieldError && family === :y_feedthrough && haskey(bundle, :u) &&",
                "if false && err isa FieldError && family === :y_feedthrough && haskey(bundle, :u) &&")]),
    "M05" => ("invoke_probed classifies with classify_bundle_field", ["build"],
              [("src/declare.jl", "reason = bundle_read_reason(family, tier, withheld_faces(comp), err.field))))",
                "reason = classify_bundle_field(family, tier, err.field))))")]),
    "M06" => ("_species loses its withheld-face arm", ["build"],
              [("src/model.jl", "(family === :y_feedthrough && :u in legal_names && err.field in withheld &&",
                "(false && family === :y_feedthrough && :u in legal_names && err.field in withheld &&")]),
    "M07" => ("classify_tier loses the y_types arm", ["build"],
              [("src/assembly.jl", "if fn === y_types && _withholds(written)", "if false && fn === y_types && _withholds(written)")]),
    "M08" => ("_holds_marker no longer finds NoFeedthrough", ["build"],
              [("src/leaves.jl", "(_is_marker(p) || _withholds(p) || _holds_marker(p))", "(_is_marker(p) || _holds_marker(p))")]),
    "M09" => ("probe_stage2 hands y_feedthrough every face", ["build"],
              [("src/build.jl", "received = in_values(ci, decl, feedthrough_faces(comp, entry.tier))", "received = in_values(ci, decl)")]),
    "M10" => ("show's feedthrough line iterates every declared face", ["build"],
              [("src/show.jl", "for face in feedthrough_faces(consumer.instance, consumer.tier)",
                "for face in keys(declared_at(u_types, consumer.instance, consumer.tier))")]),
    "M11" => ("retype_entry loses its NoFeedthrough method", ["build"],
              [("src/leaves.jl", "retype_entry(::Type{T}, ::Type{NoFeedthrough{P}}) where {T,P} = retype_entry(T, P)\n", "")]),
    "M12" => ("_species' first arm classifies with classify_bundle_field", ["build"],
              [("src/model.jl", "reason = bundle_read_reason(family, tier, withheld, err.field))",
                "reason = classify_bundle_field(family, tier, err.field))")]),
    "M13" => ("descriptor writes no_feedthrough false", ["descriptor"],
              [("src/descriptor.jl", "(no_feedthrough = _withholds(P),)", "(no_feedthrough = false,)")]),
    "M14" => ("descriptor reads a marked face's type unstripped", ["descriptor"],
              [("src/descriptor.jl", "merge(_primitive_face(name, _unmarked(P))", "merge(_primitive_face(name, P)")]),
    "M15" => ("the cycle message drops the mark", ["diagnostics"],
              [("src/diagnostics.jl", "If a member's \" *\n    \"`y_feedthrough` does not read its input on the loop, mark that input `NoFeedthrough` \" *\n    \"in `u_types`. If it reads that input only for an output off the loop, split or \" *\n    \"refactor that member (§5.4, §8.2)\"",
                "If a member's \" *\n    \"output on the loop does not depend on its input on the loop, split or refactor that member (§5.4)\"")]),
    "M16" => ("axis_ports drops the mark on v", ["library"],
              [("src/library.jl", "Track ? (v = NoFeedthrough{value_type},) : (;))", "Track ? (v = value_type,) : (;))")]),
    "M17" => ("axis_ports drops the marks on saturation and engaged", ["library"],
              [("src/library.jl", "(saturation = NoFeedthrough{code_type}, engaged = NoFeedthrough{flag_type})",
                "(saturation = code_type, engaged = flag_type)")]),
    "M18" => ("the PID drops its integral parameters' marks", ["library"],
              [("src/library.jl", "NoFeedthrough{V} : V, scheduled)))", "V : V, scheduled)))")]),
    "M19" => ("the trackers drop the mark on z", ["library"],
              [("src/library.jl", "z = NoFeedthrough{SVector{NZ, Float64}}", "z = SVector{NZ, Float64}")]),
    "M20" => ("the trackers drop their integral parameters' marks", ["library"],
              [("src/library.jl", "NoFeedthrough{types[name]} : types[name]", "types[name] : types[name]")]),
    "M21" => ("the PIDs fetch the direct roster through an argument", ["library"],
              [("src/library.jl", "direct_parameters(c::AbstractPID, u) = NamedTuple{PID_DIRECT_PARAMETERS}(merge(c.fixed, u))",
                "parameters(c::AbstractPID, u, names) = NamedTuple{names}(merge(c.fixed, u))"),
               ("src/library.jl", "function y_feedthrough(c::PID, (; x, u))\n    p = direct_parameters(c, u)",
                "function y_feedthrough(c::PID, (; x, u))\n    p = parameters(c, u, PID_DIRECT_PARAMETERS)"),
               ("src/library.jl", "function y_feedthrough(c::DiscretePID, (; s, u, Δt))\n    p = direct_parameters(c, u)",
                "function y_feedthrough(c::DiscretePID, (; s, u, Δt))\n    p = parameters(c, u, PID_DIRECT_PARAMETERS)")]),
    "M23" => ("the unseedable refusal names the entry with its mark", ["linearize"],
              [("src/linearize.jl", "_unmarked(_keyed(invoke_declaration(u_types, structure.components[index_of(structure, consumer.path)].instance),\n                          default_name(u_types))[consumer.port]))",
                "_keyed(invoke_declaration(u_types, structure.components[index_of(structure, consumer.path)].instance),\n                          default_name(u_types))[consumer.port])")]),
    "M22" => ("contract_at keeps the mark on the discrete tier", ["library"],
              [("src/declare.jl", "entry_at(P) = tier === CONTINUOUS ? retype_entry(S, P) : _unmarked(P)",
                "entry_at(P) = tier === CONTINUOUS ? retype_entry(S, P) : P")]),
    "N01" => ("bundle_read_reason calls any y_feedthrough read of u no_feedthrough", ["build"],
              [("src/declare.jl", "family === :y_feedthrough && field === :u && !isempty(withheld) ?",
                "family === :y_feedthrough && field === :u ?")]),
    "N02" => ("_species drops the received-names check on the u arm", ["build"],
              [("src/model.jl", "collect(fieldnames(err.type)) == received) || return err",
                "true) || return err")]),
    "N03" => ("invoke_probed drops the type check on the u arm", ["build"],
              [("src/declare.jl", "err.type === typeof(bundle.u) && err.field in withheld_faces(comp)",
                "err.field in withheld_faces(comp)")]),
    "N04" => ("compile gathers an input group where the bundle has no u", ["build"],
              [("src/build.jl", ":u in bundle_fields ? in_group(ci, decl, received) : NamedTuple()",
                "in_group(ci, decl, received)")]),
    "N07" => ("classify_tier no longer refuses a NoFeedthrough under NoFeedthrough", ["build"],
              [("src/assembly.jl", "(_withholds(P) || _holds_marker(P)) &&", "_holds_marker(P) &&")]),
    "N13a" => ("LQRTracker fetches the whole roster in y_feedthrough", ["library"],
              [("src/library.jl", "function y_feedthrough(c::LQRTracker, (; x, u))\n    p = direct_parameters(c, u)",
                "function y_feedthrough(c::LQRTracker, (; x, u))\n    p = parameters(c, u)")]),
    "N13b" => ("DiscreteLQRTracker fetches the whole roster in y_feedthrough", ["library"],
              [("src/library.jl", "function y_feedthrough(c::DiscreteLQRTracker, (; s, u))\n    p = direct_parameters(c, u)",
                "function y_feedthrough(c::DiscreteLQRTracker, (; s, u))\n    p = parameters(c, u)")]),
)

summary_line(log) = (ls = filter(l -> occursin(r"tests did not pass|Test Summary|^\s+(build|library|descriptor|diagnostics)\s+\|", l), readlines(log)); isempty(ls) ? "no summary" : join(last(ls, 2), " / "))

const CHECK = "--check" in ARGS
for id in filter(!=("--check"), ARGS)
    label, files, edits = MUTANTS[id]
    originals = Dict(path => read(joinpath(ROOT, path), String) for (path, _, _) in edits)
    log = joinpath(OUT, "$id.log")
    try
        texts = copy(originals)
        for (path, old, new) in edits
            n = count(old, texts[path])
            n == 1 || error("$id: `$old` occurs $n times in $path")
            texts[path] = replace(texts[path], old => new)
        end
        CHECK && (println(id, " applies"); continue)
        for (path, text) in texts
            write(joinpath(ROOT, path), text)
        end
        cmd = Cmd(`julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl $files`;
                  env = merge(ENV, Dict("JULIA_LOAD_PATH" => "@")), dir = ROOT)
        elapsed = @elapsed status = open(log, "w") do io
            success(run(pipeline(ignorestatus(cmd); stdout = io, stderr = io)))
        end
        open(joinpath(OUT, "results.tsv"), "a") do io
            println(io, join((id, label, join(files, " "), status ? "SURVIVED" : "KILLED", round(Int, elapsed), summary_line(log)), '\t'))
        end
    finally
        for (path, text) in originals
            write(joinpath(ROOT, path), text)
        end
    end
end
